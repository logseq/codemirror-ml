# HTML language port

The source of truth is `@codemirror/lang-html` 6.4.12 at
`de1fbd825c6f5b2a3d4c7a6bceba328b8e4ad036`. The parser tree contract is
`@lezer/html` 1.3.13 at `36d7e20ef97982ed97e27ab63151326b8ed2ba53`.

## Completion

The completion schema keeps the pinned tag, attribute and value order,
including duplicate values. Custom tag and global attribute definitions
replace defaults by key. A tag can restrict its children and disable global
attribute name suggestions. Names and values are lossless UTF-16.

Resolve the production syntax tree to the left of the cursor and use the
neutral resolution to distinguish explicit completion inside content.
Recover unfinished tags from zero-width error nodes. Return the upstream
replacement range, label, kind, insertion and reuse predicate. Derive
closing candidates from the current element ancestors, preserving depth
order and stopping at the first element that has a close tag. The source
uses the shared `Codemirror_ml_autocomplete.Editor` language-data key.

The 17 pinned `HTML completion` registrations exercise this through
`html ()` and the production parser. Additional tests compare node types
and UTF-16 spans against the pinned parser and run edited input through the
editor state and view model.

## Parser and editor integration

The `codemirror-ml.lang-html` library exposes `html_language` for the
default LR language and `html_lr_language` for parser-only configuration.
`configure_html` bundles the configured LR language and editor support
for consumers that need both, such as Angular and Vue. The dialect and
nesting configurations reuse the underlying parser tables.
`match_closing_tags` defaults to true and selects `noMatch` when false.
`self_closing_tags` defaults to false and selects `selfClosing` when true.
Both flags can apply at once.

Lezer HTML's nesting configuration covers tag content and attribute values.
Caller-supplied rules come first and the first matching rule wins. A tag
rule takes a tag name, an optional attribute predicate, and a Common parser.
An attribute rule takes an attribute name, an optional tag name, and a
Common parser. Preserve overlay offsets and fragment reuse. By default,
script rules select TypeScript, JSX, TSX, JSON as a JavaScript single
expression, or JavaScript in the pinned predicate order. Style tags use CSS
when their `lang` and `type` match. Style attributes use CSS's `Styles` top
rule and the pinned event attributes use JavaScript.

The plain language carries element, tag and document indentation, element
folding, tag-name bracket handles, HTML comment tokens, the close-tag
indentation trigger and `-_` word characters. The support constructor
contributes the configured HTML completion source followed by default
automatic closing, JavaScript support and CSS support in upstream order.
Default automatic closing handles `>` and `/` input in active HTML through
the editor input handler and respects composition, read-only state,
selections, void tags, and an already present `>`. The handler contributes
the typed insertion transaction followed by the completion transaction
with the upstream selection and user event.

The handler is available as `auto_close_tags_handler`. The support bundle
registers it with the canonical `Editor_view.input_handler` facet.
Set `auto_close_tags` to false to omit the registration.
