const assert = require("node:assert/strict");
const fs = require("node:fs");
const os = require("node:os");
const path = require("node:path");

const original = process.argv[2];
const scratch = fs.mkdtempSync(path.join(os.tmpdir(), "codemirror-typed-key-"));

function loadCopy(name) {
  const modules = path.join(scratch, name, "node_modules");
  fs.cpSync(original, modules, { recursive: true, dereference: true });
  return {
    state: require(path.join(modules, "codemirror-ml.state", "typed_key.js")),
    plugin: require(path.join(modules, "codemirror-ml.view", "extension.js")).View_plugin,
  };
}

try {
  const first = loadCopy("first");
  const second = loadCopy("second");
  const stateKey = first.state.create();
  const otherStateKey = second.state.create();
  assert.notEqual(first.state.equal(stateKey, stateKey), undefined);
  assert.equal(first.state.equal(stateKey, otherStateKey), undefined);

  const definition = first.plugin.create();
  const instance = second.plugin.pack(second.plugin.create(), "value");
  assert.equal(first.plugin.project(definition, instance), undefined);
  console.log("typed identity: isolated Melange bundles do not share witnesses");
} finally {
  fs.rmSync(scratch, { recursive: true, force: true });
}
