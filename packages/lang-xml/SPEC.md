# XML port specification

The behavior baseline is CodeMirror XML 6.1.0
(`6fb53b56f59167def8d13f6838113c7f09c70984`) and Lezer XML 1.0.6
(`99f043a01c6a034573cafd47f9cf3338744fea5e`).

- Load the frozen v14 grammar once. Bind its contextual opening and closing
  tokens, content terminator scanners, immutable element stack, and standard
  highlight selectors. Preserve mismatched and missing close tags, including
  zero-width recovery tokens. Rebuild context on reused opening nodes.
- Define the production XML LR language with element and tag indentation,
  element folding, tag-name bracket handles, block comments, and the closing
  tag indentation trigger. All offsets count UTF-16 code units.
- Compile the XML schema when creating language support. Preserve global
  attributes, local overrides, top-level and per-element child lists, text
  options, custom completion fields, and the upstream valid-for predicates.
  Use typed variants for attribute references and attribute values. Publish
  the configured completion source as language data.
- Apply auto-close after the default input transaction, using its parsed State
  and each selection range. Preserve the dispatch order and input annotation,
  and honor composition, read-only State, XML regions, and the opt-out setting.
  Accept the canonical normalized View input facet from the host, so the
  package also builds on the language foundation before View input lands.
- Verify the 17 CodeMirror and 15 Lezer registrations on native and Melange.
  For Lezer, compare upstream trees and every visible node span. Add separate
  edited recovery and editor integration checks for the contracts outside
  those registrations.
