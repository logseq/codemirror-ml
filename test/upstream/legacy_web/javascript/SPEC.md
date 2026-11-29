# JavaScript family legacy modes

Use the four public parsers in Legacy Modes 6.5.5 at
`cee55a6909d5497a48960d19ed7d53ce8e5d59a7` as the behavioral oracle.
JavaScript and TypeScript start in statement context. JSON and JSON-LD
start in expression context and both publish the name `json`. JSON-LD
recognizes the upstream JSON-LD keywords inside quoted property tokens.

Drive the modes with UTF-16 streams and compare the start, end, and exact
style of each token. Exercise number forms, escapes and multiline lexical
state, division and regular expressions, comments, templates, declarations,
destructuring, scope, arrow functions, classes, imports and exports,
TypeScript declaration and type syntax, and malformed or incomplete input.
Compare indentation at line starts and test comment, bracket, word-character,
and indentation-trigger metadata for all four modes.

Use typed continuations for the parser and typed tokenizer states for comments,
strings, and templates. Keep saved scope and continuation stacks persistent.
Preserve the default shallow copy's shared lexical alignment.
Retain only the UTF-16 data needed across lines. Run the same fixture suite
against the native and Melange implementations.
