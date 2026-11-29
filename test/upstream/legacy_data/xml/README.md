# Legacy XML mode parity

Reference: `@codemirror/legacy-modes` 6.5.5, `mode/xml.js` at
`cee55a6909d5497a48960d19ed7d53ce8e5d59a7`, with `@codemirror/streamparser`
6.0.0. The canonical tag and npm release contain identical XML source.

- Preserve the XML and HTML presets and the named configuration overrides in
  `mkXML`. Return the shared typed parser and expose the upstream
  configuration name and state queries. The upstream `caseFold` setting is
  unused. Tag matching is case-sensitive, implicit closing and context
  grabbing use lowercase keys, and indentation suppression uses the original
  spelling.
- Keep the tokenizer and tag grammar independent. Compare exact token styles
  and UTF-16 offsets for valid and malformed markup, entities, comments,
  multiline CDATA and DOCTYPE, processing instructions, and attribute
  continuations. Preserve recovery on unexpected opening brackets and the
  word matcher’s handling of trailing slashes.
- Compare indentation and context before and after tags and continuation
  lines. Exercise tabs, input-dependent dedentation, configured attribute
  indentation, CDATA alignment, and the HTML `pre` rule. Verify the block
  comment delimiters and the closing-tag indentation trigger.
- Compare state queries and forks from a shallow upstream snapshot. XML
  contexts and names can be shared between OCaml snapshots. Retain only
  tag-sized UTF-16 text in durable state and keep trailing-slash lookahead
  linear even for malformed input.

The same OCaml assertions run in native builds and in Node through Melange.
The upstream packages have no XML test files. To regenerate the pinned
fixtures, install both exact npm versions in an external directory and run
`NODE_PATH=/path/to/node_modules node generate_fixtures.cjs > xml_fixtures.ml`
from this directory. Format the generated file with OCamlFormat 0.29.0.
