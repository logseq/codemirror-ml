# CodeMirror release oracle inventory

The release inventory reproduces the full upstream workspace, including
`legacy-modes`, `streamparser`, and the seven upstream `StreamLanguage` cases.
These packages and cases are outside the OCaml product scope. The pinned
manifest, npm lock, and historical CSV retain them for oracle reproduction.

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

## OCaml case coverage

Run from the repository root with Python 3.9 or newer. The validator uses
the committed manifest, the parity matrix, and the OCaml sources already in
the tree. It needs no upstream checkout or package installation.

```sh
python3 -B tooling/oracle/ocaml_coverage.py > ocaml-coverage-report.json
python3 -B -m unittest discover -s tooling/oracle -v
```

The JSON report lists every manifest package and suite, every upstream case
ID, its status and available OCaml registration evidence, and totals at
each level. The upstream lane comes from the manifest. The OCaml targets
come from the reviewed ledger. Each rejected input exits 1 with a JSON
`error` field. A valid partial ledger exits 0. Use
`--require-complete-ledger` to exit 2 with the full report while any case
is missing. Blocked and out-of-scope cases count as classified in that mode.
The seven out-of-scope cases retain their upstream IDs and count separately
from the 1,192 in-scope cases.

Edit [the ledger](../../test/oracle/codemirror-ocaml-coverage.json)
to add a suite using the manifest's `package` (its `workspace` value),
`path` and `commit`. Add `claims` for that suite. A claim selects an
array of exact manifest IDs in `cases`. Use `"all"` when one claim applies
to every case at the suite's pinned commit.

| Status | Evidence required |
| --- | --- |
| `covered` | Direct counterpart, with a `registration` object and `targets`. A direct browser case requires `melange-browser`. |
| `adapted` | A `registration` and `targets`, plus a `reason` explaining the change in fixture, API, or environment and the behavior the test retains. |
| `blocked` | A `reason` naming the dependency or behavior that prevents an equivalent case. |
| `out_of_scope` | A `reason` identifying the unsupported product behavior. The upstream case remains visible for traceability. |
| `missing` | Computed when a pinned case has no validated claim. |

`registration` names a repository-relative OCaml `file` under `test/`,
the unique OCaml `let` binding in `binding`, and the fixture key in `key`.
The extractor recognizes literal first fields of tuples in a named tuple
or list. Use `"title"` when the literal equals the full upstream title.
Supply an exact `prefix` to strip a suite prefix, or provide `name` for a
single renamed case. Use `"line"` when the fixture's first field is its exact
upstream source line and the pinned suite has just one case at that line.
Valid `targets` are `native`, `melange-node` and `melange-browser`.
The same OCaml registration may back multiple adapted cases when the
claim explains how that fixture exercises each selected case.

The report's `manual_requirements` lists missing IDs, candidate files and
required claim fields by suite. When a suite needs manual examination,
add a `review` with a concrete `reason` and the candidate OCaml source
`files` if known. To resolve a case, review the pinned TypeScript assertions
against the individual OCaml fixture, record the appropriate claim, and
remove the review note once all cases in the suite are classified. For
imperative runners and computed lists, expose a named literal fixture list
or extend the extractor with a checked registration pattern. The current
extractor leaves those cases missing. A partial adaptation of a multi-part
Mocha case, such as the autocomplete browser suite, requires a complete
counterpart before it can count as covered or adapted.

Refresh the generated coverage table after a ledger change and verify it
in a fresh report. The validator also checks the matrix's generated
upstream inventory against the pinned manifest. The remaining prose and
package-specific summaries retain their original scope and are outside
the validator's structured checks.

The optional `supplemental` array records local tests independently of upstream
case counts. Each entry specifies a pinned `package` and `commit`, its
`targets`, a literal title-keyed `registration` with `file` and `binding`, a
`scope`, and the remaining `gap`. The JSON report lists the validated local
titles under the package's `supplemental` field.

Run the Dune commands below with the pinned repository toolchain (OCaml 5.5.2,
opam 2.6.1, Dune 3.24.2, Melange 7.0.1-55) documented in the root README; do
not upgrade it independently.

```sh
python3 -B tooling/oracle/ocaml_coverage.py --write-matrix > ocaml-coverage-report.json
python3 -B tooling/oracle/ocaml_coverage.py > ocaml-coverage-report.json
opam exec -- dune build @all
opam exec -- dune runtest
opam exec -- dune build @melange-tests
```

The report establishes source mappings. Dune runner wiring, test execution,
and equivalence of assertions require separate evidence. Historical CSV
results, supplemental fixtures, upstream support files, and scenarios
inside a single registration are outside the case totals.

The optional `lezer_dependency_suites` array records parser dependencies'
test registrations. Each entry records the package, pinned commit, targets,
registration and case count. A registration can point to an OCaml file and
binding or to a text fixture with `# ` headings. The validator checks these
pins against the language inventory, and the JSON report includes each
registered case title and line number.
