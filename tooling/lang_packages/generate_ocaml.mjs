import assert from "node:assert/strict";
import {createHash} from "node:crypto";
import {readFileSync, writeFileSync, mkdirSync} from "node:fs";
import {dirname, resolve} from "node:path";
import {fileURLToPath} from "node:url";
import {ocamlString} from "./ocaml_source.mjs";

const root = fileURLToPath(new URL("../../", import.meta.url));
const manifest = JSON.parse(readFileSync(resolve(root, "test/oracle/codemirror-language-packages.json"), "utf8"));
const assets = new Map(
  [...manifest.packages, ...manifest.lezer_packages].flatMap(pkg =>
    (pkg.parser_assets ?? []).map(asset => [asset.path, {asset, pkg}]))
);
const defaultOutputs = [...assets.keys()].map(path => {
  const [owner, name] = path.split("/");
  return [path, (owner === "lezer" ? "lezer/" : "packages/") + name + "/parser_data"];
});
assert.equal(new Set(defaultOutputs.map(([, stem]) => stem)).size, defaultOutputs.length,
             "Multiple grammar assets share a default output");

const packed = {states: "states", stateData: "state_data", goto: "goto", tokenData: "token_data"};
const required = ["version", ...Object.keys(packed), "nodeNames", "maxTerm", "repeatNodeCount",
                  "tokenizers", "topRules", "tokenPrec"];
const optional = ["context", "nodeProps", "propSources", "skippedNodes", "dialects",
                  "dynamicPrecedences", "specialized", "termNames"];
const propertyKeys = {closedBy: "closed_by", openedBy: "opened_by", isolate: "isolate", group: "group"};

function int(value) {
  assert(Number.isInteger(value), "Expected an integer");
  return String(value);
}

const list = values => "[" + values.join("; ") + "]";
const pair = (left, right) => "(" + left + ", " + right + ")";
const entries = value => Array.isArray(value) ? value : Object.entries(value);
const utf16 = word => Array.from({length: word.length}, (_, i) => word.charCodeAt(i));

function nodeProperty([key, ...data]) {
  assert(Object.hasOwn(propertyKeys, key), "Unsupported Lezer node property " + key);
  const pairs = [];
  for (let pos = 0; pos < data.length;) {
    const first = data[pos++];
    assert(Number.isInteger(first));
    const ids = first < 0 ? data.slice(pos, pos - first) : [first];
    if (first < 0) {
      assert.equal(ids.length, -first);
      pos += -first;
    }
    const value = ocamlString(data[pos++]);
    for (const id of ids) {
      assert(id >= 0);
      pairs.push(pair(int(id), value));
    }
  }
  return "Parse.Prop (Node_prop." + propertyKeys[key] + ", " + list(pairs) + ")";
}

function buckets(values, key) {
  const result = new Map();
  for (const entry of values) {
    const k = key(entry);
    if (!result.has(k)) result.set(k, []);
    result.get(k).push(entry);
  }
  return result;
}

// The length check bounds all subsequent reads. Emit a decision tree over
// UTF-16 code units so specializing an identifier does not copy it to UTF-8.
function wordMatch(words, depth, indent) {
  if (words.length === 1) {
    const [units, result] = words[0];
    const tests = units.slice(depth).map((unit, index) =>
      "Input.Text.get text " + (depth + index) + " = " + unit);
    return tests.length ? "if " + tests.join(" && ") + " then " + result + " else -1" : result;
  }
  const lines = ["(match Input.Text.get text " + depth + " with"];
  for (const [unit, group] of buckets(words, ([units]) => units[depth])) {
    lines.push(indent + "| " + unit + " -> " + wordMatch(group, depth + 1, indent + "  "));
  }
  return lines.concat(indent + "| _ -> -1)").join("\n");
}

