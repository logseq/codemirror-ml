# TiddlyWiki legacy mode parity

The canonical source is `mode/tiddlywiki.js` in CodeMirror Legacy Modes
6.5.5 at [cee55a6909d5497a48960d19ed7d53ce8e5d59a7](https://code.haverbeke.berlin/codemirror/legacy-modes/src/commit/cee55a6909d5497a48960d19ed7d53ce8e5d59a7/mode/tiddlywiki.js).
Use the byte-identical file from `@codemirror/legacy-modes@6.5.5` as the
callback oracle with `@codemirror/language@6.13.1` and Streamparser 6.0.0.
The upstream legacy package ships zero test files.

## Contract

- Export `tiddly_wiki` with abstract state and the runtime name
  `tiddlywiki`. The mode supplies no language or electric metadata,
  indentation, blank-line handling, custom token table, or merge override.
  The runtime inherits a blank-line no-op, no indentation, and merging
  enabled. Copying a state preserves its current tokenizer and allows
  independent continuation.
- At every callback, whitespace is consumed first and returns null. In base
  state, exact unindented lines `{{{`, `<<<`, `/***`, `***/`,
  `//{{{`, `//}}}`, `<!--{{{-->`, and `<!--}}}-->`, and lines made of
  four or more hyphens, have priority. Only `{{{` changes tokenizer.
  A heading beginning with `!` consumes its line. Runs of `*`, `#`,
  `;`, `:`, and `>` are separate list or quote tokens. A leading `|`
  marks one header token. These rules depend on the cursor being at column
  zero in UTF-16 offsets.
- In base state, doubles of either bracket and a single tilde are braces.
  Quotes style one unit, an at-sign consumes ASCII word characters and
  hyphens, and digits consume ASCII digit runs. URL recognition permits an
  initial ASCII H or F and any of the case-insensitive suffix prefixes
  `ttp://`, `ttps://`, `tp://`, or `ile://`. The last consumed
  character must be in the upstream terminal class, which makes punctuation
  at the right edge fall back to base tokenization. The base word fallback
  consumes one unit followed by ASCII word characters and dollar signs,
  returning null for every resulting token. No callback returns an empty
  style string.
- The delimiters `/%`, `''`, `//`, `__`, and `--` enter persistent
  comment, strong, emphasis, link, and deleted states respectively.
  Each consumes through its first matching pair (`%/` for comments) or
  through the end of the line. Partial closing pairs do not carry across
  callbacks. When the next unit after `--` is an ASCII space the opener
  is instead a brace and stays in base mode.
- An exact opening `{{{` starts block code. Apart from whitespace, block
  bodies return one comment token per UTF-16 unit. Only an exact unindented
  `}}}` closes the block in one comment token. Inline `{{{` consumes
  through the first `}}}` reachable by ECMAScript dot matching from the
  current cursor. Each unsuccessful lookahead consumes only one unit, and
  the tokenizer remains active until a close. Cache a failed probe only for
  the remainder of its current line segment so missing closers do not
  trigger quadratic scans. Copies need only capture the active tokenizer,
  as probe results are derived from the current line.
- Macro `<<` and `>>` are meta tokens. Inside a macro, each other
  callback scans one unit followed by the base ASCII word tail. Only the
  twenty exact case-sensitive built-in names are keywords. A single
  `>` is an ordinary macro unit, and a no-character macro callback
  returns null and restores base mode.

## Evidence

**Test decision — USER-REQUIRED.** The shared callback suite protects the
mode's UTF-16 token boundaries, exact styles, and independent state
continuations. The main regression risks are end-of-line delimiter changes,
losing state at a blank line, and collapsing null styles or UTF-16 units.
The existing Streamparser suite covers the cursor and has no TiddlyWiki
fixtures. Source inspection and type checking cannot establish callback
parity. Retain one callback suite with fixtures and direct state assertions.

Use the upstream `StringStream` with tab size four and indent width two.
Set `stream.start = stream.pos` before each token and record each end offset
and raw returned style before any driver merge. Reuse state across lines,
including blank lines through the normalized mode callback. Use
`StreamLanguage.define(tiddlyWiki).streamParser` for default callbacks.

The fixtures exercise exact and near-match line markers, whitespace
precedence, all delimiter and code continuations and macros, same-line and later
closers, adjacent and overlapping delimiters, malformed and mixed-case URLs,
terminal punctuation, every built-in macro name, inherited JavaScript object
names, embedded line terminators in the raw stream, and paired and unpaired
surrogates. Direct tests cover empty-stream callback results, metadata,
indentation, and divergence from independently copied states. The same test
executable source must pass in native OCaml and in Node through Melange.
