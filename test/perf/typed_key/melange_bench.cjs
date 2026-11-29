const assert = require("node:assert/strict");
const { Session } = require("node:inspector/promises");
const path = require("node:path");
const { create, pack, hit, miss } = require(path.resolve(process.argv[2]));

function totalSampledBytes(node) {
  return node.selfSize + node.children.reduce((sum, child) => sum + totalSampledBytes(child), 0);
}

async function measure(session, label, operations, run) {
  global.gc?.();
  const before = process.hrtime.bigint();
  const result = run();
  const elapsed = Number(process.hrtime.bigint() - before) / 1e9;

  global.gc?.();
  await session.post("HeapProfiler.startSampling", {
    samplingInterval: 4096,
    includeObjectsCollectedByMajorGC: true,
    includeObjectsCollectedByMinorGC: true,
  });
  run();
  const { profile } = await session.post("HeapProfiler.stopSampling");
  const bytes = totalSampledBytes(profile.head);
  console.log(`${label} ${operations} ops ${(operations / elapsed).toFixed(0)} ops/s ${(bytes / operations).toFixed(2)} sampled B/op`);
  return result;
}

async function main() {
  const count = Number(process.argv[3] ?? 100000);
  const repeats = Number(process.argv[4] ?? 20);
  assert(Number.isInteger(count) && count > 0);
  assert(Number.isInteger(repeats) && repeats > 0 && count * repeats <= 0x7fffffff);

  const warmKeys = create(5000);
  const warmValues = pack(warmKeys);
  hit(warmKeys, warmValues, 5);
  miss(warmValues, 5);

  const session = new Session();
  session.connect();
  try {
    const keys = await measure(session, "create", count, () => create(count));
    const values = pack(keys);
    const operations = count * repeats;
    assert.equal(await measure(session, "hit", operations, () => hit(keys, values, repeats)), operations);
    assert.equal(await measure(session, "miss", operations, () => miss(values, repeats)), operations);
  } finally {
    session.disconnect();
  }
}

main().catch((error) => {
  console.error(error);
  process.exitCode = 1;
});
