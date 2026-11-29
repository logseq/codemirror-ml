# Lezer Highlight runtime contract

This port targets [`@lezer/highlight` 1.2.5 at revision `411321ba47cf`][source].
The source consists of one public module. The OCaml `codemirror-ml.lezer_highlight`
library exposes the runtime through `Codemirror_ml_lezer_highlight.Highlight`, with tag
identity and selector compilation in separate modules inside the library.

- A tag is an identity with an optional unmodified parent. A modifier is a
  fresh identity. Applying modifiers interns the result, is idempotent, and
  commutes. Specificity visits each base and its ancestors in order. Within a
  base, it visits modifier subsets by decreasing size, preserving upstream
  power-set order for ties. A modified parent yields a typed error.
- A style selector binds tags to the innermost node name or group. Context
  matches immediate ancestry, including single-level wildcards. Quoted
  components use JavaScript JSON string syntax and selector lists split on
  literal spaces. Context depth determines priority. Within one source the
  first equal-depth rule wins, and between sources the later equal-depth rule
  wins. `/...` inherits into descendants and `!` styles a whole subtree.
  Malformed selectors yield a typed error. Style sources use Lezer Common's
  typed property combiner.
- A highlighter callback receives the tags of one matching rule or an empty
  list. Tag bindings use last-write-wins and the first nonempty class in
  specificity order for each input tag. Preserve tag and highlighter order,
  duplicate classes, and the complete 1.2.5 standard vocabulary and class
  mappings. A scope predicate selects highlighters at top nodes.
- Tree highlighting emits ordered coalesced half-open ranges in UTF-16 code
  units. It clips to the requested interval, handles packed and anonymous
  nodes through the ordinary Lezer cursor, preserves inherited classes in
  host gaps, and applies scoped highlighters to mounted overlays and
  replacements according to the original traversal. An opaque match skips
  descent. Preserve scope callback order, including rescopes at mounted tops.
- Code highlighting accepts a lossless UTF-16 sequence, with unstyled text
  reported using the empty class. It emits line break callbacks for LF and
  preserves CR and lone surrogate code units. Text callbacks use shared
  slices of the input. JavaScript slice bounds are reproduced for caller
  supplied integer offsets.

The shared implementation uses compiled tag and selector lookup structures,
streams output without retaining spans or expanding packed node storage, and
shares the same code between native and Melange. Verify against the pinned
JavaScript release with constructed trees, including packed nodes and
cross-language mounts. The pinned Highlight source has no standalone test
suite. Parser-produced trees in downstream language packages require the
corresponding LR parser or alternate grammar runtime and generated tables.

[source]: https://code.haverbeke.berlin/lezer/highlight/src/commit/411321ba47cffc8845e79e1a3c773e0bcaf8b5b5/src/highlight.ts
