import assert from "node:assert/strict";
import {execFileSync} from "node:child_process";
import {createHash} from "node:crypto";
import {readFileSync, writeFileSync} from "node:fs";
import {createRequire} from "node:module";
import {resolve} from "node:path";
import {ocamlString} from "../../../tooling/lang_packages/ocaml_source.mjs";

const [workspace, sourceCheckout, mode] = process.argv.slice(2);
assert(workspace && sourceCheckout && (mode === undefined || mode === "--check"),
       "Usage: node generate_cases.mjs ORACLE_WORKSPACE LEZER_YAML_CHECKOUT [--check]");

const inventory = JSON.parse(readFileSync(
  new URL("../../oracle/codemirror-language-packages.json", import.meta.url), "utf8"));
const yaml = inventory.lezer_packages.find(pkg => pkg.npm_package === "@lezer/yaml");
const requireOracle = createRequire(resolve(workspace, "package.json"));
for (const name of ["@lezer/yaml", "@lezer/generator", "@lezer/common", "@lezer/lr", "@lezer/highlight"]) {
  const entry = resolve(requireOracle.resolve(name), "../../package.json");
  assert.equal(requireOracle(entry).version, (inventory.toolchain[name] ?? yaml).version, name);
}

function source(file) {
  const bytes = execFileSync("git", ["-C", sourceCheckout, "show", yaml.commit + ":" + file.path]);
  assert.equal(createHash("sha256").update(bytes).digest("hex"), file.sha256, file.path);
  return bytes.toString("utf8");
}

const {parser} = requireOracle("@lezer/yaml");
const {fileTests} = requireOracle("@lezer/generator/test");
const runner = yaml.upstream_test_sources.find(file => file.path === "test/test-yaml.js");
assert.match(source(runner), /\bfileTests\b/);
const rows = [
  "(* Generated from the pinned @lezer/yaml fixtures by generate_cases.mjs.",
  "   Copyright (C) 2024 by Marijn Haverbeke <marijnh@gmail.com> and others.",
  "   MIT licensed. See lezer/yaml/LICENSE. *)",
  "",
  '[@@@ocamlformat "disable"]',
  "",
  "let upstream_cases =",
  "  [",
];
for (const file of yaml.upstream_test_sources.filter(file => file.path.endsWith(".txt"))) {
  const suite = /^test\/([^.]*)/.exec(file.path)[1];
  const occurrences = new Map();
  for (const test of fileTests(source(file), file.path)) {
    assert.equal(test.config, null, file.path + " / " + test.name);
    // Every fixture uses a tree of word-named nodes, with punctuation
    // ignored by the original runner. Retain the original expectation as
    // well as the complete tree and spans returned by the pinned parser.
    assert.match(test.expected, /^[A-Za-z0-9_,()\s]+$/);
    let failure;
    try {
      test.run(parser);
    } catch (error) {
      failure = error.message.split("\n", 1)[0].trimEnd();
      assert.match(failure, /^Expected |^Unexpected end of /);
    }
    const tree = parser.configure({strict: test.strict}).parse(test.text);
    const positions = [];
    tree.iterate({enter: ({from, to}) => { positions.push(from + ":" + to); }});
    const title = suite + " " + test.name;
    // The coverage ledger reads these literals as JSON strings. Keep the UTF-8
    // title intact so a named case can be registered without OCaml byte escapes.
    assert(!/[\x00-\x1f]/.test(title));
    // The upstream runner registers the same Flow Sequence title twice.
    // Keep both cases and distinguish repeated names by their occurrence.
    const occurrence = (occurrences.get(title) ?? 0) + 1;
    occurrences.set(title, occurrence);
    const registration = occurrence === 1 ? title : title + " (registration " + occurrence + ")";
    rows.push(
      "    (" + JSON.stringify(registration) + ",",
      "     (" + ocamlString(test.text) + ", " + test.strict + ",",
      "      " + ocamlString(test.expected) + ",",
      "      " + (failure === undefined ? "None" : "Some " + ocamlString(failure)) + ",",
      "      " + ocamlString(tree.toString()) + ",",
      "      " + ocamlString(positions.join(" ")) + "));",
    );
  }
}
rows.push("  ]", "");
const file = new URL("yaml_grammar_data.ml", import.meta.url);
const content = rows.join("\n");
if (mode === "--check") assert.equal(readFileSync(file, "utf8"), content);
else writeFileSync(file, content);
