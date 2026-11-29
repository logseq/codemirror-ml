const { Session } = require("node:inspector");
const { resolve } = require("node:path");

const session = new Session();
session.connect();

function post(operation, options) {
  let completed = false;
  let result;
  session.post("HeapProfiler." + operation, options, (error, response) => {
    if (error) throw error;
    completed = true;
    result = response;
  });
  if (!completed) throw new Error("Expected the local inspector reply synchronously");
  return result;
}

globalThis.cmRegexpBenchStartSampling = () => post("startSampling", {
  samplingInterval: 4096,
  includeObjectsCollectedByMajorGC: true,
  includeObjectsCollectedByMinorGC: true,
});
globalThis.cmRegexpBenchStopSampling = () => {
  const { profile } = post("stopSampling");
  return profile.samples.reduce((bytes, sample) => bytes + sample.size, 0);
};

try {
  require(resolve(process.argv[2]));
} finally {
  session.disconnect();
}
