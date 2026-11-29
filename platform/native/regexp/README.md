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
