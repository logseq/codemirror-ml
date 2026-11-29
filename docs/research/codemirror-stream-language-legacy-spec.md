# Stream language and legacy modes

This slice uses Streamparser 6.0.0, Language 6.13.1 and Legacy Modes 6.5.5 at the
revisions in the [parity matrix](../parity-matrix.md).

## Stream language

- Keep reusable tokenizer callbacks and the UTF-16 line cursor in Streamparser.
  The editor-independent driver in Language owns the retry guard, line parsing,
  checkpointing and indentation replay. Adapt it to EditorState with the state
  tab-size facet and a precedence-ordered indentation unit.
- A tokenizer may switch state without moving up to nine times. A tenth call
  without progress reports a typed error. Skip empty styles, retain offsets in
  UTF-16 code units, and merge adjacent equal styles only when requested.
  Keep line breaks as gaps, dispatch the blank-line callback for parseable
  empty lines, and enforce the upstream maximum line scan boundary.
- Snapshot mutable parser state with the supplied copy callback. Preserve
  snapshot isolation for modes whose upstream copies are independent. If the
  upstream mode shares mutable state across copies and the sharing changes
  public behavior, preserve it and record the specific case in the parity matrix.
  Reuse completed prefix chunks after a document edit and preserve upstream
  indentation replay limits. Build compact Lezer trees in the integrated
  Language driver and preserve raw tokenizer callbacks in Streamparser.
- Respect the initial viewport size, map viewport updates through edits and
  restart at distant viewports. Resume skipped regions when they come into view.
- Expose language metadata via typed EditorState data keys at the same
  precedence as other metadata contributors. Retain the distinction between
  a mode's electric metadata and the indentation-on-input property consumed
  by the editor command.

## Legacy modes

- Mirror the published `mode/<name>` files as separate OCaml modules. Give every
  implemented module an explicit interface and private tokenizer state. Port
  every public export in a mode before recording that mode as complete. Keep
  runtime helpers shared where downstream modes depend on them.
- Mode callbacks run in the same pure OCaml implementation on both runtimes.
  Preserve upstream null/empty styles, UTF-16 positions, copy behavior, tabs,
  multiline state, metadata and electric and indent behavior. Compile regex
  rules once and avoid rescanning or copying lines in token-by-token hot loops.
- The machine-readable coverage ledger enumerates all 103 published files at
  the pin. Each entry records status, exports and evidence. Use explicit
  incomplete rows where a pinned module or any of its behavior is missing.
  Test mode callbacks at the stream boundary and run the same OCaml cases in
  native and Node through Melange. The pinned packages have no upstream test
  files of their own. Derive supplemental fixtures by running the pinned
  tokenizer and preserve upstream results, including counterintuitive results.
  Port the Language package's stream-language assertions at the same observable
  boundary where possible. Verify tree text, node positions, and custom
  token tags against the Lezer tree built from the stream parser.

## Acceptance

The tests cover progress, multiline and blank input, UTF-16 spans, merge
behavior, checkpoint isolation and reuse, indentation replay and metadata
wiring, and behavior of the implemented legacy modes. Exact counts and
outstanding Lezer, EditorView and mode work belong in the parity matrix.
All three repository Dune gates must succeed before publishing the branch.
