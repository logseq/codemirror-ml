const { Session } = require("node:inspector")
const { resolve } = require("node:path")

const { prepare, updates } = require(resolve(process.argv[2]))
const mode = process.argv[3]
const run = prepare(mode)
global.gc()
const session = new Session()
const post = (method, params) => new Promise((resolve, reject) => {
  session.post(method, params, (error, result) => error ? reject(error) : resolve(result))
})
session.connect()

async function main() {
  const start = performance.now()
  const shared = run()
  const elapsed = performance.now() - start
  await post("HeapProfiler.startSampling", {
    samplingInterval: 32768,
    includeObjectsCollectedByMajorGC: true,
    includeObjectsCollectedByMinorGC: true,
  })
  run()
  const { profile } = await post("HeapProfiler.stopSampling")
  const bytes = profile.samples.reduce((sum, sample) => sum + sample.size, 0)
  console.log(`Melange/Node ${mode}: ${updates} updates, ${elapsed.toFixed(2)} ms, ${bytes} sampled allocated bytes (${profile.samples.length} samples), ${shared} shared root tiles`)
}

main().catch((error) => {
  console.error(error)
  process.exitCode = 1
}).finally(() => session.disconnect())