function lookupDefinition(name, values) {
  assert(values.length > 0, "Expected specializer lookup entries");
  const seen = new Set();
  const words = values.map(([word, value]) => {
    assert.equal(typeof word, "string");
    assert(!seen.has(word), "Duplicate specializer word " + word);
    seen.add(word);
    return [utf16(word), int(value)];
  });
  const lines = ["let " + name + " text _stack =", "  match Input.Text.length text with"];
  for (const [length, group] of buckets(words, ([units]) => units.length)) {
    lines.push("  | " + length + " -> " + wordMatch(group, 0, "    "));
  }
  return lines.concat("  | _ -> -1", "").join("\n");
}

function render(file, {tables, terms, bindings}, asset, pkg) {
  assert.equal(tables.version, 14);
  for (const field of required) assert(Object.hasOwn(tables, field), "Missing LR table field " + field);
  for (const field of Object.keys(tables)) {
    assert(required.includes(field) || optional.includes(field), "Unsupported LR table field " + field);
  }

  const consumed = new Set();
  const args = new Map();
  function binding(reference, slot) {
    assert.deepEqual(Object.keys(reference), ["$binding"]);
    const index = reference.$binding;
    assert(Number.isInteger(index) && !consumed.has(index), "Invalid or duplicate binding index");
    const entry = bindings[index];
    assert.deepEqual(entry?.slot, slot, "Mismatched LR binding slot");
    consumed.add(index);
    return entry;
  }
  function callback(entry, type) {
    const key = entry.export;
    assert.equal(typeof key, "string");
    const label = key.replace(/([A-Z])/g, "_$1").toLowerCase();
    assert(/^[a-z][a-z0-9_]*$/.test(label), "Unsupported OCaml binding label for " + key);
    assert(!args.has(label), "Duplicate OCaml binding label " + label);
    args.set(label, type);
    return label;
  }

  const fields = ["~version:" + int(tables.version)];
  for (const [key, label] of Object.entries(packed)) {
    fields.push("~" + label + ":(Parse.Encoded " + ocamlString(tables[key]) + ")");
  }
  fields.push("~node_names:" + ocamlString(tables.nodeNames),
              "~max_term:" + int(tables.maxTerm),
              "~repeat_node_count:" + int(tables.repeatNodeCount));

  const tokenizers = tables.tokenizers.map((tokenizer, index) => {
    if (Number.isInteger(tokenizer)) return "Parse.Group " + tokenizer;
    if (Object.hasOwn(tokenizer, "$local_token_group")) {
      const [data, prec, fallback] = tokenizer.$local_token_group;
      const elseToken = fallback == null ? "" : " ~else_token:" + int(fallback);
      return "Parse.Tokenizer (Token.local_group ~precedence:" + int(prec) + elseToken + " " + ocamlString(data) + ")";
    }
    const name = callback(binding(tokenizer, ["tokenizers", index]), "'a Stack.t Token.t");
    return "Parse.Tokenizer " + name;
  });
  fields.push("~tokenizers:" + list(tokenizers));
  fields.push("~top_rules:" + list(entries(tables.topRules).map(([name, [state, term]]) =>
    pair(ocamlString(name), pair(int(state), int(term))))));
  fields.push("~token_prec:" + int(tables.tokenPrec));

  if (tables.context) {
    const context = callback(binding(tables.context, ["context"]), "'a Stack.tracker");
    fields.push("~context:" + context);
  }
  if (tables.propSources) {
    const sources = tables.propSources.map((source, index) =>
      callback(binding(source, ["propSources", index]), "Lezer_common.Node_type.prop_source"));
    fields.push("~prop_sources:" + list(sources));
  }
  if (tables.nodeProps) fields.push("~node_props:" + list(tables.nodeProps.map(nodeProperty)));
  if (tables.skippedNodes) fields.push("~skipped_nodes:" + list(tables.skippedNodes.map(int)));
  if (tables.dialects) {
    fields.push("~dialects:" + list(entries(tables.dialects).map(([name, position]) =>
      pair(ocamlString(name), int(position)))));
  }
  if (tables.dynamicPrecedences) {
    fields.push("~dynamic_precedences:" + list(entries(tables.dynamicPrecedences).map(([term, score]) =>
      pair(int(Number(term)), int(score)))));
  }
  if (tables.termNames) {
    fields.push("~term_names:" + list(entries(tables.termNames).map(([term, name]) =>
      pair(int(Number(term)), ocamlString(name)))));
  }

  const definitions = [];
  if (tables.specialized) {
    const specializers = tables.specialized.map(({term, get, external}, index) => {
      if (get.$specialize_lookup) {
        assert.equal(external, undefined);
        const name = "specialize_" + index;
        definitions.push(lookupDefinition(name, get.$specialize_lookup));
        return "Parse.Specializer (" + int(term) + ", " + name + ")";
      }
      const compiled = binding(get, ["specialized", index, "get"]);
      const upstream = binding(external, ["specialized", index, "external"]);
      const encoding = "(value, stack) => (" + upstream.export + "(value, stack) << 1)";
      const extend = compiled.expression === encoding + " | 1";
      assert(compiled.expression === encoding || extend, "Unknown external specializer encoding");
      const name = callback(upstream, "'a Parse.specialize");
      return "Parse.External_specializer (" + int(term) + ", " + extend + ", " + name + ")";
    });
    fields.push("~specialized:" + list(specializers));
  }
  assert.equal(consumed.size, bindings.length, "Unmapped LR binding");

  const header = "(* Generated by tooling/lang_packages/generate_ocaml.mjs.\n" +
    "   " + file + " at upstream commit " + pkg.commit + "\n" +
    "   SHA-256 " + asset.sha256 + ". See the repository LICENSE. *)";
  const labels = [...args.keys()].map(name => "~" + name).join(" ");
  const used = ["open Lezer_lr", ...(tables.nodeProps || definitions.length ? ["open Lezer_common"] : [])];
  // Prefix the source spelling to keep case-distinct terms distinct and
  // make reserved words valid OCaml value names.
  const termValues = Object.entries(terms).map(([name, value]) => {
    assert(/^[a-zA-Z_][a-zA-Z_0-9]*$/.test(name), "Unsupported term name " + name);
    return ["t_" + name, int(value)];
  });
  const termModule = ["module Terms = struct",
    ...termValues.map(([name, value]) => "  let " + name + " = " + value),
    "end", ""];
  const termContract = ["module Terms : sig",
    ...termValues.map(([name]) => "  val " + name + " : int"),
    "end", ""];
  const implementation = [header, "", ...used, "", ...termModule, ...definitions,
    "let spec " + (labels ? labels + " " : "") + "() =",
    "  Parse.spec", ...fields.map(field => "    " + field), "    ()", ""].join("\n");
  const types = [...args].map(([name, type]) => "  " + name + ":" + type + " ->");
  const contract = [header, "", "open Lezer_lr", "", ...termContract, "val spec :", ...types,
    "  unit -> 'a Parse.spec", ""].join("\n");
  return [[".ml", implementation], [".mli", contract]];
}

