# CodeMirror language package inventory

Use Git, Python 3.9 or newer, Node 24.21.0, and npm 10.8.3. All upstream
checkouts, npm tarballs, installations, and generated LR data live in
external directories. The generator uses the release oracle's npm lock and
does not require a browser.

```sh
python3 -B tooling/lang_packages/inventory.py \
  --workspace ../codemirror-language-oracle \
  --lezer-sources ../codemirror-lezer-sources \
  --output-dir ../codemirror-lr-data --prepare

python3 -B tooling/lang_packages/inventory.py \
  --workspace ../codemirror-language-oracle \
  --lezer-sources ../codemirror-lezer-sources \
  --output-dir ../codemirror-lr-data --check

python3 -B -m unittest discover -s tooling/lang_packages
CM_ORACLE_WORKSPACE=../codemirror-language-oracle CM_LR_DATA=../codemirror-lr-data \
  node --test tooling/lang_packages/lr_data.test.cjs
```

`--prepare` populates missing inputs. Subsequent runs can reuse them offline.
`--check` regenerates in memory and compares the manifest and every expected
asset byte for byte. Use an empty output directory for a standalone export.

## Manifest and asset schemas

The [manifest](../../test/oracle/codemirror-language-packages.json) uses
`schema_version: 1`. Its top-level fields are `inputs` (hashes of the
release oracle and pin files), `toolchain` (npm resolution and integrity),
`summary`, `packages` (official workspace order), and `lezer_packages`
(parser dependencies and generator).

- A package has an npm name, release version, canonical repository and Git
  commit, source files with roles and SHA-256 hashes, license references, entry
  points, scripts, and declared dependency ranges. CodeMirror dependency
  edges also record lock resolutions, including workspace links and nested
  versions. The parser dependency edges link to `lezer_packages` by npm name.
- `highlight_sources` and `mixed_parser_sources` record source locations.
  A source path resolves at `<repository>/src/commit/<commit>/<path>`.
  `stream_mode_subpaths` records all 103 published legacy mode modules,
  including the simple-mode helper. Their original source modules contain
  the token classifications and state machines.
- Official `tests` include exact per-lane suite, case, and pending counts,
  plus tracked files with hashes. Join the package and test path to the
  [release oracle](../../test/oracle/codemirror-upstream-manifest.json) for
  case IDs and titles. Parser dependencies have a separate
  `upstream_test_sources` list. Dependency test registrations are outside
  this denominator.
- Parser records link the grammar, generated parser and term module hashes,
  and SRI-checked npm bundle. Where distributed separately, the manifest also
  records the published standalone parser and term files. Go and Python ship
  the generated tables only in their bundles. All 12 published standalone
  term maps match regeneration.
- Each `parser_assets` entry records the asset path and SHA-256, serialized
  version, ordered top rules, source/published comparison and `blockages`.
  Status `static_data` means the raw parser requires no external bindings.
  Status `data_with_blockages` includes a binding ID and slot for each
  required tokenizer, context, property source, or external specializer.
  Package-level blockages track editor adapter work and non-LR implementations.

An LR asset has `schema_version: 1`, `package`, `source_commit`,
`grammar`, `origin`, `tables`, `terms`, and `bindings`. The file
name uses the npm package and grammar stem, for example
`codemirror/lang-yaml/frontmatter.lr.json` or `lezer/yaml/yaml.lr.json`.
The compact v14 `states` string encodes unsigned 32-bit entries.
`stateData`, `goto`, and `tokenData` encode unsigned 16-bit entries.
Keep those strings encoded until a parser is loaded and share the decoded
tables across dialect configurations. Parse ordered JSON arrays and retain
the insertion order of `topRules`, whose first entry is the default.

An object `{"$binding": n}` refers to zero-based `bindings[n]`. The
source module and export identify imported callbacks or property sources.
Diagnostic source expressions and line numbers refer to the generated parser
module for `generated_grammar` and to the npm ESM bundle for
`published_module`. An object `{"$local_token_group":[data, precedence,
fallback?]}` supplies the positional constructor arguments. An object
`{"$specialize_lookup":[[word,code],...]}` maps exact string keys to
Lezer's encoded term and extend bits with a default of `-1`.
An asset with unresolved slots needs typed OCaml registrations before
deserialization. No JavaScript runs when an OCaml consumer reads the data.

## Emit OCaml parser modules

After exporting the inventory, run the emitter to generate or verify the
checked-in parser data for all 22 LR assets.

```sh
node tooling/lang_packages/generate_ocaml.mjs ../codemirror-lr-data
node tooling/lang_packages/generate_ocaml.mjs ../codemirror-lr-data --check
```

