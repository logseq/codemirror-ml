# YAML language port

Match `@lezer/yaml` 1.0.4 at `07f32307efb7d4968b9e560d32bb110a1c7fccfd`
and `@codemirror/lang-yaml` 6.1.3 at
`1a5b4f7d1e5692181aa55c2dbad94da07b8ed944`.

- Supply the four tokenizers, strict indentation context, and highlight
  property source to the pinned Lezer LR descriptor. Keep indentation
  contexts immutable and parent-linked. Read through the UTF-16 LR input
  cursor, preserve the upstream lookahead limits, and share the parser tables
  across editor configurations.
- Expose `yaml_language` and `yaml` through the editor's LR language and
  support APIs. Match the upstream block and flow indentation, folding,
  comment, indent-on-input, and highlighting behavior.
- Expose `yaml_frontmatter` for a body language or language support. Parse
  the optional opening and closing delimiters using the local pinned grammar.
  Mount YAML inside the delimiters and mount the supplied body parser in the
  body. Forward any extensions supplied by body language support and tag the
  delimiters as metadata.
- Run every upstream Lezer YAML text fixture against the OCaml parser on
  native and Melange. Check reference tree shapes and UTF-16 spans. Verify
  fragment reuse and recovery after an edit, and exercise the editor and
  frontmatter APIs on the same targets. The CodeMirror YAML package has zero
  upstream registrations. Its tests are supplemental.
