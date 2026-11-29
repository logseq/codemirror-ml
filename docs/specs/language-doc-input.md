# CodeMirror document input

This module ports [`DocInput` from `@codemirror/language` 6.13.1](https://code.haverbeke.berlin/codemirror/language/src/commit/21a38068286652eceb17d8e02da88cbed52f8263/src/language.ts).
`Codemirror_ml_language.Doc_input.create` adapts a `Codemirror_ml_state.Text.t`
to a `Lezer_common.Input.t`.

## Contract

- The length and all offsets count UTF-16 code units. Slices preserve lone
  surrogates and may start or end between the halves of a surrogate pair.
- `line_chunks` is true. At a position within a logical line, `chunk` returns
  the remaining text of that line. At a structural break it returns one LF.
  At EOF it returns the empty sequence. Consecutive empty lines therefore
  produce consecutive LF chunks and a trailing empty line ends at EOF.
- `read` returns a half-open document slice, rendering structural breaks as
  LF. It follows `Text.slice_string` for clipped bounds and reversed ranges.
- Every valid chunk request is independent of previous requests. Sequential
  traversal, repeated positions, backwards seeks, and seeks after EOF return
  the same chunks as a fresh input. The adapter clamps positions outside the
  parser's offset domain to the nearest document boundary.

Lezer provides in-range chunk positions and ascending read endpoints. For
calls outside that domain, the adapter applies the bounds rules above
consistently, even when upstream's cursor cache can make such calls
history-dependent.

## Implementation and verification

Keep one state cursor and one converted chunk per input. The cursor advances
from the end of the cached chunk. Repeated requests within that chunk reuse
its Lezer text, and reads contained by the cache use a constant-time slice.
Other reads materialize only the requested range and preserve the cursor
position. The two libraries expose different UTF-16 types, so transfer code
units losslessly when a new chunk or fallback slice crosses that boundary.

Run the same adapter cases in native OCaml and Melange under Node. Cover
forward and backwards seeks across a branched document, empty lines, EOF,
structural line breaks, UTF-16 surrogate boundaries, cached and uncached
reads, and bounds clipping.
