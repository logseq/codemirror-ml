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
engine accepts up to 32,767 explicit captures, matching
[V8's constructor limit](https://github.com/nodejs/node/blob/v24.21.0/deps/v8/src/regexp/regexp-macro-assembler.h#L29-L34).
Group names and parser stacks grow with the input. JavaScript object
coercions and RegExp subclass hooks are outside the OCaml interface.

The [differential suite](../../test/regexp/README.md) uses Node as the oracle
for both implementations. The [benchmark](../../test/perf/regexp/README.md)
measures cached scans and preparation of bounded views.
Node and web hosts can use different Unicode data or RegExp implementations.
In particular, the native `vi` implementation follows Node 24.21.0's
observed behavior for ASCII properties and class strings. That V8 behavior
for ASCII properties differs from the folding in
[ECMAScript's CompileToCharSet](https://tc39.es/ecma262/#sec-compiletocharset).

Engine resource ceilings can differ on extreme inputs. On the reference
host, a pattern made from 10,000 sequential `()` groups constructs in both
engines, and Node 24.21.0 reports a stack overflow on first execution.
Native executes the pattern and exposes all its captures. A `v` pattern
consisting of 10,000 nested brackets around `x` hits V8's recursive parser
[stack check](https://github.com/nodejs/node/blob/v24.21.0/deps/v8/src/regexp/regexp-parser.cc#L724-L735).
Native compiles and matches it. Native still bounds source and bytecode
size to fit the C engine's signed offsets and requires memory for its
parser and backtracking stacks.

The native parser also inherits two known syntax differences from QuickJS.
It accepts duplicate names across some alternatives that can both match,
such as `(?:(?<x>a)|b)(?<x>c)` with `u`. It accepts some negated Unicode
sets whose string operands cancel, such as `[^\q{ab}--\q{ab}]` with `v`.
Node 24.21.0 rejects both patterns at construction.

Exhaustive language and legacy-mode corpus testing and editor-level
integration remain follow-up work.