function generate(dir, file, stem, check) {
  const pinned = assets.get(file);
  assert(pinned, "Unknown inventory asset " + file);
  const bytes = readFileSync(resolve(dir, file));
  assert.equal(createHash("sha256").update(bytes).digest("hex"), pinned.asset.sha256, file);
  const input = JSON.parse(bytes);
  assert.equal(input.schema_version, 1);
  assert.equal(input.package, pinned.pkg.npm_package);
  assert.equal(input.source_commit, pinned.pkg.commit);
  for (const [extension, content] of render(file, input, pinned.asset, pinned.pkg)) {
    const path = resolve(root, stem + extension);
    if (check) assert.equal(readFileSync(path, "utf8"), content, "Stale generated source " + path);
    else {
      mkdirSync(dirname(path), {recursive: true});
      writeFileSync(path, content);
    }
  }
}

const args = process.argv.slice(2);
const check = args.includes("--check");
const [dir, file, stem, extra] = args.filter(arg => arg !== "--check");
assert(dir && Boolean(file) === Boolean(stem) && !extra,
       "Usage: node tooling/lang_packages/generate_ocaml.mjs LR_ASSET_DIR [ASSET OUTPUT_STEM] [--check]");
for (const [asset, output] of file ? [[file, stem]] : defaultOutputs) generate(dir, asset, output, check);
