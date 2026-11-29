const assert = require("node:assert/strict");
const {createHash} = require("node:crypto");
const fs = require("node:fs");
const {createRequire} = require("node:module");
const path = require("node:path");

const corpus = require("./cases.cjs");
const inventory = require("../../../test/oracle/codemirror-language-packages.json");
const output = path.resolve(__dirname, "../../../test/upstream/lezer_lr/static/static_fixtures.ml");
const packages = [...inventory.packages, ...inventory.lezer_packages];
const propertySources = new Map([
  ["@lezer/json", "jsonHighlighting"],
  ["@lezer/java", "javaHighlighting"],
  ["@lezer/lezer", "lezerHighlighting"],
]);
const optionalProps = ["closedBy", "openedBy", "group", "isolate"];
const mandatoryFields = [
  "version", "states", "stateData", "goto", "nodeNames", "maxTerm",
  "repeatNodeCount", "tokenData", "tokenizers", "topRules", "tokenPrec",
];
const optionalFields = ["nodeProps", "propSources", "skippedNodes", "specialized", "dynamicPrecedences"];

function requirePinned(workspace) {
  const requireOracle = createRequire(path.join(path.resolve(workspace), "package.json"));
  for (const name of ["@lezer/lr", "@lezer/common", "@lezer/highlight", ...propertySources.keys()]) {
    const entry = requireOracle.resolve(name);
    const metadata = requireOracle(path.join(path.dirname(entry), "../package.json"));
    assert.equal(metadata.name, name);
    const pinned = inventory.toolchain[name] ?? packages.find(entry => entry.npm_package === name);
    assert.equal(metadata.version, pinned.version);
  }
  return requireOracle;
}

function loadAsset(directory, file) {
  const pinnedPackage = packages.find(entry => entry.parser_assets?.some(asset => asset.path === file));
  const pinned = pinnedPackage.parser_assets.find(asset => asset.path === file);
  const bytes = fs.readFileSync(path.join(directory, file));
  assert.equal(createHash("sha256").update(bytes).digest("hex"), pinned.sha256, file);
  const asset = JSON.parse(bytes);
  assert.equal(asset.schema_version, 1);
  assert.equal(asset.tables.version, 14);
  assert.equal(asset.source_commit, pinnedPackage.commit);
  assert.equal(asset.origin, "generated_grammar");
  assert.equal(asset.package, pinnedPackage.npm_package);
  const source = propertySources.get(asset.package);
  assert.deepEqual(asset.bindings.map(({slot, export: name}) => [slot, name]),
                   source ? [[["propSources", 0], source]] : []);
  assert.deepEqual(asset.tables.propSources, source ? [{$binding: 0}] : undefined);
  if (source) assert.equal(pinned.published_comparison.static_tables, "identical");
  return asset;
}

function localGroup(spec) {
  assert.deepEqual(Object.keys(spec), ["$local_token_group"]);
  assert.equal(spec.$local_token_group.length, 3);
  return spec.$local_token_group;
}

function specializations({term, get, ...other}) {
  assert.deepEqual(other, {});
  assert.deepEqual(Object.keys(get), ["$specialize_lookup"]);
  return [term, get.$specialize_lookup];
}

function resolveReference(asset, {LRParser, LocalTokenGroup}, requireOracle) {
  // The inventory confirms these generated tables match the published parser.
  // Use the published parser to retain the original property source.
  if (propertySources.has(asset.package)) return requireOracle(asset.package).parser;
  const {tokenizers, specialized, ...tables} = asset.tables;
  return LRParser.deserialize({
    ...tables,
    tokenizers: tokenizers.map(spec => Number.isInteger(spec) ? spec : new LocalTokenGroup(...localGroup(spec))),
    specialized: specialized?.map(spec => {
      const [term, entries] = specializations(spec);
      const lookup = new Map(entries);
      return {term, get: word => lookup.get(word) ?? -1};
    }),
  });
}

function tagNames(rule) {
  if (!rule) return undefined;
  assert(!rule.opaque && !rule.inherit, "Expected a node-local highlight rule");
  return rule.tags.map(tag => {
    assert(typeof tag.name === "string" && tag.name.length > 0);
    return String(tag);
  });
}

function highlightRules(type, getStyleTags) {
  // Match any context to retrieve the upstream list in priority order.
  const rules = [];
  for (let rule = getStyleTags({type, matchContext: () => true}); rule; rule = rule.next) {
    rules.push([rule.context ?? [], tagNames(rule)]);
  }
  return rules;
}

