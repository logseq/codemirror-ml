# Lua syntax highlighting

`Codemirror_ml_lang_lua.lua ()` installs the Lua 5.4 highlighting provider from
the `codemirror-ml.lang-lua` Dune library. The provider uses CodeMirror ML's
portable Lezer parser and UTF-16 input stream. Its grammar handles Lua 5.4
attributes, hexadecimal floats, and leveled multiline strings and comments,
including unterminated long brackets while editing. Luau extensions, upstream
completion, and custom indentation and folding are outside this provider's
scope.

The grammar and highlight rules come from
[@bhsd/codemirror-lang-lua](https://github.com/bhsd-harry/codemirror-lang-lua/tree/ff411bbfca09a6524817677235a0dc8db6fb3ce8),
a fork of CodinCod's Lua parser. See [LICENSE](LICENSE) for attribution.

To regenerate the checked-in OCaml tables, use Git, Node.js 24, npm, and an
upstream checkout containing commit `ff411bbfca09a6524817677235a0dc8db6fb3ce8`.
The generator reads the grammar at that commit, verifies its SHA-256 digest,
and installs its locked dependencies in a temporary directory.

```sh
node packages/lang-lua/tooling/regenerate.mjs ../codemirror-lang-lua
node packages/lang-lua/tooling/regenerate.mjs ../codemirror-lang-lua --check
```

The checked-in tables and OCaml tokenizer are used directly by the native
library. Node.js is used for grammar regeneration and the Melange test.
