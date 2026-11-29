# Lezer LR runtime specification

The runtime consumes v14 grammars from `@lezer/lr` 1.4.13 at
`df257eb65972a2eefef4c938108c6a0a5363eef5`. Grammar generation in tests
uses `@lezer/generator` 1.8.1 at
`fb36fac862d045f012c45b0162c8cd826e5529c0`. The format is the one
recorded in the language package inventory. Runtime code is shared OCaml for
native and Melange. Generator and language package implementations are outside
this slice.

## Modules and contracts

- `Constants` and `Decode` correspond to `constants.ts` and `decode.ts`.
  The decoder writes directly into packed bytes. State words preserve all
  32 bits on both targets.
- `Tables` holds immutable parse-state, goto, and action sequences, and
  implements the searches in `parse.ts`. It preserves v14 sentinel,
  continuation, wildcard, and default-action semantics and their order.
  State words occupy four bytes. Goto, action and tokenizer words occupy
  two bytes and share their backing stores across parser configurations.
- `Token` corresponds to `token.ts`. `Token.Input_stream` uses UTF-16
  offsets, transparently traverses noncontiguous parser ranges, and retains
  two bounded-by-input chunks for sequential reads and peeks. It supports
  `next`, `pos`, `peek`, `advance ?count`, `accept_token ?end_offset`, and
  `accept_token_to`. The tokenizers are parameterized over the stack type:
  `Token.external_ ?contextual ?fallback ?extend` accepts a typed callback,
  and `Token.local_group ?else_token ~precedence data` accepts encoded data.
  State-mask filtering, dialect checks, DFA precedence, and explicit EOF
  transitions follow upstream.
- `Stack` corresponds to `stack.ts`. An `'context Stack.t` has typed
  immutable context values; its public view provides `pos`, `context`,
  `can_shift`, `dialect_enabled`, and grammar metadata. Splits copy stack
  frames and the mutable suffix of the output buffer. They share older
  postfix records with an upstream-compatible backwards tree-builder cursor.
  Shifts, reductions, recovery insertion/deletion, and forced reductions
  preserve scoring, skipped-node placement, repeat nodes, context markers,
  and lookahead markers.
- `Parse` corresponds to `parse.ts`. A typed parser wraps its LR tables
  and becomes a `Lezer_common.Parser.t` via `as_parser`. The partial parser
  preserves stack scheduling, branch priority, recovery and pruning,
  range-relative trees, stop positions, and wrapper order. A fragment
  cursor scans monotonically and reuses trees by node-type identity, goto
  eligibility, context hash, lookahead, and open-fragment safety. Strict
  parsing reports the UTF-16 offset with `Parse.Syntax_error`.

## Generated parser interface

`Parse.deserialize` takes an `'context Parse.spec`, with required fields
`version`, `states`, `state_data`, `goto`, `node_names`, `max_term`,
`repeat_node_count`, `token_data`, `tokenizers`, `top_rules`, and
`token_prec`. Numeric table values use `Parse.Encoded of string` or
`Parse.Values of int array`. Tokenizers use `Parse.Group of int` or
`Parse.Tokenizer of 'context Stack.t Token.t`. Top rules use an ordered
`(string * (int * int)) list` of names and (state, term) pairs.

Generated grammar assets use `Parse.spec` to construct the spec from
required labels. Optional labels cover `context`, `node_props`,
`prop_sources`, `skipped_nodes`, `dialects`, `dynamic_precedences`,
`specialized`, and `term_names`. Dialects, precedences, and names use
association lists. Property declarations use `Parse.Prop (key, assignments)`
where assignments are `(int * string) list`. The caller expands grouped
assignments and resolves built-in and external property keys. Specializers
use `Parse.Specializer (base_term, get)` for pre-encoded return values or
`Parse.External_specializer (base_term, extend, callback)` for external
term-returning callbacks. Callbacks receive
`Lezer_common.Input.Text.t` and the current typed stack.

`Parse.configure` returns a fresh parser and preserves all settings omitted
by the caller. Grammar callbacks are statically restricted to one context
type per parser. Separate parsers may use different context types and
still share the same Lezer Common parser interface.

## Verification

Run the same expected parse results against native and Melange. Port the
runnable generator fixtures that exercise LR runtime behavior, retain the
pinned source attribution, and use the pinned JavaScript parser to derive
static v14 reference results where the grammar and its callbacks are
available. Record exact fixture provenance and every blocked test in the
parity matrix. Verify incremental identity reuse and token work after local
edits, including context and lookahead boundaries, and measure throughput and
allocation on a representative large input.
