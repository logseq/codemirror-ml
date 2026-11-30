# Bash language support

`Codemirror_ml_lang_bash.bash ()` returns a CodeMirror ML language support
extension. `Codemirror_ml_lang_bash.bash_language` exposes the underlying
LR language. CodeMirror ML owns the editor state and all parser and highlight
positions count UTF-16 code units. The provider runs with the OCaml Lezer
runtime on native targets and also builds with Melange.

The grammar targets Bash and common POSIX shell syntax. Its coverage includes
control keywords, command names, comments, strings, simple variable expansions,
parameter and command substitutions, pipelines and common redirections.
Compatibility with `sh`, `ksh`, and `zsh` is limited to common syntax.
Here-document bodies, arithmetic expansion, backtick substitution,
unquoted word concatenation, and some forms of `case` are incomplete.

## Parser regeneration

The tables come from the MIT-licensed [Fig Bash grammar] at commit
`e975830d34e523c709801ea11c0c00dcfbe66616`. The generator checks the
upstream grammar's SHA-256 before adding lexical precedence for simple
variable expansions and escapes in double-quoted strings. The OCaml style
rules target the command literal and use the grammar's spelling of the function
name node.

Run these commands from the CodeMirror ML repository root.

```sh
git clone https://github.com/withfig/lezer-bash.git ../upstream-lezer-bash
git -C ../upstream-lezer-bash checkout --detach e975830d34e523c709801ea11c0c00dcfbe66616
npm ci --ignore-scripts --prefix tooling/lezer_lr/generator
node packages/lang-bash/generate.mjs ../upstream-lezer-bash/src/bash.grammar
node packages/lang-bash/generate.mjs ../upstream-lezer-bash/src/bash.grammar --check
dune runtest packages/lang-bash/test
```

The existing generator lock pins `@lezer/generator` 1.8.1. It reports the
upstream unused rule `case_item_ns`. Dune consumes the checked-in tables
directly.

[Fig Bash grammar]: https://github.com/withfig/lezer-bash/blob/e975830d34e523c709801ea11c0c00dcfbe66616/src/bash.grammar
