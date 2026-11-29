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

`Utf16.sub` shares the backing array in constant time. First execution on a
view prepares only its code-unit range. The prepared input is cached on that
immutable view so a scan or a repeated request reuses it. Keep reusing the
view for unchanged chunks and create a new view for changed input. A view
retains its backing array. Pass bounded chunks from the editor's persistent
document when the search policy can use them. Patterns that inspect context
beyond a window still require a subject with that context.

A replacement template is parsed once per call, then applied to the matches.
A successful replacement materializes a contiguous output, and prefix/suffix
substitutions can grow it beyond the input length. Match and replacement cost
also depend on the engine's backtracking for the supplied pattern.

The Melange engine uses the host's `RegExp`, with the `d` flag for capture
ranges. The native engine uses the standalone regexp component described in
the [native backend](../../platform/native/regexp/README.md). The native
engine has its own limits on capture count, group-name length and nesting.
For example, Node 24 accepts 255 capturing groups or a 123-character ASCII
group name, and the native engine rejects both. JavaScript object coercions
and RegExp subclass hooks are outside the OCaml interface.

The [differential suite](../../test/regexp/README.md) uses Node as the oracle
for both implementations. The [benchmark](../../test/perf/regexp/README.md)
measures cached scans and preparation of bounded views.
Node and web hosts can use different Unicode data or RegExp implementations.
Two observed differences against Node 24.21.0 are:

| Pattern, flags and subject | Node | Native |
| --- | --- | --- |
| `[\p{ASCII}&&\p{Letter}]`, `vi`, `K` | No match | Range `[0, 1)` |
| `\B`, `gu`, `1😀` | First match at offset 2 | First match at offset 3 |

Exhaustive language and legacy-mode corpus testing and editor-level
integration remain follow-up work.
