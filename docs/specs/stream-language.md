# StreamLanguage specification

Port `@codemirror/language` 6.13.1's `src/stream-parser.ts` and seven
`test/test-stream-parser.ts` cases at upstream revision
`21a38068286652eceb17d8e02da88cbed52f8263`.

## Public contract

`Stream_parser.define` accepts a typed stream tokenizer, an optional table
mapping style names to lists of Lezer Highlight tags, and an optional
context-aware indentation callback. It yields an ordinary, non-nesting
`Language.t` whose parser can run directly or through the editor's syntax
state. Preserve `String_stream` and the result-returning `read_token` helper.
The tokenizer's explicit state constructor and copy operations supply the
OCaml equivalents of the upstream state hooks.

The `Document` node carries the language data facet and tree indentation
strategy. Emitted named nodes carry the corresponding existing Lezer Highlight
tags. Preserve the legacy aliases, space-separated tag groups, dot modifiers,
one-time diagnostics, and configurable merging of adjacent equal tokens.

## Parsing, storage, and indentation

- Consume input and report positions in UTF-16 code units. Read logical input
  lines across disjoint parse ranges and map token endpoints through skipped
  gaps with the upstream start/end bias. Stop trying after ten tokenizer calls
  without forward progress.
- Advance in 512-code-unit chunks, with line-local tokenization, an upstream
  long-line cutoff, packed Lezer tree buffers, and one private state snapshot
  per chunk. Incremental edits reuse the compatible prefix and copy its
  checkpoint state before mutating it.
- Use the active parse context's viewport and indentation settings. Skip
  forward when the viewport starts more than 100,000 code units beyond the
  reused frontier and record skipped intervals for invalidation when visible.
  Honor the stop frontier and finish whole lines as upstream does.
- Resolve indentation from the closest eligible checkpoint, replaying input
  with the applicable indentation override and simulated line handling.
  Bound indentation replay to 10,000 code units.

## Verification

Run the same seven upstream cases natively and in Melange under Node.js.
Use typed callback fixtures to exercise direct parsing, state reuse,
checkpoint-based indentation, far viewport and viewport limits, ranges with
gaps, and custom highlight token types. Control the parse clock for deterministic
editor-state assertions. View integration and language-specific modes are
outside this driver.