function snapshot(tree, NodeProp, getStyleTags) {
  const lines = [];
  let depth = 0;
  tree.cursor().iterate(cursor => {
    const type = cursor.type;
    const flags = [type.isTop ? "t" : "", type.isSkipped ? "s" : "", type.isError ? "e" : ""].join("");
    const props = optionalProps
      .map(key => [key, type.prop(NodeProp[key])])
      .concat([["highlight", tagNames(getStyleTags(cursor))]])
      .flatMap(([key, value]) => value === undefined ? [] : [key + "=" + value]);
    lines.push([depth, type.id, cursor.from, cursor.to, flags || "-", cursor.name, ...props].join(" "));
    depth++;
  }, () => depth--);
  assert.equal(depth, 0);
  return lines;
}

function observedCase(raw, definition, {NodeProp, TreeFragment}, getStyleTags) {
  const {name, doc, valid, top, edit} = definition;
  const parser = raw.configure({top, ...(edit && {bufferLength: 0})});
  const tree = parser.parse(doc);
  let errors = 0;
  tree.cursor().iterate(({type}) => {
    if (type.isError) errors++;
  });
  assert.equal(errors === 0, valid, name + " recovery");
  const golden = snapshot(tree, NodeProp, getStyleTags);
  let strictError;
  try {
    const strictTree = parser.configure({strict: true}).parse(doc);
    assert.deepEqual(snapshot(strictTree, NodeProp, getStyleTags), golden);
  } catch (error) {
    const match = /^No parse at (\d+)$/.exec(error.message);
    if (!(error instanceof SyntaxError) || !match) throw error;
    strictError = Number(match[1]);
  }
  assert.equal(strictError === undefined, valid, name + " strict");
  const test = {name, doc, top, golden, strictError};
  if (edit) {
    const from = doc.indexOf(edit.old);
    assert(from >= 0 && from === doc.lastIndexOf(edit.old), name + " edit anchor");
    const to = from + edit.old.length;
    const changedDoc = doc.slice(0, from) + edit.replacement + doc.slice(to);
    const ranges = [{fromA: from, toA: to, fromB: from, toB: from + edit.replacement.length}];
    const fragments = TreeFragment.applyChanges(TreeFragment.addTree(tree), ranges, 0);
    const updated = parser.parse(changedDoc, fragments);
    const changedGolden = snapshot(parser.configure({strict: true}).parse(changedDoc), NodeProp, getStyleTags);
    assert.deepEqual(snapshot(updated, NodeProp, getStyleTags), changedGolden, name + " incremental");
    const oldTrees = new Set();
    tree.cursor().iterate(cursor => { if (cursor.tree) oldTrees.add(cursor.tree); });
    let reused = false;
    updated.cursor().iterate(cursor => { if (oldTrees.has(cursor.tree)) reused = true; });
    assert(reused, name + " must reuse an unchanged tree in the upstream parser");
    test.edit = {from, to, replacement: edit.replacement, golden: changedGolden};
  }
  return test;
}

// Encode OCaml byte strings. The common input layer converts the UTF-8 bytes
// into UTF-16 units before parsing on either backend.
function string(value) {
  const escapes = {9: "\\t", 10: "\\n", 13: "\\r", 34: '\\"', 92: "\\\\"};
  return '"' + Array.from(Buffer.from(value), byte => escapes[byte] ??
    (byte >= 32 && byte < 127 ? String.fromCharCode(byte) : "\\" + String(byte).padStart(3, "0"))
  ).join("") + '"';
}

const list = values => "[" + values.join("; ") + "]";
const option = (value, render) => value === undefined ? "None" : "Some " + render(value);
const stringList = values => list(values.map(string));
const pair = (a, b) => "(" + a + ", " + b + ")";
const propertyKey = {closedBy: "closed_by", openedBy: "opened_by", isolate: "isolate", group: "group"};

function nodeProperty([key, ...values]) {
  assert(Object.hasOwn(propertyKey, key), "Unsupported node property " + key);
  const pairs = [];
  for (let pos = 0; pos < values.length;) {
    const first = values[pos++];
    assert(Number.isInteger(first));
    const ids = first < 0 ? values.slice(pos, pos - first) : [first];
    if (first < 0) {
      assert.equal(ids.length, -first);
      pos += -first;
    }
    const value = values[pos++];
    assert(ids.every(id => Number.isInteger(id) && id >= 0) && typeof value === "string");
    for (const id of ids) pairs.push(pair(id, string(value)));
  }
  return "Parse.Prop (Node_prop." + propertyKey[key] + ", " + list(pairs) + ")";
}

function ocamlTokenizer(spec) {
  if (Number.isInteger(spec)) return "Parse.Group " + spec;
  const [data, precedence, fallback] = localGroup(spec);
  return "Parse.Tokenizer (Token.local_group ~else_token:" + fallback +
    " ~precedence:" + precedence + " " + string(data) + ")";
}

function ocamlSpecializer(spec) {
  const [term, entries] = specializations(spec);
  return "lookup " + term + " " + list(entries.map(([key, code]) => pair(string(key), code)));
}