The emitter verifies the asset hash and writes paired `.ml` and `.mli`
files. The generated descriptor retains compact tables and names each
required property source, tokenizer, context tracker, or external
specializer as a typed argument. Static word specializers match UTF-16 code
units directly. Wrapper code supplies the exported bindings and deserializes
the descriptor once. Subsequent parser configurations share the tables.
Binding code can use `Parser_data.Terms.t_<upstreamName>` for pinned term IDs.

To emit a different inventory asset, supply its relative asset path and the
output stem after the asset directory.

## Inventory

All counts come from the pinned release oracle. All 24 packages have zero
browser registrations. Jinja includes one text fixture.

| Package | Parser inputs | Node suites | Node cases |
| --- | --- | ---: | ---: |
| lang-javascript | Lezer JavaScript | 2 | 22 |
| lang-java | Lezer Java | 0 | 0 |
| lang-json | Lezer JSON | 0 | 0 |
| lang-cpp | Lezer C++ | 0 | 0 |
| lang-php | Lezer PHP, HTML integration | 0 | 0 |
| lang-python | Lezer Python | 1 | 16 |
| lang-go | Lezer Go | 1 | 13 |
| lang-css | Lezer CSS | 0 | 0 |
| lang-sass | Lezer Sass, CSS completions | 0 | 0 |
| lang-html | Lezer HTML, JavaScript and CSS integration | 1 | 17 |
| lang-sql | Local SQL grammar and dialect callbacks | 2 | 56 |
| lang-rust | Lezer Rust | 0 | 0 |
| lang-xml | Lezer XML | 1 | 17 |
| lang-markdown | Handwritten Lezer Markdown, HTML integration | 1 | 57 |
| lang-lezer | Lezer grammar-language parser | 0 | 0 |
| lang-wast | Local WAST grammar | 0 | 0 |
| lang-angular | Local Angular grammar, HTML and JavaScript integration | 0 | 0 |
| lang-vue | Local Vue grammar, HTML and JavaScript integration | 0 | 0 |
| lang-liquid | Local Liquid grammar, HTML integration | 1 | 26 |
| lang-less | Local Less grammar, CSS completions | 1 | 21 |
| lang-yaml | Lezer YAML and local frontmatter grammar | 0 | 0 |
| lang-jinja | Local Jinja grammar, HTML integration | 2 | 37 |
| legacy-modes | 103 stream mode modules | 0 | 0 |
| theme-one-dark | Theme palette, editor styles and syntax tags | 0 | 0 |
| **Total** | **8 local LR grammars and 14 Lezer LR dependencies** | **13** | **282** |

The regenerated v14 static tables match the published data for 16 grammars.
Six more (C++, Go, HTML, Sass, Jinja, Less) differ only by duplicate entries
in the published trailing token-precedence list. The tool verifies the
unchanged state-data prefix and first-occurrence order used by Lezer's
`overrides` function. The current 22 assets therefore all carry the
regenerated numeric term IDs. Callback slot shape and order are compared.
The callback implementations remain upstream source inputs.

WAST, Vue, and YAML frontmatter have fully static raw LR data. Nineteen raw
parsers still need binding implementations or property sources. Highlight
locations identify rules to translate. Indentation, folding, language
metadata, nested parse configuration, completions, lint, commands, and theme
behavior are adapter work. Markdown needs its handwritten incremental
parser and extensions. Legacy modes need stream state and token styles.
One Dark needs editor style and highlight precedence on both targets.

## Lezer dependency test corpus

The dependency test corpus records expected trees and UTF-16 node spans
from the pinned JSON, Java, and Lezer parsers. It also includes the
official grammar sources used by the Lezer test runner.

```sh
node tooling/lang_packages/generate_grammar_cases.mjs \
  ../codemirror-language-oracle ../codemirror-lezer-sources --check
```

Omit `--check` to regenerate the checked-in corpus. Use the prepared
inventory workspace to resolve the pinned JavaScript packages.

## Implementation order

1. Land the shared v14 LR reader, typed hook registration, and Lezer
   highlighting contracts. Load the WAST table as the first end-to-end check
   and use JSON as the first property-source check. Run both through native
   and Melange with full and incremental parse fixtures.
2. Port JavaScript and CSS in parallel, then HTML with their embedded
   parsers. Unblock Angular, Vue, PHP, Liquid, and Jinja from HTML. Start the
   handwritten Markdown parser in parallel, then wire HTML and code fences.
3. Parallelize the remaining independent grammar and adapter ports, including
   SQL dialects, Python, Go, Java, C++, Rust, XML, YAML/frontmatter, and Lezer.
   Pair Sass and Less with the CSS completion contract.
4. Port legacy mode groups once the stream contracts are ready. Port One
   Dark against the editor/theme interfaces in parallel. Run every matching
   release case on both targets and add differential behavior coverage for
   all 14 packages with zero registered cases.
