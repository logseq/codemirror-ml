# Native regexp engine

The native implementation uses the standalone regular-expression engine and
Unicode tables from [QuickJS 2026-06-04](https://bellard.org/quickjs/).
The [source archive](https://bellard.org/quickjs/quickjs-2026-06-04.tar.xz) has
SHA-256 `b376e839b322978313d929fd20663b11ba58b75df5a46c126dd19ea2fa70ad2a`.
The vendored `libregexp*`, `libunicode*` and `cutils*` files come from
that release. The adapter adjusts Unicode set parsing in `libregexp.c` to
apply punctuation restrictions inside character classes and class strings,
including the escapes for reserved punctuators. A `RegExp` constructor
pattern can contain an unescaped slash outside a class.
The bundled data uses Unicode 17.0.0. The distribution license is in
`LICENSE.quickjs`.

Only the regexp, Unicode and C utility translation units are linked. The
namespace header prefixes the vendored external symbols so an application can
link both this engine and its own QuickJS distribution. The native runtime
has no JavaScript engine dependency.

The C boundary encodes patterns as WTF-8 in full Unicode mode and CESU-8 in
legacy mode, as QuickJS does. Subjects use a native UTF-16 buffer. Match ranges
remain UTF-16 offsets. The OCaml adapter converts the engine's C errors,
capture positions and named groups to the common engine contract.

QuickJS 2026-06-04 stores the capture and quantifier register counts in
single-byte header fields, parses group names into a fixed 128-byte buffer,
and recursively parses groups and Unicode sets. This port widens capture
indices to 16 bits and register operands to 32 bits, grows group-name storage
with the pattern, and uses explicit stacks for groups and sets. Small parser
frames and capture buffers use local storage. A pattern that needs more
capture or register slots gets a buffer sized to that pattern.

In Unicode mode, native unanchored search can attempt a zero-width match
between the code units of a surrogate pair. A sticky search started at a
trail surrogate attempts the lead position first and can then retry at the
original offset. Character-consuming atoms still match complete code points.
This follows V8's
[unanchored advance and lead-surrogate retry](https://github.com/nodejs/node/blob/v24.21.0/deps/v8/src/regexp/regexp-compiler.cc#L4020-L4083).

For Node 24's `vi` behavior, ASCII property escapes preserve exact ranges.
Single-code-point class strings preserve their canonicalized code point.
When a set operation mixes exact and folded ranges, the compiler expands
the folded ranges to their matching input code points before combining them.
[V8 ASCII property handling](https://github.com/nodejs/node/blob/v24.21.0/deps/v8/src/regexp/regexp-parser.cc#L2045-L2065)
and [V8 class strings](https://github.com/nodejs/node/blob/v24.21.0/deps/v8/src/regexp/regexp-parser.cc#L2605-L2662)
show both behaviors.
