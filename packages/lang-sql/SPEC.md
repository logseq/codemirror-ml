# SQL language package

The behavioral reference is `@codemirror/lang-sql` 6.10.0 at
`62abf00f18da6146b8de63f654a48b0faabd9f7a`. The v14 `sql.grammar` descriptor
is already checked in. Its only external binding is the SQL tokenizer. SQL
has no separate Lezer dependency suite.

- Deserialize one base parser and configure each dialect by replacing its
  tokenizer. Share the resulting LR tables across dialect definitions and
  parser reconfiguration. Scan code units through Lezer's input stream so
  edits and disjoint parser ranges work through the standard LR runtime.
- Expose the eight built-in dialects, custom dialect specs and
  reconfiguration, and language support through the production State and
  Language libraries. Preserve the statement indentation, statement and block
  comment folding, highlight tags, comment delimiters and bracket options.
- Register keyword and optional schema completions on the selected dialect's
  language facet, with schema completion first. Derive context and aliases from
  the production syntax tree. Preserve ordered options, dotted and escaped
  namespace names, custom and deprecated metadata, default namespace
  fallbacks, identifier quoting, applicable UTF-16 ranges, and completion
  validity rules. Use sum types for namespace forms and portable typed
  completion builders that can bind to the requesting editor host.
- Execute the pinned 18 tokenizer and 38 completion registrations on the same
  test sources for native and Melange. Retain complete Mocha titles, including
  the upstream duplicate title in source order. Check exact tree shapes and
  UTF-16 spans, plus edited recovery and representative language data.
