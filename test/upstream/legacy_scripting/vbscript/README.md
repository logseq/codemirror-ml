# VBScript legacy modes

The reference is `mode/vbscript.js` from `@codemirror/legacy-modes` 6.5.5
at commit `cee55a6909d5497a48960d19ed7d53ce8e5d59a7`.
`vb_script` and `vb_script_asp` both report the mode name `vbscript`.
Neither mode supplies language data, electric input, or a blank-line hook.
Both use the default stream token merging behavior.

- Use the upstream rule order for comments, numbers, strings, operators,
  controls, atoms, properties, builtins, and identifiers. The word rules
  are ASCII case-insensitive and require an ECMAScript word boundary.
  The ASP mode recognizes the extra ASP objects, methods, and properties.
- Preserve UTF-16 token boundaries. A dot can consume the following token.
  Upstream promotes a known member to `keyword` only when its spelling
  exactly matches the member table. A dot followed by an opening quote
  enters the upstream persistent string state. An ordinary unterminated
  string resets at the end of its line.
- Indentation accumulates across lines. A leading closing or middle keyword
  subtracts one unit from the reported level, even when the result is negative.
  Ordinary indentation clamps negative levels to zero. Tokenizing `End`
  subtracts two levels and the following opening keyword usually adds one
  back. A line-local flag set by `Do`, `Exit`, or `On Error Resume Next`
  suppresses the next opening or closing adjustment on that line.
- Copying a state preserves its indentation and tokenizer position within the
  lexical state machine. Advancing one copy leaves the other state independent.

The same callback cases run as native OCaml and as Melange-generated
JavaScript under Node. Expected tokens and indentation are taken from the
pinned JavaScript mode and Streamparser.
