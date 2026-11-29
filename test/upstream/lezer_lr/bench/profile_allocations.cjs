// Sample allocation volume, including objects already reclaimed by the GC.
const { Session } = require("node:inspector");
const { resolve } = require("node:path");

const session = new Session();
session.connect();

function post(operation, options) {
  let result;
  session.post("HeapProfiler." + operation, options, (error, response) => {
    if (error) throw error;
    result = response;
  });
  if (!result) throw new Error("Expected the local inspector reply synchronously");
  return result;
}

globalThis.cmLrBenchStartSampling = () => post("startSampling", {
  samplingInterval: 4096,
  includeObjectsCollectedByMajorGC: true,
  includeObjectsCollectedByMinorGC: true,
});
globalThis.cmLrBenchStopSampling = () =>
  post("stopSampling").profile.samples.reduce((bytes, sample) => bytes + sample.size, 0);

try {
  require(resolve(process.argv[2]));
} finally {
  session.disconnect();
}
