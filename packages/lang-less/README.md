# Less port specification

The grammar and editor configuration follow `@codemirror/lang-less` 6.0.2
at `a07c8335e6094ec8ebf297c37d27f1fdbfacfc9c`. The package owns its Less
grammar and supplies the three external tokenizers and the highlight property
source to the typed v14 parser asset. The tokenizers operate on UTF-16 code
units and preserve the upstream whitespace allowlist, lookbehind, and token
endpoints. Parser configuration shares the decoded LR tables and preserves
the common runtime's fragment reuse and recovery.

`less_language` configures continued indentation for declarations and folding
inside blocks. Its language data supplies line and block comments, the closing
brace indentation trigger, and `@-` as additional word characters. The Less
completion source uses the shared CSS helper, with `VariableName` and
`AtKeyword` as the variable node predicate. Language support installs the
source through the shared editor autocomplete key. Browser hosts can install
`Codemirror_ml_lang_css_melange.cssom` to supply the browser's CSS property
names.

The pinned upstream suite strictly parses 21 fixtures. The shared OCaml
tests run those registrations on native and Melange. Supplemental tests
separately check pinned reference trees and UTF-16 spans, recovery after an
edit, editor metadata and highlighting, and completion through State.
