const { Session } = require("node:inspector");
const { resolve } = require("node:path");

const session = new Session();
session.connect();
session.post("HeapProfiler.startSampling", {
  samplingInterval: 32768,
  includeObjectsCollectedByMajorGC: true,
  includeObjectsCollectedByMinorGC: true,
}, (error) => {
  if (error) throw error;
  require(resolve(process.argv[2]));
  session.post("HeapProfiler.stopSampling", (stopError, { profile } = {}) => {
    session.disconnect();
    if (stopError) throw stopError;
    const bytes = profile.samples.reduce((sum, sample) => sum + sample.size, 0);
    console.log(`V8 sampled allocation: ${bytes} bytes in ${profile.samples.length} samples`);
  });
});
