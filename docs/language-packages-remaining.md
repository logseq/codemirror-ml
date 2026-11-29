# Remaining official language packages

The language inventory pins the revisions, LR assets, callbacks and tests for
each CodeMirror package and Lezer dependency. This wave starts from integration
commit `4fb4bc7` and builds on the first wave's JSON, Java, Lezer and WAST ports.

## Parser and support contracts

- Own the raw parser under `lezer/<parser>` and the editor integration under
  `packages/<upstream-package>`. Keep the local Angular, Vue, Liquid, Less,
  SQL, YAML frontmatter and Jinja grammar bindings in their owning packages.
- Verify generated v14 table hashes with the inventory. Import numeric IDs from
  the generated term module. Keep encoded tables until parser initialization.
  Configure dialects and parser properties by sharing the loaded tables.
- Implement Markdown's handwritten Lezer parser as a shared Common parser with
  partial parsing, fragments, configurable extensions and mixed parsing.
- Preserve tree names, UTF-16 positions, recovery, reuse and the range edges
  of embedded parsers. Attach the upstream highlight selectors and modifiers.
- Wrap the parsers through production Language and State. Provide upstream
  indentation, folding, comments, close-bracket metadata, completion sources,
  keymaps and other opt-in support. Use the shared editor interfaces for
  extensions and keep UI hosts outside language packages.
- JavaScript, HTML and XML tag closing run through the view's ordered input
  handler facet. Handlers receive a UTF-16 replacement and can consult the
  normal transaction before dispatching their own. Markdown's URL paste
  extension reads plain clipboard text through the shared view event.
- Resolve the catalog's typed requests through lazy OCaml language support
  factories. Preserve request options, SQL dialects and host-selected async
  loading semantics, including cached success and recoverable failure.

The wave covers modern language packages. The pinned source and manifest of
each package can be used without legacy modes or StreamLanguage.

## Dependency order

JavaScript, Python, HTML and Markdown raw parsers can start independently.
HTML language support uses CSS and JavaScript. Markdown language support uses
Lezer Markdown and HTML. PHP, Angular, Vue, Liquid and Jinja language support
use HTML. Sass and Less reuse CSS's completion contract. C++, Go, Rust, SQL,
XML and YAML can each be integrated independently.

## Verification

Register every runnable pinned CodeMirror case under its stable oracle ID.
Track Lezer dependency tests separately. For zero-case packages, verify parser
trees, UTF-16 spans and representative editor APIs as supplemental cases.
Run shared fixtures on native and Melange, including incremental edit and
mixed-language behavior. Measure parsing/reuse and allocation on representative
large input. Record incomplete behavior and the verified test counts in the
parity matrix and coverage ledger.
