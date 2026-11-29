# Ruby legacy mode

The contract is the `ruby` export from `mode/ruby.js` at revision
`cee55a6909d5497a48960d19ed7d53ce8e5d59a7` (`@codemirror/legacy-modes` 6.5.5).
Test raw stream token boundaries in UTF-16 units and styles, including unstyled
spans. The tokenizer distinguishes keywords, definitions, constants, methods,
variables and symbols after lexing. Test operators, regex lookahead, numerics,
character literals, line and block comments, ordinary and percent quotes,
interpolation, and both indented heredoc openers. Preserve the upstream
consumption rules for failed block markers, heredoc terminator prefixes, and
the decimal branch after `0.`.

Bracket and keyword contexts, indentation-sensitive keywords, and line-end
operators drive indentation. Quoted strings, heredocs, and block comments
return no indentation while active. Check that copies have independent stacks
and context pointers. Ruby uses the upstream default shallow state copy, which
shares the called flag of a pending one-token interpolation callback when a
copy is taken mid-tokenization.

The sequence `%{#{(})` leaves a context with an undefined indent in the
upstream mode, whose indent callback returns `NaN`. The shared OCaml callback
uses `int option` and maps that outcome to `None`.

The mode uses the input-indent trigger, the `#` comment marker, and the
upstream keyword completion list in source order. Blank lines leave the mode
state as-is, and the default adjacent-style merge setting is enabled.
