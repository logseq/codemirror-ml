# Pinned language package inventory and LR data

The CodeMirror release oracle defines the 24 official noncore language and
theme packages, their commits, and their registered Mocha cases. This tool
joins that oracle with the dependency resolutions from its npm lock and the
tracked paths and source blobs from the corresponding Git commits.

## Inputs and output

- Inventory every official `lang-*`, `legacy-modes`, and `theme-one-dark` entry
  in oracle order. Require agreement between source package manifests, release
  oracle, and source pins. Include package-local sources, public entry points,
  build scripts, declared dependencies, grammar and generated artifacts, and
  source locations for highlight rules. Include test suite and fixture paths and
  report Node and browser registrations separately. Parser-dependency tests are
  recorded separately from the CodeMirror test denominator.
- Record the resolved Lezer parser packages and the build-time tools with full
  revisions where applicable, installed versions, npm URLs, and Subresource
  Integrity (SRI) from the lock. Inspect grammar and highlight sources in the
  pinned Lezer repositories. Keep checkouts, npm packages, and emitted parser
  modules outside the repository. Read tracked source as Git blobs.
- Generate CodeMirror-local LR input with the pinned build tool and extract the
  resolved Lezer LR input from the integrity-pinned npm ES modules. Preserve LR
  format version, encoded states, actions, goto and token data, node names,
  top rules, dialects, properties, numeric term constants where available, and
  ordered hook slots. Preserve symbolic references wherever data requires an
  OCaml implementation. Use an AST to distinguish JavaScript from literal data.
  Never substitute an empty parser, tokenizer, or specializer.
- Emit a deterministic JSON inventory (`schema_version: 1`) under
  `test/oracle`. The inventory records input hashes, upstream file references,
  asset summaries, and structured blockages. Emit one deterministic, compact
  JSON data asset per parser under its source package namespace in a requested
  output directory. Validate the serialized LR version and hash every generated
  asset. Its encoded tables can be read by a shared OCaml loader on native and
  Melange without a JavaScript runtime.
- Declare blockers at the granularity of the affected parser or package.
  Distinguish available static records, static records with symbolic runtime
  slots, and implementations with no LR data. Markdown is a handwritten
  parser, legacy modes are stream state machines, and One Dark is editor
  theme data. Record the corresponding behavior-bearing inputs for each.

## Verification

Regeneration with the same inputs must produce byte-identical output. Check
the inventory against the pinned suite counts and the generated data by hash.
Test accurate literal extraction, ordering and preservation of symbolic hooks,
and rejection of unsupported serialization formats or source shapes. Compare
local grammar data against the pinned published output where it is directly
comparable. Report parser and editor parity separately when the runtime
implementations exist.
