const { Session } = require("node:inspector/promises");
const path = require("node:path");
const { performance } = require("node:perf_hooks");
const { parseArgs } = require("node:util");

const samplingInterval = 16_384;

function positiveInteger(value, flag) {
  if (value === undefined) return undefined;
  const number = Number(value);
  if (!Number.isInteger(number) || number < 1 || number > 2_147_483_647) {
    throw new Error(`${flag} requires a positive Melange integer`);
  }
  return number;
}

async function sampleAllocations(session, run, prepared, iterations) {
  global.gc();
  await session.post("HeapProfiler.startSampling", {
    samplingInterval,
    includeObjectsCollectedByMajorGC: true,
    includeObjectsCollectedByMinorGC: true,
  });
  run(prepared, iterations);
  const { profile } = await session.post("HeapProfiler.stopSampling");
  const estimatedBytes = profile.samples.reduce((sum, sample) => sum + sample.size, 0);
  return { bytesPerOp: estimatedBytes / iterations, samples: profile.samples.length };
}

async function main() {
  const { positionals, values } = parseArgs({
    allowPositionals: true,
    options: {
      case: { type: "string" },
      size: { type: "string" },
      iterations: { type: "string" },
    },
  });
  if (positionals.length !== 1 || !global.gc) {
    throw new Error(
      "Usage: node --expose-gc run_melange.cjs ENTRY.js [--case NAME] [--size N] [--iterations N]",
    );
  }
  const { catalog, prepare, run, warmup_iterations } = require(path.resolve(positionals[0]));
  const sizeOverride = positiveInteger(values.size, "--size");
  const iterationsOverride = positiveInteger(values.iterations, "--iterations");
  const cases = catalog.filter(([name]) => values.case === undefined || values.case === name);
  if (cases.length === 0) throw new Error(`Unknown workload ${values.case}`);
  if (
    sizeOverride !== undefined &&
    !cases.some(([, scales]) => scales.some(([size]) => size === sizeOverride))
  ) {
    throw new Error("--size must be a listed size for the selected workload(s)");
  }

  const session = new Session();
  session.connect();
  try {
    console.log(
      "case,size,iterations,seconds,ops_per_second,bytes_per_op,allocation_growth_vs_smallest,allocation_samples",
    );
    for (const [name, scales] of cases) {
      let baseline;
      for (const [size, defaultIterations] of scales) {
        if (sizeOverride !== undefined && sizeOverride !== size) continue;
        const iterations = iterationsOverride ?? defaultIterations;
        const prepared = prepare(name, size);
        run(prepared, warmup_iterations(iterations));
        global.gc();
        const started = performance.now();
        run(prepared, iterations);
        const seconds = (performance.now() - started) / 1_000;

        const { bytesPerOp, samples } = await sampleAllocations(session, run, prepared, iterations);
        if (size === scales[0][0] && bytesPerOp > 0) baseline = bytesPerOp;
        const growth = baseline === undefined || samples === 0 ? "" : (bytesPerOp / baseline).toFixed(3);
        console.log([
          name,
          size,
          iterations,
          seconds.toFixed(6),
          (iterations / seconds).toFixed(2),
          samples === 0 ? "" : bytesPerOp.toFixed(2),
          growth,
          samples,
        ].join(","));
      }
    }
  } finally {
    session.disconnect();
  }
}

main().catch((error) => {
  console.error(error.message);
  process.exitCode = 1;
});
