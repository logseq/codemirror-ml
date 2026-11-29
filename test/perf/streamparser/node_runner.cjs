const { Session } = require("node:inspector/promises");
const { resolve } = require("node:path");
const { performance } = require("node:perf_hooks");

const bench = require(resolve(process.argv[2]));
const [small, large, repeats, sampleCount, maxTimeRatio] = bench.settings;

async function measure(inspector, length, run) {
  for (let i = 0; i < sampleCount; i++) run();
  const elapsedSamples = [];
  for (let i = 0; i < sampleCount; i++) {
    const start = performance.now();
    run();
    elapsedSamples.push(performance.now() - start);
  }
  elapsedSamples.sort((a, b) => a - b);
  const elapsed = elapsedSamples[Math.floor(sampleCount / 2)];
  await inspector.post("HeapProfiler.startSampling", {
    samplingInterval: 1024,
    includeObjectsCollectedByMajorGC: true,
    includeObjectsCollectedByMinorGC: true,
  });
  run();
  const { profile } = await inspector.post("HeapProfiler.stopSampling");
  const sampledBytes = profile.samples.reduce((sum, sample) => sum + sample.size, 0);
  return {
    elapsed,
    rate: (length * repeats) / (elapsed * 1000),
    bytes: sampledBytes / repeats,
  };
}

async function main() {
  const inspector = new Session();
  inspector.connect();
  try {
    const smaller = bench.workloads(small);
    const larger = bench.workloads(large);
    for (const [index, [name, run]] of smaller.entries()) {
      const before = await measure(inspector, small, run);
      const after = await measure(inspector, large, larger[index][1]);
      const ratio = after.elapsed / before.elapsed;
      console.log(
        `Melange ${name}: ${before.rate.toFixed(1)} / ${after.rate.toFixed(1)} M code units/s, ` +
          `${before.bytes.toFixed(0)} / ${after.bytes.toFixed(0)} sampled allocated bytes per run, ` +
          `${ratio.toFixed(2)}x time`,
      );
      if (ratio > maxTimeRatio) throw new Error(`nonlinear scaling: ${name}`);
      if (after.bytes > 12 * before.bytes + 64 * 1024) {
        throw new Error(`nonlinear sampled allocation: ${name}`);
      }
    }
  } finally {
    inspector.disconnect();
  }
}

main().catch((error) => {
  console.error(error);
  process.exitCode = 1;
});
