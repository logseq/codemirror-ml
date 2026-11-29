# Language and editor state

The behavioral reference for this slice is `@codemirror/language` 6.13.1
([source revision](https://code.haverbeke.berlin/codemirror/language/commit/21a38068286652eceb17d8e02da88cbed52f8263)).
The language core uses the shared editor state and Lezer Common libraries. It
compiles for native OCaml and Melange.

## Language configuration and data

- The first language in facet precedence order controls parsing. Its state field
  is installed by the language facet and reinitializes when the winning
  language identity changes. Language extensions also install an editor
  language-data provider. `Language.Support` groups a language with arbitrary
  supporting extensions.
- Language data uses the editor state's existing typed keys, including
  `word_chars`. Dynamic contributions appear before language defaults. Nested
  and bracketed mounts can supply the innermost top-node facet. Sublanguages
  choose the first matching rule, extending or replacing the base with the
  selected facet's values.
- Region queries follow real tree children and mount overlays, returning
  document coordinates. An active root language covers the entire document,
  including content that has yet to be parsed.
- Plain languages accept a Lezer Common parser. LR languages use the integrated
  Lezer LR parser, preserving its context type across configuration, attaching
  the data facet to top nodes, and deriving nesting from parser wrappers.

## Incremental parsing and host integration

- A ParseContext owns a resumable partial parse, committed tree, parsed
  frontier, fragment list, viewport, and explicit skipped ranges. A single
  advance is indivisible. A time or caller-defined budget is checked between
  advances. Completed partial trees contribute open-ended reusable fragments.
- Language state snapshots expose an immutable tree. Forced progress may move
  the mutable context ahead of that snapshot. An editor transaction publishes
  that progress. Document edits remap reusable fragments, the viewport and
  skipped ranges, then start new parse work for the changed document. A
  replaced language starts with fresh fragments.
- State creation uses the initial 3,000-unit viewport. Creation and updates
  use the upstream 20 ms budget; the default ensure budget is 50 ms. The
  document input observes physical line breaks as LF and preserves UTF-16
  code units. It reads the editor's persistent text without flattening the
  document. The editor, Lezer input, and stream tokenizer share the immutable
  UTF-16 type so parser input chunks and slices can use the editor's storage.
- The worker receives a clock, idle scheduler, input-pending check where
  available, viewport, focus state and transaction dispatch through host
  callbacks. Idle work follows the pinned chunk, slice, viewport and
  parse-ahead limits. Asynchronous nested parsers use a typed readiness
  callback. Viewport moves invalidate reusable fragments for skipped ranges
  that become visible. An editor host connects worker creation, updates,
  focus and destruction to the view lifecycle.

## Indentation and fold state

- Indentation combines real State facets and typed Lezer node strategies.
  Service precedence distinguishes defer, skip and a column result including
  zero. Range indentation reuses the context with preceding line overrides.
  Input indentation uses a State transaction filter. A typed metadata
  predicate checks the new line prefix, and matching typing or completion
  appends the selected lines' indentation changes sequentially.
- Fold effects and persistent fold ranges use State and Lezer Common. Their
  transaction mapping and JSON shape are available without a UI. Placeholder
  widgets, gutter interaction and line-block commands need the view host.

## Package composition

`Codemirror_ml_language` exposes `Language`, `Parse_context`,
`Doc_input`, `Indent`, `Fold`, `Stream_parser`, and the integrated
`Highlight` module. The [StreamLanguage driver](specs/stream-language.md)
uses a typed tokenizer, Lezer tree checkpoints and the parse viewport.
The native clock is selected by default. A Melange
application includes `codemirror-ml.language_clock_melange` and
`codemirror-ml.weak_identity_map_melange` in its `melange.emit` libraries.

## Verification

Run native and Melange suites with the same pinned StreamLanguage, indent
unit and fold-state fixtures. Use controllable partial parsers, clocks and
scheduling callbacks to exercise syntax snapshots, fragment reuse, viewport
invalidation, typed metadata and scheduling. A generated two-top grammar
exercises configuration through the real LR runtime. The pinned JavaScript
syntax and LR timing cases need the generated JavaScript grammar and its
external tokenizers. The parity matrix records the upstream case mappings
and View host dependencies.
