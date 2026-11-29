const { Session } = require("node:inspector");
const { resolve } = require("node:path");

const session = new Session();
session.connect();
session.post(
  "HeapProfiler.startSampling",
  {
    samplingInterval: 32768,
    includeObjectsCollectedByMajorGC: true,
    includeObjectsCollectedByMinorGC: true,
  },
  (error) => {
    if (error) throw error;
    require(resolve(process.argv[2]));
    session.post("HeapProfiler.stopSampling", (error, { profile }) => {
      if (error) throw error;
      const bytes = profile.samples.reduce((total, sample) => total + sample.size, 0);
      console.log(`V8 sampled allocation estimate across the entire workload: ${bytes} bytes`);
      session.disconnect();
    });
  },
);
