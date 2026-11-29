const fs = require('node:fs');
const { parseArgs } = require('node:util');

const options = {
  'max-time-ratio': { type: 'string' },
  'max-allocation-ratio': { type: 'string' },
  'max-extra-retained-bytes': { type: 'string' },
  'max-scaling-ratio': { type: 'string' },
  'min-shared-fraction': { type: 'string' },
};

function readReport(path) {
  const rows = new Map();
  for (const line of fs.readFileSync(path, 'utf8').trimEnd().split('\n')) {
    const row = JSON.parse(line);
    if (row.schema_version !== 1) throw Error(`${path}: expected schema version 1`);
    const key = JSON.stringify([row.backend, row.case, row.size, row.size_unit]);
    const identifiers = [row.backend, row.case, row.size_unit];
    if (!identifiers.every(value => typeof value === 'string' && /^[\w./-]+$/.test(value)) ||
        ![row.size, row.iterations, row.warmup_iterations].every(nonnegativeInteger) ||
        row.iterations === 0 || !Array.isArray(row.samples) ||
        !Number.isSafeInteger(row.observation?.checksum)) {
      throw Error(`${path}: invalid benchmark metadata for ${key}`);
    }
    if (rows.has(key)) throw Error(`${path}: duplicate benchmark ${key}`);
    rows.set(key, row);
  }
  return rows;
}

function nonnegativeInteger(value) {
  return Number.isSafeInteger(value) && value >= 0;
}

function median(values) {
  if (!values.length || values.some(n => !Number.isFinite(n) || n < 0)) {
    throw Error('Expected nonnegative, finite samples');
  }
  const sorted = [...values].sort((a, b) => a - b);
  const middle = Math.floor(sorted.length / 2);
  return (sorted[middle] + sorted[Math.floor((sorted.length - 1) / 2)]) / 2;
}

function ratio(current, base) {
  if (base === 0) return current === 0 ? 1 : Infinity;
  return current / base;
}

function allocations(row) {
  const values = row.samples.map(sample => sample.allocated_bytes);
  return values.every(value => value === null) ? null : median(values);
}

function retainedGrowth(row) {
  if (row.retention === null) return null;
  const { before_bytes, after_bytes, growth_bytes } = row.retention;
  if (![before_bytes, after_bytes].every(nonnegativeInteger) ||
      growth_bytes !== after_bytes - before_bytes) {
    throw Error('Invalid retention measurement');
  }
  return growth_bytes;
}

function sharedFraction(sharing) {
  if (sharing === null) return null;
  const { before_nodes, after_nodes, shared_nodes } = sharing;
  if (![before_nodes, after_nodes, shared_nodes].every(nonnegativeInteger) ||
      shared_nodes > Math.min(before_nodes, after_nodes)) {
    throw Error('Invalid sharing measurement');
  }
  return after_nodes > 0 ? shared_nodes / after_nodes : null;
}

function time(row) {
  return median(row.samples.map(sample => sample.elapsed_seconds)) / row.iterations;
}

function compare(baseline, candidate, limits) {
  let failed = false;
  const covered = new Set();
  const series = new Map();
  const gate = (label, option, value, direction = 'max') => {
    if (limits[option] === undefined || value === null) return;
    covered.add(option);
    const limit = limits[option];
    if (direction === 'max' ? value > limit : value < limit) {
      failed = true;
      console.error(`${label}: ${option} measured ${value}, threshold ${limit}`);
    }
  };
  for (const [key, row] of candidate) {
    const base = baseline.get(key);
    if (!base) throw Error(`Missing baseline for ${key}`);
    if (base.iterations !== row.iterations || base.warmup_iterations !== row.warmup_iterations ||
        base.samples.length !== row.samples.length ||
        base.observation.checksum !== row.observation.checksum) {
      throw Error(`Incompatible sample configuration or workload checksum for ${key}`);
    }
    const label = `${row.backend} ${row.case} ${row.size} ${row.size_unit}`;
    const baseTime = time(base);
    const rowTime = time(row);
    const baseAlloc = allocations(base);
    const rowAlloc = allocations(row);
    const baseGrowth = retainedGrowth(base);
    const rowGrowth = retainedGrowth(row);
    if ((baseAlloc === null) !== (rowAlloc === null) ||
        (baseGrowth === null) !== (rowGrowth === null)) {
      throw Error(`Incompatible memory measurement capabilities for ${key}`);
    }
    const shared = sharedFraction(row.observation.sharing);
    const timeRatio = ratio(rowTime, baseTime);
    console.log(`${label}: median ${(rowTime * 1e9).toFixed(1)} ns/op, ${timeRatio.toFixed(2)}x baseline`);
    gate(label, 'max-time-ratio', timeRatio);
    gate(label, 'max-allocation-ratio', baseAlloc === null ? null : ratio(rowAlloc, baseAlloc));
    gate(label, 'max-extra-retained-bytes', baseGrowth === null ? null : rowGrowth - baseGrowth);
    gate(label, 'min-shared-fraction', shared, 'min');

    const seriesKey = `${row.backend} ${row.case} ${row.size_unit}`;
    if (!series.has(seriesKey)) series.set(seriesKey, []);
    series.get(seriesKey).push({ size: row.size, baseTime, rowTime });
  }
  for (const key of baseline.keys()) {
    if (!candidate.has(key)) throw Error(`Missing candidate for ${key}`);
  }
  for (const [label, sizes] of series) {
    if (sizes.length < 2) continue;
    sizes.sort((a, b) => a.size - b.size);
    const small = sizes[0];
    const large = sizes.at(-1);
    const baseScaling = ratio(large.baseTime, small.baseTime);
    const scaling = ratio(large.rowTime, small.rowTime);
    console.log(`${label}: ${small.size} to ${large.size}, ${scaling.toFixed(2)}x ns/op (baseline ${baseScaling.toFixed(2)}x)`);
    const measurable = Math.min(small.baseTime, small.rowTime, large.baseTime, large.rowTime) > 0;
    gate(label, 'max-scaling-ratio', measurable ? ratio(scaling, baseScaling) : null);
  }
  for (const option of Object.keys(limits)) {
    if (!covered.has(option)) throw Error(`No measurements available for --${option}`);
  }
  return failed ? 1 : 0;
}

try {
  const { values: limits, positionals } = parseArgs({ options, allowPositionals: true });
  if (positionals.length !== 2) {
    throw Error('Usage: node tooling/perf/compare.cjs [threshold options] baseline.jsonl candidate.jsonl');
  }
  for (const [option, text] of Object.entries(limits)) {
    const value = Number(text);
    if (text.trim() === '' || !Number.isFinite(value) || value < 0 ||
        (option === 'min-shared-fraction' && value > 1)) {
      throw Error(`Invalid threshold for --${option}: ${text}`);
    }
    limits[option] = value;
  }
  process.exitCode = compare(readReport(positionals[0]), readReport(positionals[1]), limits);
} catch (error) {
  console.error(error.message);
  process.exitCode = 2;
}