function ocamlSpec(tables, sources) {
  for (const key of mandatoryFields) assert(Object.hasOwn(tables, key), "Missing LR fixture field " + key);
  for (const key of Object.keys(tables)) {
    assert(mandatoryFields.includes(key) || optionalFields.includes(key),
           "Unsupported LR fixture field " + key);
  }
  const lines = ["    Parse.spec ~version:" + tables.version];
  for (const [field, label] of [["states", "states"], ["stateData", "state_data"], ["goto", "goto"], ["tokenData", "token_data"]]) {
    lines.push("      ~" + label + ":(Parse.Encoded " + string(tables[field]) + ")");
  }
  lines.push(
    "      ~node_names:" + string(tables.nodeNames),
    "      ~max_term:" + tables.maxTerm + " ~repeat_node_count:" + tables.repeatNodeCount,
    "      ~tokenizers:" + list(tables.tokenizers.map(ocamlTokenizer)),
    "      ~top_rules:" + list(Object.entries(tables.topRules).map(([name, [state, term]]) => pair(string(name), pair(state, term)))),
    "      ~token_prec:" + tables.tokenPrec,
  );
  if (tables.skippedNodes) lines.push("      ~skipped_nodes:" + list(tables.skippedNodes));
  if (tables.nodeProps) lines.push("      ~node_props:" + list(tables.nodeProps.map(nodeProperty)));
  if (tables.specialized) lines.push("      ~specialized:" + list(tables.specialized.map(ocamlSpecializer)));
  if (tables.dynamicPrecedences) {
    const entries = Object.entries(tables.dynamicPrecedences).map(([term, score]) => pair(term, score));
    lines.push("      ~dynamic_precedences:" + list(entries));
  }
  if (sources.length) {
    const contextual = sources.some(([, rules]) => rules.length > 1 || rules[0][0].length > 0);
    const entries = sources.map(([id, rules]) => pair(id, contextual
      ? list(rules.map(([context, names]) => pair(stringList(context), stringList(names))))
      : stringList(rules[0][1])));
    const source = contextual ? "contextual_highlight_source" : "highlight_source";
    lines.push("      ~prop_sources:[" + source + " " + list(entries) + "]");
  }
  return lines.concat("      ()").join("\n");
}

function ocamlCase({name, doc, top, strictError, golden, edit}) {
  const positioned = lines => "[\n" + lines.map(line => "          " + string(line) + ";").join("\n") + "\n        ]";
  const changed = value => [
    "{ from = " + value.from + "; to_ = " + value.to + "; replacement = " + string(value.replacement) + ";",
    "          changed_golden = " + positioned(value.golden) + " }",
  ].join("\n");
  return [
    "    { name = " + string(name) + ";",
    "      doc = " + string(doc) + ";",
    "      top = " + option(top, string) + "; strict_error = " + option(strictError, String) + ";",
    "      golden = " + positioned(golden) + ";",
    "      edit = " + option(edit, changed) + " };",
  ].join("\n");
}

const header = "(* Generated by tooling/lezer_lr/static/generate.cjs. See LICENSE for upstream attribution. *)";

function main(args) {
  const [workspace, directory, mode] = args;
  if (!workspace || !directory || args.length > 3 || (mode !== undefined && mode !== "--check")) {
    throw new Error("Usage: node generate.cjs WORKSPACE LR_ASSETS [--check]");
  }
  const requireOracle = requirePinned(workspace);
  const lr = requireOracle("@lezer/lr");
  const common = requireOracle("@lezer/common");
  const {getStyleTags} = requireOracle("@lezer/highlight");
  const fixtures = Object.entries(corpus).map(([file, cases]) => {
    const asset = loadAsset(directory, file);
    const parser = resolveReference(asset, lr, requireOracle);
    const sources = asset.bindings.length === 0 ? [] : parser.nodeSet.types.flatMap(type => {
      const rules = highlightRules(type, getStyleTags);
      return rules.length > 0 ? [[type.id, rules]] : [];
    });
    assert.equal(sources.length > 0, asset.bindings.length > 0);
    return [
      "  (" + string(file) + ",",
      ocamlSpec(asset.tables, sources) + ",",
      "   [",
      ...cases.map(definition => ocamlCase(observedCase(parser, definition, common, getStyleTags))),
      "   ]);",
    ].join("\n");
  });
  const generated = [header, "open Static_support", "open Lezer_lr", "open Lezer_common", "",
                     "let fixtures () = [", ...fixtures, "]", ""].join("\n");
  if (mode === "--check") assert.equal(fs.readFileSync(output, "utf8"), generated, "Fixture regeneration differs");
  else fs.writeFileSync(output, generated);
}

main(process.argv.slice(2));
