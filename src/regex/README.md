# ECMAScript regexp compatibility

Use `Codemirror_regexp` from `codemirror-ml.regexp` in portable libraries.
Native executables link `codemirror-ml.regexp.native`. Melange emitters link
`codemirror-ml.regexp.melange`. The shared interface uses immutable UTF-16
values, explicit `lastIndex` state and half-open capture spans.

`exec` follows JavaScript RegExp cursor semantics. `find_all` implements the
ECMAScript advancement rule after an empty match. `replace` implements
JavaScript's string replacement template syntax. CodeMirror's search cursor
and search query have additional policies, including their own replacement
grammar. Their callers can use the capture ranges and explicit cursor to
implement those policies. The UTF-16 adapters currently exchange code-unit
arrays with editor text.

The Melange engine uses the host's `RegExp`, with the `d` flag for capture
ranges. The native engine uses the standalone regexp component described in
the [native backend](../../platform/native/regexp/README.md). The native
engine has its own limits on capture count, group-name length and nesting.
For example, Node 24 accepts 255 capturing groups or a 123-character ASCII
group name, and the native engine rejects both. JavaScript object coercions
and RegExp subclass hooks are outside the OCaml interface.

The differential suite uses Node as the oracle for both implementations.
Node and web hosts can use different Unicode data or RegExp implementations.
Two observed differences against Node 24.21.0 are:

| Pattern, flags and subject | Node | Native |
| --- | --- | --- |
| `[\p{ASCII}&&\p{Letter}]`, `vi`, `K` | No match | Range `[0, 1)` |
| `\B`, `gu`, `1😀` | First match at offset 2 | First match at offset 3 |

Exhaustive language and legacy-mode corpus testing, engine-limit testing,
and latency qualification remain follow-up work.
