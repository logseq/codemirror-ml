# CodeMirror release oracle inventory

Use Git, Python 3.9 or newer, Node 24.21.0, and npm 10.8.3. Browser
discovery uses Chrome by default or Firefox with `--browser firefox`.
Selenium can provision the browser and driver when needed. Choose a
workspace path outside this repository. The workspace contains the
checkouts, installed dependencies, and generated upstream build files.

```sh
python3 -B tooling/oracle/upstream_inventory.py --workspace ../codemirror-oracle --prepare --check
python3 -B -m unittest discover -s tooling/oracle
```

`--prepare` clones the pinned development harness and missing package
release tags, verifies all full commit IDs, and runs `npm ci` with the
[committed research lock](../../test/oracle/codemirror-upstream-npm-lock.json).
Subsequent runs can reuse the workspace without `--prepare`. The command
builds upstream, loads the Node and browser suites using upstream test
discovery and Mocha, and checks that each compiled suite maps to a tracked
TypeScript source. The browser lane uses the upstream Mocha page and
module server. Omit `--check` to regenerate the release manifest and the
marked block of the parity matrix.

Run executable behavior separately from the external workspace. On the
pinned harness, `npm test` selects Chrome by default. The explicit
`--chrome` flag is broken in that harness.

```sh
npm run test-node
npm test
npm test -- --firefox
```

For an EditorView reference run, use the installed test tool from the prepared
workspace. Its package argument selects the 24 Node and 369 browser cases for
`view`. The browser still uses the pinned development harness's module server.

```sh
node node_modules/@marijn/testtool/bin/testtool.js view
MOZ_HEADLESS=1 node node_modules/@marijn/testtool/bin/testtool.js --firefox view
```

A fresh preparation reproduced the manifest. On macOS arm64, the view-only
run passed all 393 cases on Firefox 161.0 with geckodriver 0.37.1. Chrome
158.0.8127.37 with ChromeDriver 158.0.8127.88 passed 387, with the six bidi
failures listed below. The detached-editor case passed in this run. Record the
browser and driver versions for comparisons since Selenium provisions these
outside the npm lock. The OCaml EditorView port can use the manifest IDs to
compare executions against the pinned TypeScript reference.

## Manifest format

[The JSON manifest](../../test/oracle/codemirror-upstream-manifest.json) uses
`schema_version: 1`. It contains the development harness commit, the
SHA-256 of the npm lock, per-runner totals, a historical capture summary,
and a `packages` array in upstream manifest order. Each package has a
canonical repository URL, workspace alias, npm package name, release tag,
full release commit, and tracked `test/` files. Each file has a
repo-relative path, canonical pinned source URL, SHA-256 of the Git blob
contents, and kind.

| File kind | Contents |
| --- | --- |
| `suite` | Runner lane (`node` or `browser`) and registered cases |
| `support` | Tracked code shared by tests |
| `fixture` | Tracked non-code test data |

Each case stores its Mocha full title, one-based TypeScript source line,
registration-time pending flag, and one-based occurrence for repeated
identical titles at that location. The `cm6:` ID hashes the package
workspace name, release commit, file path, line, title, and occurrence as a
compact ASCII-escaped JSON array. Use that ID when recording port evidence.
The single autocomplete Mocha registration also lists its 38 named
scenarios with their own source lines. They do not increase the Mocha count.

## Verified scope and limitations

- All 37 release commits are pinned. Mocha registers 745 Node cases and
  454 browser cases in 49 suites across 20 packages, with zero pending at
  registration time. The tracked test tree adds three support files and
  one data fixture. The 17 packages without suites remain in the inventory.
- The [historical CSV](../../test/oracle/codemirror-upstream-case-ledger.csv)
  keeps its original revisions, source locations, per-engine outcomes and
  errors. All 1,199 titles reconcile by workspace, lane, file and title,
  counting multiplicity. The capture used different source commits for 589
  rows across nine packages. Title reconciliation establishes identity at
  that granularity. Historical outcomes remain evidence for their recorded
  revisions and environments.
- Inventory discovery does not run test bodies or hooks. Runtime skips,
  failures, timing, and layout behavior belong in execution evidence. The
  manifest does not enumerate each assertion, randomized iteration, or
  inline fixture. Support and fixture references are package-level, and
  browser selection for discovery does not qualify browser, font, or viewport
  behavior.
- The scope is the 37-package CodeMirror workspace and its tracked test
  trees. Lezer and utility dependency suites, example templates, generated
  tests for zero-suite packages, differential transcripts, and Melange and
  native conformance evidence are separate work.

## Release execution on macOS

These runs used the pinned release workspaces on macOS 26.6.2 arm64 with
Node 24.21.0 and npm 10.8.3. Chrome 154.0.8037.93 used ChromeDriver
154.0.8037.92. Firefox 161.0 used geckodriver 0.37.1.

| Command | Result | Command wall time |
| --- | --- | ---: |
| `npm run test-node` | 745 passed | 1.37 s |
| `npm test -- --firefox` | 1,199 passed | 6.10 s |
| `npm test` (Chrome) | 1,192 passed, 7 failed | 4.45 s |

The Chrome run saw six visual-order failures in the LTR and RTL contexts
for `كودالمرآة`, `كود1234المرآة` and `كودabcالمرآة`, plus
`EditorView drawing notices it is added to the DOM even if initially detached`.
These cases retain their usual registration IDs and remain in the
upstream coverage denominator. [Pinned bidi source](https://code.haverbeke.berlin/codemirror/view/src/commit/139478818ccfd18b2625d3b6a7e5449087065225/test/webtest-bidi.ts#L72)
· [Pinned drawing source](https://code.haverbeke.berlin/codemirror/view/src/commit/139478818ccfd18b2625d3b6a7e5449087065225/test/webtest-draw.ts#L218)
