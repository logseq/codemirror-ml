# Native syntax modes for Logseq

This standalone Dune and opam project supplies native highlighting for Logseq
code blocks. It depends on the CodeMirror ML editor and language API. It uses
the repository's fixed Logseq OCaml toolchain: OCaml 5.5.2, opam 2.6.1,
Dune 3.24.2, and Melange 7.0.1-55 (see the root README and
`tooling/check_toolchain.sh`). Do not upgrade those tools independently; they
require explicit coordinated approval. To build this package after installing
CodeMirror ML from the same revision, run `dune build --root . @all` and
`dune runtest --root .` from this directory.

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

Scheme and Common Lisp provide structural delimiter nodes for
`Editor_highlight.bracket_matching ()`. The stream driver retains each
delimiter's syntax highlighting style and emits its one-code-unit range as a
separate node, even when adjoining styles merge. In these languages the matcher
uses the parser's delimiter nodes. Strings, escaped symbols, character
literals, and comments supply no bracket marks.

The following examples give matching ranges when the caret is just after the
opening parenthesis. Offsets are zero-based UTF-16.

| Mode | Input | Opening offset | Closing offset |
| --- | --- | --- | --- |
| Scheme | `'(")")` | 1 | 5 |
| Scheme | `(#\))` | 0 | 4 |
| Common Lisp | `(\))` | 0 | 3 |

Upstream CodeMirror Legacy Modes 6.5.5 with Language 6.13.1 treats the literal
parentheses in these examples as closes, even with `mergeTokens: false`.
The native Scheme mode recognizes parentheses and square brackets. The native
Common Lisp mode recognizes parentheses using the default reader delimiters.
Custom Common Lisp readtables, dialect-specific reader extensions and Scheme
dialect-specific delimiters outside this set would require further lexer
support. Hosts enable the matcher extension on the code editor where needed.
