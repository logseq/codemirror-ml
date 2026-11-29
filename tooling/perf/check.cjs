const assert = require('node:assert/strict');
const { execFileSync, spawnSync } = require('node:child_process');
const { mkdtempSync, rmSync, writeFileSync } = require('node:fs');
const { tmpdir } = require('node:os');
const { join } = require('node:path');

const [native, emitted] = process.argv.slice(2);
const args = [
  '--case', 'harness/smoke', '--iterations', '16',
  '--warmup', '4', '--samples', '2', '--retention',
];

function run(command, prefix, backend) {
  const stdout = execFileSync(command, [...prefix, ...args], { encoding: 'utf8' });
  const rows = stdout.trimEnd().split('\n').map(line => JSON.parse(line));
  assert.deepEqual(rows.map(row => row.size), [16_384, 65_536, 262_144]);
  for (const row of rows) {
    assert.equal(row.schema_version, 1);
    assert.equal(row.backend, backend);
    assert.equal(row.case, 'harness/smoke');
    assert.equal(row.size_unit, 'utf16_units');
    assert.equal(row.iterations, 16);
    assert.equal(row.warmup_iterations, 4);
    assert.equal(row.samples.length, 2);
    for (const sample of row.samples) {
      assert.ok(Number.isFinite(sample.elapsed_seconds) && sample.elapsed_seconds >= 0);
      if (backend === 'native') {
        assert.ok(Number.isSafeInteger(sample.allocated_bytes) && sample.allocated_bytes >= 0);
      } else {
        assert.equal(sample.allocated_bytes, null);
      }
    }
    const { before_bytes, after_bytes, growth_bytes } = row.retention;
    assert.ok(Number.isSafeInteger(before_bytes) && before_bytes > 0);
    assert.ok(Number.isSafeInteger(after_bytes) && after_bytes > 0);
    assert.equal(growth_bytes, after_bytes - before_bytes);
    assert.ok(Number.isInteger(row.observation.checksum));
    assert.deepEqual(row.observation.counters, { positions_visited: 16 });
    assert.deepEqual(row.observation.sharing, {
      before_nodes: 2, after_nodes: 2, shared_nodes: 1,
    });
  }
  return rows;
}

const nativeRows = run(native, [], 'native');
const nodeRows = run(process.execPath, ['--expose-gc', emitted], 'melange-node');
assert.deepEqual(
  nativeRows.map(row => row.observation),
  nodeRows.map(row => row.observation),
);
console.log('Performance report contract passed in native and Melange/Node.');

const dir = mkdtempSync(join(tmpdir(), 'codemirror-perf-'));
try {
  const compare = require.resolve('./compare.cjs');
  const base = join(dir, 'base.jsonl');
  const candidate = join(dir, 'candidate.jsonl');
  const write = (path, rows) => writeFileSync(path, rows.map(row => JSON.stringify(row)).join('\n'));
  const rows = nativeRows.map(row => ({
    ...row,
    samples: row.samples.map(() => ({ elapsed_seconds: 1, allocated_bytes: 100 })),
    retention: { before_bytes: 100, after_bytes: 200, growth_bytes: 100 },
  }));
  write(base, rows);
  const cases = [
    ['max-time-ratio', '1', 0, () => {}],
    ['max-time-ratio', '2', 1, row => { row.samples[0].elapsed_seconds = 4; }],
    ['max-allocation-ratio', '2', 1, row => { row.samples[0].allocated_bytes = 400; }],
    ['max-extra-retained-bytes', '100', 1, row => {
      row.retention.after_bytes += 101;
      row.retention.growth_bytes += 101;
    }],
    ['max-scaling-ratio', '2', 1, row => { row.samples[0].elapsed_seconds = 4; }],
    ['min-shared-fraction', '0.5', 1, row => { row.observation.sharing.shared_nodes = 0; }],
    ['max-time-ratio', '1', 2, row => { row.iterations = 0; }],
  ];
  for (const [option, limit, status, mutate] of cases) {
    const changed = structuredClone(rows);
    mutate(changed.at(-1));
    write(candidate, changed);
    const result = spawnSync(process.execPath, [compare, base, candidate, `--${option}`, limit], {
      encoding: 'utf8',
    });
    assert.equal(result.status, status, result.stderr);
    if (status === 1) assert.ok(result.stderr.includes(option), result.stderr);
  }
} finally {
  rmSync(dir, { recursive: true, force: true });
}
console.log('Performance regression comparison contract passed.');
