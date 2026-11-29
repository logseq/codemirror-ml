const assert = require("node:assert/strict");
const fs = require("node:fs");
const os = require("node:os");
const path = require("node:path");

const original = process.argv[2];
const scratch = fs.mkdtempSync(path.join(os.tmpdir(), "codemirror-typed-key-"));

function loadCopy(name) {
  const modules = path.join(scratch, name, "node_modules");
  fs.cpSync(original, modules, { recursive: true, dereference: true });
  return require(path.join(modules, "codemirror-ml.state.typed_key", "transaction.js"))
    .State_effect;
}

try {
  const first = loadCopy("first");
  const second = loadCopy("second");
  const firstKey = first.create();
  const secondKey = second.create();
  assert.notEqual(first.same(firstKey, firstKey), undefined);
  assert.equal(first.same(firstKey, secondKey), undefined);
  assert.equal(first.project(firstKey, second.pack(secondKey, "value")), undefined);
  console.log("typed key: isolated Melange bundles do not share witnesses");
} finally {
  fs.rmSync(scratch, { recursive: true, force: true });
}
