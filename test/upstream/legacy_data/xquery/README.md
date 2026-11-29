# XQuery parity

The reference is `@codemirror/legacy-modes@6.5.5` at
`cee55a6909d5497a48960d19ed7d53ce8e5d59a7`, with the stream callbacks normalized
by `@codemirror/language@6.13.1`. The suite exercises raw token boundaries and
styles in UTF-16 on both OCaml runtimes. It also checks the block-comment
metadata, default indentation and token merging, and independence of copied
states when both copies resume tokenization.

The lexical rules use the pinned tokenizer's precedence. In particular, the
XQuery comment nesting counter is local to each callback, the CDATA tokenizer
ends at `]]`, XML text can emit one token per code unit, and an apostrophe EQName
looks ahead for a colon after a later apostrophe before the next double quote.
An incomplete double-quoted variable name consumes the rest of its line as a
variable so the tokenizer makes progress. The upstream callback does not
terminate for this input, so this case has a separate assertion in the suite.

To regenerate the fixtures, run `generate_fixtures.cjs` using a Node project
with both exact package versions installed. Set `NODE_PATH` to that project's
`node_modules` directory, redirect standard output to `xquery_fixtures.ml`, and
format the fixture with `ocamlformat`.
