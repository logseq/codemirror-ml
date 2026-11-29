# Sass parser and language support

The raw parser follows `@lezer/sass` 1.1.0 at
`40ea285acf39d2db4b29c0ddff9f0e7bdeceb471`. It supplies the eight upstream
external tokenizers, strict indentation context tracker, and highlight
property source to the generated v14 descriptor. The default top rule is
`StyleSheet`; `Styles` and the `indented` dialect are configurable on the
same LR tables. Tokens, trees, and fragments use UTF-16 offsets. Indent
levels are immutable and shared by parser branches.

The editor wrapper follows `@codemirror/lang-sass` 6.0.2 at
`ecf8367100b898a2ee8b0ba9fdeda787d0acced6`. SCSS is the default language.
The indented option changes the dialect, the `Block` fold range, and
`Block`/`RuleSet` indentation while preserving shared language data.
Both languages expose the upstream comments, word characters, closing-brace
indent trigger, and continuation and comment fold rules. Completion reuses
the CSS source factory with both Sass variable node types enabled. The
support extension registers completion on the Sass facet so it works when
the parser is embedded. Browser property-name completion uses the shared
`Codemirror_ml_lang_css_melange.cssom` editor extension.

The Lezer registrations are verified per upstream suite with exact reference
trees and preorder UTF-16 spans. Supplemental checks cover Unicode,
fragment reuse after indentation edits, highlight classes, and State
language APIs. The CodeMirror package has zero upstream registrations.
Both test drivers run on native and under Melange with Node.js.
