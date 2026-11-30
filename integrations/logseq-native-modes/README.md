# Native syntax modes for Logseq

This standalone Dune and opam project supplies native highlighting for Logseq
code blocks. It depends on the CodeMirror ML editor and language API. To build
this package after installing CodeMirror ML from the same revision, run
`dune build --root . @all` and `dune runtest --root .` from this directory.

`Logseq_native_modes.find` resolves the stored language and returns a
`Language.t` for the editor's language compartment. The returned language
supplies UTF-16 syntax tree positions. `Logseq_native_modes.names` lists the
supported picker choices. Unknown modes have no provider and remain plain text.

Lezer grammars cover the modern languages. Typed OCaml stream modes cover
additional languages from CodeMirror Legacy Modes 6.5.5 at
`cee55a6909d5497a48960d19ed7d53ce8e5d59a7`, as ported in CodeMirror ML at
`9d12b0626e5112d89bb922c36755d25b158a69c3`. The application uses the native
CodeMirror regexp implementation for those providers. CodeMirror ML's
modern package, built-in language catalog, and parity targets are independent
of this package.

The catalog is derived from CodeMirror 5.65.18 mode metadata and the imports
in Logseq master at `08b9489ecf78522bba51ba7050f6c3070d33b4a1`. Regenerate it
by passing that version of the npm package and Logseq's
`src/main/frontend/extensions/code.cljs` to `node catalog/generate.mjs`.
The catalog maps all 121 distinct mode modules imported at that revision.
The generator reports which imported modules lack a mapped provider.
The catalog also supplies Elixir for `.ex`, `.exs` and `mix.lock`.

Embedded-language handling, dialect features and highlight spans can differ
between CodeMirror 5 and the native parsers. See the individual Lezer provider
READMEs and the [HAML and Slim notes](lang-haml-slim/README.md) for examples.
The Smarty entry uses CodeMirror 5's default Smarty 2 mode.
Soy uses the default JavaScript and CSS tokenizers for script and style tags.
Advanced Soy type highlighting and indentation differ from CodeMirror 5.
EJS, ERB, ASP.NET and JSP use the default CodeMirror 5 scriptlet delimiters.
The Elixir tokenizer covers source highlighting, including interpolation and
sigils. It does not parse the contents of regular expressions or embedded
templates.

## Scheme and Common Lisp bracket matching

Logseq enables structural bracket highlighting for Clojure and EDN. The legacy
Scheme and Common Lisp modes provide syntax highlighting, but their token
types cannot reliably identify structural delimiters. With the generic bracket
matcher enabled and the caret just after the opening parenthesis, these inputs
produce the following matches (zero-based UTF-16 offsets).

| Mode | Input | Expected closing offset | Actual closing offset |
| --- | --- | --- | --- |
| Scheme | `'(")")` | 5 | 3 (inside the string) |
| Scheme | `(#\))` | 4 | 3 (character literal) |
| Common Lisp | `(\))` | 3 | 2 (escaped symbol) |

The [Scheme tokenizer](legacy-modes/mode/scheme.ml) uses the same `atom` style
for quoted list delimiters and their contents. It also does not consume the
delimiter glyph in a `#\)` character literal as part of the literal. The
[Common Lisp tokenizer](legacy-modes/mode/commonlisp.ml) consumes the backslash
before classifying the next character, so an escaped `)` gets the same
`bracket` style as a list closer.

The [generic matcher](../../packages/language/bracket_matching.ml) compares
syntax node types when scanning raw characters without delimiter metadata.
The native catalog and upstream CodeMirror Legacy Modes 6.5.5 with Language
6.13.1 reproduce these results. Disabling token merging in upstream
`StreamLanguage` leaves the results unchanged. Reliable matching requires
reader-aware recognition of literals and escapes, plus a way for the matcher
to use only explicitly identified structural delimiters.
