# CoffeeScript legacy mode

The reference is `@codemirror/legacy-modes` 6.5.5,
`mode/coffeescript.js` at `cee55a6909d5497a48960d19ed7d53ce8e5d59a7`.
The mode exports `Coffeescript.coffee_script` with private state and the
parser name `coffeescript`. Its sole language data entry is the line
comment marker `#`. Blank lines leave state alone, adjacent equal token
styles can merge, and there is no electric or indent-on-input metadata.

Token boundaries and styles follow the pinned lexer, including the separate
numeric rules applied successively to the same token, the precedence of
word operators and constants over property context, and the slash lookahead
that distinguishes division from a same-line regexp. Comments, quoted strings,
and regexp escape continuations preserve their upstream line-to-line state.
Highlight spans use UTF-16 code units.

Coffee blocks and bracket scopes form a stack. Tokenization evolves the stack
on indentation changes, delimiters, the indent keywords, a final arrow,
`then`, and `return`. The indentation callback follows pending or resolved
bracket alignment and returns zero during multiline tokenization. Copies
preserve the upstream shallow-copy behavior. The tokenizer, property flag,
scope pointer, and return flag can change independently in each copy. The
bracket alignment on a scope shared by a copy can change in both states.

The release has no CoffeeScript test files. Native and Melange run the
same cases derived from the pinned tokenizer and the StreamLanguage 6.13.1
copy-state fallback. The cases assert raw token lengths and styles, indentation,
tab handling, metadata, and continuation after copying state.
