# CodeMirror autocomplete and lint parity specification

## Scope and upstream revisions

Research inventory for the proposed OCaml port in logseq/codemirror-ml. The reference includes the entry-point API, behavior observed in the checked-in implementation, and every case in the two checked-in package suites. “Native” means an OCaml-compatible host with equivalent editor transactions and semantic UI, while Melange additionally needs the web-facing DOM, accessibility and event contracts.

| Reference | Version or role | Commit |
| --- | --- | --- |
| [Canonical autocomplete](https://code.haverbeke.berlin/codemirror/autocomplete) | `@codemirror/autocomplete` 6.20.4 | [`5e4c57ab8d0bfd0a8428c6c129741f4a47faa8fc`](https://code.haverbeke.berlin/codemirror/autocomplete/commit/5e4c57ab8d0bfd0a8428c6c129741f4a47faa8fc) |
| [Canonical lint](https://code.haverbeke.berlin/codemirror/lint) | `@codemirror/lint` 6.9.8 | [`f71583124fa13052d0ac1c5ead5813448a429353`](https://code.haverbeke.berlin/codemirror/lint/commit/f71583124fa13052d0ac1c5ead5813448a429353) |
| [Canonical dev](https://code.haverbeke.berlin/codemirror/dev) | Upstream harness reference | [`fcab058c5b4713a6d3965278589d8ec9960bca70`](https://code.haverbeke.berlin/codemirror/dev/commit/fcab058c5b4713a6d3965278589d8ec9960bca70) |
| [GitHub autocomplete](https://github.com/codemirror/autocomplete) | Forwarding snapshot | [`9a01794def6f9f12468805dce2d687b7548ff469`](https://github.com/codemirror/autocomplete/commit/9a01794def6f9f12468805dce2d687b7548ff469) |
| [GitHub lint](https://github.com/codemirror/lint) | Forwarding snapshot | [`a73629893c436da6e39fe9813ad2e2a5f7c98601`](https://github.com/codemirror/lint/commit/a73629893c436da6e39fe9813ad2e2a5f7c98601) |

Both GitHub READMEs point to the canonical site. Use the canonical commits for parity. The package test runners distinguish browser files named `webtest-*` from Node files named `test-*`. [Dev runner](https://code.haverbeke.berlin/codemirror/dev/src/commit/fcab058c5b4713a6d3965278589d8ec9960bca70/bin/cm.js)

## Autocomplete surface

| Public name | Contract |
| --- | --- |
| `Completion` | Required `label` supplies matching and default apply/display. Optional `displayLabel`, `sortText`, `detail`, `info`, `apply`, `type`, `commitCharacters`, `boost`, `section`. `info` is text or a sync/async function of the completion. `apply` is replacement text or `(view, completion, from, to) -> unit`. `type` is a whitespace-separated list of icon class suffixes. `boost` is documented in the range −99 to 99 and applied arithmetically. `section` accepts a name or record. |
| `CompletionInfo` | Node, null, or a node paired with optional destruction callback. |
| `CompletionSection` | `name`, optional `header(section)` renderer, optional numeric or `"dynamic"` `rank`. Same name means one logical section. |
| `CompletionContext` | Constructible with `state, pos, explicit, view?`. Supplies `tokenBefore(types)`, `matchBefore(regex)`, `aborted`, and `addEventListener("abort", handler, {onDocChange}?)`. |
| `CompletionSource` | `context -> CompletionResult option`, either immediately or asynchronously. |
| `CompletionResult` | `from`, optional `to`, `options`, optional `validFor`, `filter`, `getMatch`, `update`, `map`, `commitCharacters`. Details below. |
| `autocompletion(config?)` | Extension installing the commit key handler, state, configuration facet, query plugin, optional highest-precedence completion keymap, and base theme. `CompletionConfig` is the extension's structurally public config type and is declared in `config.ts`, with no named re-export at the package entry point. |
| `completionStatus(state)` | `"pending"` wins if any source is pending, otherwise `"active"` for any non-inactive source, otherwise null. This can report pending with usable partial results. |
| `currentCompletions(state)` | All options in current sorted order, across all render windows. Returns the empty list for missing/disabled dialog and caches the projected list by option-array identity. |
| `selectedCompletion(state)`, `selectedCompletionIndex(state)` | Option or zero-based index only for an enabled dialog with a selection, otherwise null. |
| `setSelectedCompletion(index)` | Transaction effect. No dialog is a no-op. Equal index and indices at or beyond list length are ignored. Negative indices are treated as no selection by readers/renderers. |
| `startCompletion`, `closeCompletion`, `acceptCompletion`, `moveCompletionSelection(forward, by?)` | View commands with boolean handled results, detailed below. |
| `completionKeymap` | Ctrl-Space, macOS Alt-backtick and Alt-i start. Escape closes. ArrowDown/Up move by option. PageDown/Up move by page. Enter accepts. |
| `pickedCompletion` | Typed transaction annotation carrying the completion, attached by normal string apply and completion-backed snippets. |
| `insertCompletionText(state, text, from, to)` | Transaction spec for multi-range replacement, scrolling and `input.complete`. Callers can attach the annotation. |
| `completeFromList(list)`, `ifIn(nodes, source)`, `ifNotIn(nodes, source)`, `completeAnyWord` | Static list, syntax predicates, and document-word source. |
| `snippet(template)`, `snippetCompletion(template, completion)` | Compiled apply function and convenience wrapper that replaces the completion's `apply`. |
| `nextSnippetField`, `prevSnippetField`, `hasNextSnippetField`, `hasPrevSnippetField`, `clearSnippet`, `snippetKeymap` | Snippet commands, availability queries, and configurable keymap facet. |
| `CloseBracketConfig`, `closeBrackets`, `closeBracketsKeymap`, `deleteBracketPair`, `insertBracket` | Language config, extension, Backspace keymap, state command, and programmatic transaction constructor. |

[Entry point](https://code.haverbeke.berlin/codemirror/autocomplete/src/commit/5e4c57ab8d0bfd0a8428c6c129741f4a47faa8fc/src/index.ts) · [Completion types and helpers](https://code.haverbeke.berlin/codemirror/autocomplete/src/commit/5e4c57ab8d0bfd0a8428c6c129741f4a47faa8fc/src/completion.ts) · [API documentation manifest](https://code.haverbeke.berlin/codemirror/autocomplete/src/commit/5e4c57ab8d0bfd0a8428c6c129741f4a47faa8fc/src/README.md)

### Completion configuration

| Configuration field | Default and combination |
| --- | --- |
| `activateOnTyping`, `activateOnTypingDelay` | true, 100 ms. |
| `activateOnCompletion` | Predicate always returning false. |
| `selectOnOpen`, `override` | true, null. An explicitly empty override suppresses language sources. |
| `closeOnBlur`, `defaultKeymap`, `icons` | true. Each combines with logical AND. |
| `aboveCursor`, `maxRenderedOptions` | false, 100. Applies to rendering only. |
| `tooltipClass`, `optionClass` | Empty strings. Join configured class callback results with a space when both are nonempty. |
| `addToOptions` | Empty. Concatenate contributions. Each contains a `render(completion,state,view)` node-or-null callback and numeric `position`. |
| `positionInfo` | Default geometry calculation below. Callback receives view, list/option/info/available-space rects and returns optional style/class strings. |
| `compareCompletions` | Compare via `localeCompare`, with each argument taken from its nonempty `sortText` or its `label`. |
| `filterStrict` | false. Combines with logical OR. |
| `interactionDelay`, `updateSyncTime` | 75 ms before keyboard interaction, 100 ms of cross-source waiting. |

Other fields follow upstream `combineConfig` precedence/conflict rules. Source resolution and completion positions use the main selection's ordered `from`, not its head. Sources come from the override or `languageDataAt("autocomplete", pos)`, which accepts functions or arrays of strings/completions. Conversion of arrays is memoized by array identity. Changes reuse existing source state by function identity. A newly introduced source is pending if any previous source was active or pending. [Configuration](https://code.haverbeke.berlin/codemirror/autocomplete/src/commit/5e4c57ab8d0bfd0a8428c6c129741f4a47faa8fc/src/config.ts) · [Source resolution](https://code.haverbeke.berlin/codemirror/autocomplete/src/commit/5e4c57ab8d0bfd0a8428c6c129741f4a47faa8fc/src/state.ts#L119)

### Source protocol and state transitions

- `tokenBefore` resolves the inner syntax tree with bias −1 and climbs until a requested node name matches, returning the node start, cursor end, document text and node type. `ifIn` and `ifNotIn` check the same ancestor path through the first top node, stopping there for mixed languages. `matchBefore` limits the search to the current line and last 250 UTF-16 code units, ensures end anchoring, and returns the start of the first eligible search match through the cursor. The utility adds the necessary anchors around a noncapturing group based on the literal first/last regex-source characters and preserves flags. JS flags, including stateful `lastIndex` when the original regex is returned, matter for exact compatibility.
- `completeFromList` converts strings to label-only objects. All ASCII `\w+` labels use terminal word matching and a reusable `\w*` validity pattern. Other lists derive character classes from all label first code units and all subsequent code units. A class with any word character uses all of `\w`. This is an approximation of possible prefixes, with final ranking delegated to the matcher. Implicit invocation requires a matched nonempty token, explicit invocation may use the cursor with an empty pattern.
- `completeAnyWord` uses the first language `wordChars` value and Unicode Alphabetic/Number plus underscore and configurable characters. It proposes unique `type="text"` words in encounter order, excludes a scanned occurrence at the current token's offset, and reuses word results by immutable text-subtree identity and word-character configuration. The 1,000-unit cache threshold and 2,000-list threshold are observable implementation constants. The 50,000 argument is threaded through recursive calls without restricting scanning. Cached subtrees ignore the new invocation's exclusion offset and recursive aggregation can exceed 2,000. JS regex-construction failure takes the fallback branch, a character-class scan without the Unicode properties or plus quantifier.
- A result covers `[from,to]`, with `to` defaulting to the query position. `validFor` is a whole-range regex or `(text, from, to, state) -> bool`. Anchored regexes and predicate outcomes are evaluated on the mapped text. `map(result, changes)` remaps position-dependent payloads or invalidates by returning null, while the framework tracks positions. `update(result, mappedFrom, mappedTo, context)` can synchronously replace a stale result, including its range. Its context has `explicit=false` and no view. `filter=false` bypasses matching. Upstream documents `validFor` as inappropriate with `filter=false`, while the state reuse code still evaluates it when supplied. Treat that combination as a compatibility edge.
- Each source is inactive, pending (implicit or explicit), or has a result. Typing is a simple update and conditionally activates inactive sources. Backspace is a simple update without activation. A recognized picked completion with a true activation predicate resets and reactivates. Otherwise an explicit selection resets, and a non-typing document change resets results whose ranges it touches while mapping surviving ranges. State effects are applied in transaction order after classification. Closing clears each source. Starting resets sources to pending with the supplied explicitness.
- For simple input, call the result mapper on nonempty changes, map `from` with default association and `to` with association +1, and reject a cursor past `to` or an invalidated payload. Backspace rejects when the previous cursor was at original `from` or the new cursor is below the original limit. On receipt, the limit is `min(originalPos, from + (explicit ? 0 : 1))`. Check `validFor` first, try `update` next, or go pending. For unrelated transactions call `map` and map range/limit with the same associations. If everything settles with no displayed options and results remain, discard those results.

[Completion protocol](https://code.haverbeke.berlin/codemirror/autocomplete/src/commit/5e4c57ab8d0bfd0a8428c6c129741f4a47faa8fc/src/completion.ts) · [Word source](https://code.haverbeke.berlin/codemirror/autocomplete/src/commit/5e4c57ab8d0bfd0a8428c6c129741f4a47faa8fc/src/word.ts) · [Per-source reducer](https://code.haverbeke.berlin/codemirror/autocomplete/src/commit/5e4c57ab8d0bfd0a8428c6c129741f4a47faa8fc/src/state.ts#L203)

### Query scheduling and cancellation

- Initially pending sources can run immediately when the view plugin is created. View updates debounce queries with a 50 ms delay for any start effect and the configured typing delay otherwise. At most one in-flight query for a source identity is scheduled through the ordinary update path. Even a synchronous answer enters the same Promise completion path. With multiple sources, all finished results publish together if all finish first. Otherwise the first completion schedules acceptance after `updateSyncTime`, enabling partial publication. A disabled old dialog also schedules an acceptance pass when queries start.
- A query records start time, context, and transactions since start. Abort on reset or non-simple selection/document updates, any document change if a listener requested `onDocChange`, or when the transaction backlog would exceed 50 and elapsed time exceeds 1,000 ms. Regular typing/backspace can be replayed. Call listeners in registration order, logging exceptions, then set `aborted=true` and ignore future fulfillment. Listeners registered after abort are ignored. A pending-source removal, explicit close effect, or plugin teardown alone does not invoke the same listeners in this pinned source. Preserve the resulting observable outcome through replay and host teardown handling.
- For a returned result, replay transactions from the query snapshot and publish only a surviving result. If replay invalidates the result and the current source is still pending, restart it immediately. For a null response, replay from inactive and clear pending only when replay does not reestablish it. A rejected promise closes completion and logs the error through the editor even if the query was marked aborted. Synchronous throws occur before `Promise.resolve` and are outside that rejection handler.
- IME tracks None, Started, Changed, ChangedAndMoved. After a composition start, typed input sets Changed and a subsequent selection transaction sets ChangedAndMoved. Composition end in the latter state schedules an implicit start after 20 ms to avoid reentrant dispatch. Editor blur closes after 10 ms when configured unless focus moves into the list/info wrapper. Wrapper focus-out closes synchronously unless focus returns to the editor content.

[Query plugin and event handlers](https://code.haverbeke.berlin/codemirror/autocomplete/src/commit/5e4c57ab8d0bfd0a8428c6c129741f4a47faa8fc/src/view.ts) · [Context abort API](https://code.haverbeke.berlin/codemirror/autocomplete/src/commit/5e4c57ab8d0bfd0a8428c6c129741f4a47faa8fc/src/completion.ts#L86)

### Matching, score and deduplication

Score sorts descending. Offsets and lengths are UTF-16 code units. The fuzzy core reads code points where it iterates characters. Each pattern code point is paired with the first code point of its uppercase expansion or lowercase expansion when already uppercase. Case detection for boundaries uses ASCII lower-case presence for camel-case transitions, ASCII letter/digit classes below 0xff, and casing comparisons above that threshold. Non-word-to-word transitions and position zero are boundaries. Strict mode compares the leading pattern-length substring with the literal pattern, then its JS lowercase form, and highlights that prefix. Empty strict pattern produces a zero-length pair. [Matchers](https://code.haverbeke.berlin/codemirror/autocomplete/src/commit/5e4c57ab8d0bfd0a8428c6c129741f4a47faa8fc/src/filter.ts)

| Priority in fuzzy matcher | Outcome / base score |
| --- | --- |
| Empty query | All labels, score −100 and no highlight. Candidate shorter than query rejects. |
| One code point | Prefix only. Exact label 0, longer label −100, plus −200 if folded. |
| Literal prefix | 0 for full match, −100 otherwise. |
| Word-start sequence, begins at zero and skips no recognized word boundaries after matching starts | −100, plus −200 if folded, minus label length. |
| Contiguous folded prefix | −200 minus label length and another −100 if not full. |
| Literal internal substring | −700 minus label length. |
| Contiguous folded internal substring | −900 minus label length. |
| Remaining whole word-start sequence | −800, plus −200 if folded and −1100 if a boundary was skipped, minus label length. |
| Remaining arbitrary subsequence | Reject if there are exactly two pattern code points. Otherwise −1300, another −700 if starting later, minus label length. |

The scan-based paths only examine the first 200 UTF-16 units. Literal substring search covers the entire label. Position lists merge contiguous highlight ranges. Capture the pinned folded-adjacent end calculation (`unitOffset + 1`), the non-backtracking adjacent scanner, and reused match buffers and their effect on successive candidates before optimizing. Strict case folding uses whole strings and may differ from fuzzy single-code-point folding. [Matcher implementation](https://code.haverbeke.berlin/codemirror/autocomplete/src/commit/5e4c57ab8d0bfd0a8428c6c129741f4a47faa8fc/src/filter.ts)

- Filtered results add `boost || 0`. For standard labels use matcher ranges. A truthy `displayLabel` instead uses `getMatch(completion, matched)` if supplied, or no highlight. Unfiltered options call `getMatch(completion)` if supplied and receive score `1e9 - accumulatedOptionCount`, preserving supplied order at this stage. Base score arithmetic is followed by section offsets and configured tie-breaking.
- The first occurrence of a section name defines its ordering metadata. Dynamic sections compare descending on maximum filtered option score against other dynamic sections, with ordinary numeric rank and then name as fallback. Unranked and dynamic rank default to the equivalent of `1e9` for cross-kind comparison. Sections receive offsets of −100,000, −200,000, etc. Unsectioned items receive no section offset. A section ranks via score arithmetic, so unusual unfiltered, very long, or boosted inputs should use the implementation as oracle. In particular, dynamic section scores are recorded only for filtered options. Comparing two dynamic sections when this score map was never constructed can fail.
- Sort ties use the configured comparator with stable sorting. Deduplication examines consecutive sorted options only, using matching label, detail, apply and boost plus matching type when both types exist. Prefer the greater richness score `boost*100 + (apply?10:0) + (info?5:0) + (type?1:0)`. Each candidate becomes the next comparison's predecessor, even when it is skipped. Preserve identity-sensitive apply functions and options, absent versus empty fields and zero boosts where comparisons distinguish them.

[Ranking and deduplication](https://code.haverbeke.berlin/codemirror/autocomplete/src/commit/5e4c57ab8d0bfd0a8428c6c129741f4a47faa8fc/src/state.ts#L11)

### Dialog, command and apply semantics

- Closed, open-enabled, and open-disabled are distinct. A rebuild while pending preserves the old dialog disabled absent a result-publication effect. A publication can enable partial results. Pending with zero new options retains an old dialog disabled when one exists. If no sources are pending, an empty rebuild closes. Keep the tooltip timestamp across rebuilds and map the tooltip position on document changes. The initial anchor is the minimum `from` of active results. If previous selection differs from the configured initial selection and was present, retain it when the exact completion object remains. Otherwise use the initial selection (index 0 or none). If a previous selection already equals the configured initial index, rebuilding follows the new list at that index.
- `startCompletion` dispatches an explicit request when the field exists. `closeCompletion` succeeds when any source is active or pending. `moveCompletionSelection` requires an enabled dialog past the interaction delay, wraps at option boundaries, and clamps when paging. With no selection, forward selects first, backward selects last. Page step is `max(2, floor(tooltipHeight / firstLiHeight) - 1)` when the tooltip is mounted, and 1 otherwise. `acceptCompletion` requires a writable state, an enabled selected dialog, and elapsed interaction delay.
- Applying resolves the option's source to its **current** active result and uses its mapped endpoints. `completion.apply || completion.label` uses the label for an empty apply string. String apply calls `insertCompletionText`, annotates `pickedCompletion`, and dispatches. A custom function gets the current range and is responsible for its own dispatch and annotation. Text insertion computes offsets from primary selection start, expands `to` to each selection's endpoint when original `to == main.from`, and mirrors other ranges only when the original replacement is empty or their substring at the offsets equals the main range text. Uses editor line-separator conversion, trailing cursors, scroll into view, and `input.complete`.
- Commit characters run in a highest-precedence keydown handler. Requires enabled selected dialog and a nonempty key of one UTF-16 unit. Ignores Meta and Ctrl except Windows AltGr (Ctrl+Alt), allowing Alt and Shift. Per-completion character array takes priority, including an empty array, over result defaults. Applies the completion and returns false to allow ordinary key insertion. The pointer and commit paths call apply directly, so they do not inherit the keyboard accept command's delay or read-only guard. A pointer click on a rendered stale row also attempts direct apply and fails when its source no longer has an active result.

[Dialog and apply](https://code.haverbeke.berlin/codemirror/autocomplete/src/commit/5e4c57ab8d0bfd0a8428c6c129741f4a47faa8fc/src/state.ts) · [Commands and commit characters](https://code.haverbeke.berlin/codemirror/autocomplete/src/commit/5e4c57ab8d0bfd0a8428c6c129741f4a47faa8fc/src/view.ts) · [Multi-range text helper](https://code.haverbeke.berlin/codemirror/autocomplete/src/commit/5e4c57ab8d0bfd0a8428c6c129741f4a47faa8fc/src/completion.ts#L303)

### Tooltip rendering and info lifecycle

- A closed editor with sources gets `aria-autocomplete=list`. An open dialog adds `aria-haspopup=listbox`, `aria-controls` and an active descendant only when selected. The list uses `role=listbox`, `aria-expanded=true`, and a translated “Completions” label. Options are indexed `li[role=option]` elements. Track the selected row and scroll it into view with CSS scale correction. Apply the disabled class while a stale dialog remains.
- Limit the rendered list to a window around the selected row. In the first half align windows from index zero, and in the second half align backwards from total length. With no selection start at zero. The window changes on list replacement or when selection leaves it. Add incomplete top/bottom affordances, whose clicks move selection to the adjacent off-window boundary. Scrollbar mouse down prevents focus change. Option mouse down finds an indexed ancestor and applies it. Render custom/default section header at transitions, skipping the header for the first visible row when the window starts after zero.
- Render contributions in stable position order. Standard positions are icon 20 (ARIA-hidden, CSS suffixes derived from types), label/highlights 50, and truthy detail 80. Use `displayLabel || label` and exact match slices. Recompute tooltip class on editor updates, apply option classes at row creation, and keep the theme's selected/disabled states, underline spans, ellipses, and section styling. Base icons are supplied for class, constant, enum, function/method, interface, keyword, namespace, property, text, type and variable.
- When a new row element gains selection, dispose of prior attached info and resolve the new info as text, node, owned node, promise or absence. The synchronous path establishes `aria-describedby`. The async path checks state-field object identity before attaching and logs promise failures. A late stale owned payload is never mounted or destroyed by this renderer. Destroy attached owned content on replacement/unmount. Selection clearing removes the old row's selected/description attributes. The implementation only calls `destroyInfo` on new selection, replacement or unmount, so selecting a negative index can leave hidden retained content until a later replacement/unmount.
- Position info on the side with preference for LTR-right or RTL-left, flip for better available width, clamp vertically and to 400px when it fits. When space is too narrow, use the 30px side inset and put it above/below the option based on vertical extent. Account for CSS scale and clipping, suppress placement when the selected row is off the visible list by the 10px boundary rule, and recompute on list scroll and tooltip positioning. Custom position callbacks receive measured rectangles. The web adapter needs the DOM lifecycle and accessibility behavior. The native adapter can expose equivalent semantic surfaces and measurement inputs.

[Tooltip](https://code.haverbeke.berlin/codemirror/autocomplete/src/commit/5e4c57ab8d0bfd0a8428c6c129741f4a47faa8fc/src/tooltip.ts) · [Placement](https://code.haverbeke.berlin/codemirror/autocomplete/src/commit/5e4c57ab8d0bfd0a8428c6c129741f4a47faa8fc/src/config.ts#L129) · [Theme](https://code.haverbeke.berlin/codemirror/autocomplete/src/commit/5e4c57ab8d0bfd0a8428c6c129741f4a47faa8fc/src/theme.ts)

### Snippets

- Compile once. Split CRLF, CR and LF. Recognize `${}`, `#{}`, bare names, numeric fields and numeric defaults (`${1:name}`). Strip backslashes before literal braces. Repeated numbered fields unify by ordinal and named unnumbered fields unify by nonempty name, including matching a previously created named numbered field. Anonymous placeholders are independent. Numeric stops sort before ordinary unnumbered fields. Zero maps to sentinel `1e9`, so it follows ordinary numbered stops. The documented “last stop” contract is tested with numbered placeholders. Mixed zero and unnumbered fields may put the zero stop before unnumbered fields. Nested/escaped templates should have direct oracle fixtures for the iterative parser and offset adjustments.
- Instantiate relative to insertion line indentation. On every subsequent line append one `indentUnit` per leading template tab, remove those tab characters, and translate field ranges into absolute offsets. Use literal text lines for the transaction. Replace only the requested range (expanding through main selection when `to == main.from`), select every occurrence of internal field zero, and emit completion annotations only when invoked with a completion. Capability for multiple selections is supplied by the editor configuration.
- Install snippet state, decoration, pointer handling, theme and highest-precedence keymap lazily if a later field exists. A zero-width field is a dotted position widget, a nonempty field is marked. Map original endpoints with TrackDel and associations −1/+1. Loss of either endpoint of any occurrence clears the active snippet. An explicit selection clears it when any selected range is outside all occurrences of the active field. Set/move effects take precedence in the field update.
- Tab moves forward, Shift-Tab backward, and Escape clears. The `snippetKeymap` facet uses the first contributed map or the defaults. Moving into the final field selects it and clears active state. Prev at the first field or commands without an active snippet return false. A pointer hit on a different field selects all its occurrences and clears state if it is last. Pointer hit testing uses inclusive endpoints and the first matching range.

[Parser, instantiation and state](https://code.haverbeke.berlin/codemirror/autocomplete/src/commit/5e4c57ab8d0bfd0a8428c6c129741f4a47faa8fc/src/snippet.ts) · [Snippet theme](https://code.haverbeke.berlin/codemirror/autocomplete/src/commit/5e4c57ab8d0bfd0a8428c6c129741f4a47faa8fc/src/theme.ts#L76)

### Automatic bracket closing

- `closeBrackets` installs a text input handler and tracked closing ranges. `CloseBracketConfig` takes first `languageDataAt("closeBrackets", main.head)` and defaults to openers `( [ { ' "`, before string `)]}:;>`, and empty string-prefix list. The explicit pair table is `()[]{}<>«»»«［］｛｝`. Unlisted ASCII tokens close as themselves and other unlisted tokens use the next code point. The browser input handler rejects read-only, IME composition (different check for Android), multi-code-point inserts, or edits outside the main selection. Programmatic `insertBracket(state, bracket)` returns the custom transaction or null and relies on installed state for tracked lookups.
- All ranges must support the operation, or no custom transaction is generated. For a nonempty selection, wrap it, preserve anchor/head direction and track the generated closer. An asymmetric opener at an empty cursor pairs before EOF, whitespace, or an allowed character. Typing an asymmetric closer first requires a tracked occurrence at main selection start, then all ranges must be empty with a matching next character. The transaction replaces the identical closer and advances the selection. Closer ranges map through edits, use TrackAfter for the effect, and are filtered to the main cursor line when selection is explicitly set.
- Symmetric quote rules use syntax-tree/context checks. If the next character is the same token, pair at a syntax node start, otherwise skip a tracked closer (three quotes if configured and present). When two same quotes precede the cursor and a string may start there, type the third and insert a triple closer. Otherwise pair only before a non-word when the previous character or recognized string prefix admits a start, outside probable string content. The probable-string check follows at most five boundary ancestors and checks nested children for an already closed quote span.
- `deleteBracketPair` is a writable-state Backspace command. All selections must be empty and between matching configured adjacent tokens. It deletes both sides and emits `delete.backward` even for an untracked closer. Insertion and skipping emit `input.type`. These operations request scrolling.

[Bracket API, state and rules](https://code.haverbeke.berlin/codemirror/autocomplete/src/commit/5e4c57ab8d0bfd0a8428c6c129741f4a47faa8fc/src/closebrackets.ts)

## Lint surface

| Public name | Contract |
| --- | --- |
| `Diagnostic` | Required `from, to, severity, message`. Optional `markClass, source, renderMessage(view), actions`. Zero-length ranges are valid. Severity union is `hint, info, warning, error`. |
| `Action` | `name`, optional `markClass`, and `apply(view, mappedFrom, mappedTo)`. |
| `LintSource` | `view -> Diagnostic array`, immediate or promised. |
| `linter(sourceOrNull, config?)` | Install lint extensions and scheduling. A null source contributes configuration alone. |
| `forceLinting(view)` | Runs pending idle work now if plugin exists and a scheduled run remains. |
| `setDiagnostics(state, diagnostics)` | Transaction spec with `setDiagnosticsEffect`, and appends lint extensions when missing. |
| `setDiagnosticsEffect` | Public typed state effect carrying a diagnostic array. Install the lint field separately when dispatching this effect directly. |
| `diagnosticCount(state)` | Returns the size of the current decoration set (segments), or zero without lint. This may differ from distinct diagnostic count. |
| `forEachDiagnostic(state, f)` | Iterates marked diagnostics, calling `f(originalDiagnostic, mappedFrom, mappedTo)`. Completion order follows when diagnostics leave the pending segment set. |
| `openLintPanel`, `closeLintPanel`, `nextDiagnostic`, `previousDiagnostic` | Commands. Open installs lint if needed and focuses panel. Close is handled iff open. Next/previous select and reveal diagnostics with programmatic hover. |
| `lintKeymap` | Mod-Shift-m (preventDefault) opens the panel. F8 goes to next diagnostic. Previous is exported and has no entry in this array. The extension leaves installing this array to the caller. |
| `lintGutter(config?)` | Separate gutter extension consuming the diagnostics effect with its own marker/hover filters. |

`Severity`, `DiagnosticFilter`, `LintConfig`, and `LintGutterConfig` appear in public signatures or fields by structure. There are no named exports for these declarations. `LintConfig` has `delay` (750 ms), `needsRefresh` (null), `markerFilter` and `tooltipFilter` (null), `hideOn` (function returning null), and `autoPanel` (off when absent). Merge delay with maximum, filters by composition in contribution order, needsRefresh and autoPanel with OR, and hideOn by JS truthiness OR of callback results. `LintGutterConfig` has `hoverTime` (300 ms), `markerFilter`, and `tooltipFilter` (both null by default), using ordinary config merge. [Public API and config](https://code.haverbeke.berlin/codemirror/lint/src/commit/f71583124fa13052d0ac1c5ead5813448a429353/src/lint.ts) · [API documentation manifest](https://code.haverbeke.berlin/codemirror/lint/src/commit/f71583124fa13052d0ac1c5ead5813448a429353/src/README.md)

### Lint scheduler

- The plugin schedules at creation and on document change, lint config identity change, or `needsRefresh(update)`. Updating the deadline while a timer is already pending lets the timer reschedule itself if it fires more than 10 ms before the target time. Forcing a pending timer sets its deadline to now and executes it synchronously up to the asynchronous answer path. Destroy clears the timer.
- Invoke all sources with the live view and wrap each result as a promise. Accumulate successful values in **resolution order**. If all finish, publish immediately. Otherwise start or reset a 200 ms timer after each success, then publish the collected results on inactivity. Late successes can trigger another cumulative publication. Rejections are logged and do not count as successes. With all failures there is no successful publication, and one stalled source does not prevent partial publication after another success. Synchronous throws execute outside the promise rejection path.
- Dispatch a batch only when the current immutable document object equals the request snapshot's document object. Selection-only updates can coexist with a valid result. The guard does not include config/source identity or a run generation. For parity, explicitly test same-document reruns, late batch results and any lifecycle behavior supplied by the view runtime. Applying an otherwise eligible batch uses `setDiagnostics(currentState,...)`.

[Scheduler and batching](https://code.haverbeke.berlin/codemirror/lint/src/commit/f71583124fa13052d0ac1c5ead5813448a429353/src/lint.ts#L350)

### Storage, mapping and rendering

- On `setDiagnosticsEffect`, filter through content `markerFilter`, then stably sort by `from`, then `to`. Sweep start and end boundaries to make consecutive nonoverlapping segments carrying the entire active diagnostic list. Render by maximum severity (error > warning > info > hint), appending all active `markClass` values for marks. Interior segments have inclusive end when some contributing diagnostic continues beyond the segment. Ordinary outer boundaries are non-inclusive. Stop scanning past the document and clip ends to document length. Each downstream content consumer receives the filtered segment memberships.
- An aligned original diagnostic segment can become a widget for an empty range or a range shorter than 10 units containing only line breaks. An overlapping nonempty range can supply severity and membership for an empty widget at the same starting boundary. Newline widgets have identical decoration endpoints at the start. Document edits map decorations through changes, can drop covered ranges, and can preserve original diagnostic fields alongside mapped endpoints.
- `forEachDiagnostic` tracks diagnostic object identities across consecutive segments and reports each membership run once when that identity is absent from the next segment or iteration ends. Shorter overlapping diagnostics may be reported first. It derives the current range from segment spans, including widget collapse. `findDiagnostic` similarly resolves an identity from current segments by extending until discontinuity. On edits, preserve the panel selection identity when resolvable from its mapped start (assoc +1), else choose the next diagnostic there. Replacing diagnostics selects the first available diagnostic in the new set.
- The content hover chooses the first covering segment that matches pointer-side association (at a left start boundary require side +1, at a right end require −1, widgets match their point). Tooltip anchor/end are the segment and the tooltip prefers above. Apply `tooltipFilter` to the found memberships. The comment says an empty list suppresses the tooltip, but content code only checks falsiness and JS empty arrays are truthy. A separately filtered gutter hover does explicitly suppress an empty list.
- Content hover hides on explicit `hideOn` result, falling back on diagnostics replacement or an edit touching the original anchor line through the tooltip end. Diagnostic lists render severity, custom message node or text, optional source and action buttons. Action activation resolves current endpoints by original object identity. If absent it is skipped. Both mouse-down and click handlers prevent default and use a per-button 100 ms guard. Keyboard panel actions use the same mapped lookup and bypass that pointer guard.
- The base theme provides severity-specific underlines, severity-colored point widgets, selected-range highlights when the panel is open, severity borders on diagnostic rows, and action styling. Message and action rendering are host adapter concerns.

[Interval, mapping, hover and navigation source](https://code.haverbeke.berlin/codemirror/lint/src/commit/f71583124fa13052d0ac1c5ead5813448a429353/src/lint.ts#L89) · [Renderer and theme](https://code.haverbeke.berlin/codemirror/lint/src/commit/f71583124fa13052d0ac1c5ead5813448a429353/src/lint.ts#L465) · [Iterator](https://code.haverbeke.berlin/codemirror/lint/src/commit/f71583124fa13052d0ac1c5ead5813448a429353/src/lint.ts#L1004)

### Lint panel and diagnostic navigation

- Direct open appends the extension when absent, focuses the listbox, and returns true. Direct close returns false when absent/closed. With auto-panel, replacement opens or closes according to **raw input length** before content filtering. Document mapping closes an open auto-panel when the last decoration disappears. An active accent is shown for a nonempty selected diagnostic only while the panel is open.
- Panel rows follow first encounter in mapped segment order and deduplicate by diagnostic identity. Row identity is reused when possible. The panel is a focusable localized “Diagnostics” listbox with option IDs, selection, active descendant, selected scrolling (with scale correction), localized close control and synthetic “No diagnostics” info row. Mouse clicks select corresponding diagnostic rows and move the editor selection/scroll. Panel selection is independent of arbitrary editor cursor movement.
- With focus inside the list and no Ctrl/Alt/Meta, Escape closes and returns focus to editor. ArrowUp/PageUp and ArrowDown/PageDown move by one with wrapping. Home/End go to first/last. Enter focuses the editor. ASCII A–Z may trigger an action using the first unassigned case-insensitive letter in each action name, in name order. The chosen letters are underlined on the selected row. Recognized key paths prevent default. Panel row movement does nothing when there is no selected diagnostic.
- Next looks up the first eligible diagnostic from `main.to + 1`, then wraps to the beginning unless that is exactly the current range. Previous scans segments for the greatest start among those ending strictly before `main.to`, falling back to the last segment unless its start is the current selection start. Preserve the actual next/previous asymmetry for overlapping diagnostics. Both select the range, scroll, and activate content lint hover until an edit or selection head exits the range.

[Commands](https://code.haverbeke.berlin/codemirror/lint/src/commit/f71583124fa13052d0ac1c5ead5813448a429353/src/lint.ts#L285) · [Panel](https://code.haverbeke.berlin/codemirror/lint/src/commit/f71583124fa13052d0ac1c5ead5813448a429353/src/lint.ts#L519)

### Lint gutter

- Group raw diagnostics by the line containing each start. Each line gets one marker with all its diagnostics and the highest severity. Apply gutter `markerFilter` separately from content filtering. Marker range starts map on ordinary edits and rebuild when the diagnostics effect arrives. Block-widget markers aggregate diagnostics from marker starts strictly inside the widget interval. Render the severity icon by class (info square, warning triangle, error circle in the default theme).
- Apply gutter `tooltipFilter` when producing marker DOM and attach hover only for a nonempty list. Mouse movement on a marker restarts the configured timer, leaving cancels it. When elapsed, compute the line using marker coordinates and anchor beneath the marker with `clip=false` and marker bounds as the coordinate source. Global movement keeps it open within a 10px margin or inside a lint tooltip and clears it after exiting. Gutter tooltip state maps or hides on document-changing transactions via the lint hide predicate, then applies explicit tooltip effects. A diagnostics-only effect does not take that document-change hide path.

[Gutter state, hover, theme and configuration](https://code.haverbeke.berlin/codemirror/lint/src/commit/f71583124fa13052d0ac1c5ead5813448a429353/src/lint.ts#L802)

## Upstream tests

The autocomplete file puts **38 cases** inside one browser Mocha test, “autocomplete works.” They run in groups of at most 15 with distinct editor views. The helper installs provided sources as an override, enables multiple selections, uses 0 ms interaction delay, 10 ms typing debounce, 40 ms result synchronization, and a 1,000 ms per-assertion synchronization timeout. Some cases use a single-use source wrapper that fails if queried again. The shorthand source `words` is “one onetwothree OneTwoThree two three”. [Browser suite](https://code.haverbeke.berlin/codemirror/autocomplete/src/commit/5e4c57ab8d0bfd0a8428c6c129741f4a47faa8fc/test/webtest-autocomplete.ts)

| Case | Observable assertion |
| --- | --- |
| By-word preference | `ott` with `words` → `OneTwoThree onetwothree`. |
| Merge multiple sources | `one`, `words` plus `onet bonae` → `one onet onetwothree OneTwoThree bonae`. |
| One-letter prefix only | `t`, `words` → `three two`. |
| Two letters reject split match | `wr`, `words` → empty. |
| Case preference | `eTw`, `words` → `OneTwoThree onetwothree`. |
| Empty query | `a b foo` all shown. |
| Alphabetical ties | `a` with `ac ab acc` → `ab ac acc`. |
| Sort text | `ac` with sortText `aa` precedes `ab`. |
| Duplicate removal | Sources `two` and `two three` at `t` → `three two`. |
| Uppercase labels | `sel` → `SELECT SELECTIVE SCOPE_CATALOG`. |
| Penalize skipped word starts | `abc` → `xabc aVeryBigCar`. |
| Length preference | `hair` → `Hairstyle chair BigChair aVerySmallChair`. |
| Slow source partial publication | Explicit at `on`: `one` first, then `one ono` after the delayed source. |
| Typing activation | Type `o` → `one`. |
| Typing refinement | With one source call: `o` → `okay one ono`, `on` → `one ono`, `one` → `one`, `onek` → empty. |
| Implicit backspace | Type `on` → `one`, backspace → `ohai okay one`, backspace again → empty with single-use sources. |
| Explicit backspace to empty | Explicit → `one two`, type `o` → `one`, delete → `one two`. |
| Explicit non-spanning edit | Explicit then `o` → `one`, space → empty, deleting space stays empty. |
| Explicit backspace past range start | `foo.o` → `one`, delete `o` → `one two`, delete period → empty. |
| Explicit unmatched edit | Explicit → `one`, type `x` → empty, deleting `x` stays empty. |
| Selection reset on refinement | `p` → `primitive-classnames print proxy`. Append `rin` → `print primitive-classnames` and DOM aria-selected text `print`. |
| Requery invalid span | Type `t` → `tag1`, append space then `t` in one dispatch → `tag3`. |
| Source without validFor | Explicit → `tag0`, type `ta` → `tag2`, delete → `tag1`, delete → `tag0`. |
| Type while slow query running | Type `o`, wait 80 ms, then `n` → `one`. The delayed source may run only once. |
| Delete while slow query running | Type `ta`, wait 80 ms, delete → `tag1`. |
| Irrelevant edit preserves dialog | Completing `woo o`, insert `!` at zero and preserve exact tooltip DOM object. |
| Replace selected range | Selection (1,5) in `hello world`, apply `hey` → `hey world`. |
| Replace reversed selection | Selection (5,1) yields the same document. |
| Explicit result end | Source supplies `from=0,to=4` for `brrr` and apply replaces it with `brrrr`. The fixture's default cursor is at 4 despite the test title mentioning “beyond cursor”. |
| Static list reuse | `t` → `three two`, type `h` → `three`, delete → `three two`, delete → `one three two` without requery. |
| Punctuation in static labels | `x` settles inactive, then `$` yields `$baz.boop $foo.bar $foo.quux`, then `foo.b` narrows to `$foo.bar`. |
| Abort handlers | Selection move during query yields trace `start false, aborted, fin true`. |
| Unfiltered source | At `o`, ordered unfiltered `ok hah` wins before filtered `one`. |
| Multiple matching cursors | `o\no` → `okay\nokay`. |
| Secondary prefix mismatch | `o\na` → `okay\na`. |
| Synchronous result update | Initial `a aha`, append `h`, immediately `aha`. |
| Map apply position | Insert `woooooo` before the original cursor after list arrives. Apply → `woooooo\n\npow`. |
| Snippet zero stop | `foo(${1:bar})${0}` inserts `foo(bar)`, selects `bar`, then Tab command selects empty at offset 8. |

The lint file runs seven Node tests, using `setDiagnostics`, `forEachDiagnostic`, ordinary state transactions, and `EditorView.decorations`. Its ordinary fixture document is `0123456789`. [Node suite](https://code.haverbeke.berlin/codemirror/lint/src/commit/f71583124fa13052d0ac1c5ead5813448a429353/test/test-lint.ts)

| Case | Observable assertion |
| --- | --- |
| Stores diagnostics | Warning 0–1 and error 3–4 round-trip. |
| Maps diagnostics | Delete 2–5 with diagnostics before at 0–2, inside at 3–4 and after at 5–7. Retain 0–2 and 2–4, drop the middle. |
| Excludes new text at boundaries | Inserting `x` at 2 with errors 0–2 and 2–4 yields 0–2 and 3–5. |
| Overlapping diagnostics | Error 3–4 `c`, warning 0–5 `a`, error 0–5 `b`, warning 4–8 `d` round-trip in that output order. |
| Empty diagnostics | Errors 2–2 `b`, 2–2 `c`, warning 0–5 `a`, warning 5–5 `d` round-trip in that output order. |
| Nonoverlapping decorations | For 0–5 warning, 0–5 error, 3–4 error, 4–8 warning, segments are errors 0–3, 3–4, 4–5 and warning 5–8. |
| Point and newline-only widgets | On `a\nb\n\ncd` use warning 0–0, errors 1–2 and 3–5, warning 6–6. All are widgets at 0, 1, 3, 6 respectively. |

### Verification

Both checked-in test files passed unmodified against the canonical checked-out TypeScript. The scratch runner used esbuild aliases for the package-under-test imports, Mocha 12.0.3 with a browser workspace in headless Chrome 154.0.8037.93 for the 38 autocomplete cases, and Node 24.21.0 for all seven lint tests. Dependencies resolved from npm were CodeMirror state 6.7.6, view 6.44.2, language 6.13.1, Lezer common 1.5.7, crelt 1.0.7, and ist 1.1.7. Harness coverage was one browser plus Node. The canonical clones were clean after the tests.

## OCaml port design

1. **Establish the shared transaction contract.** Use abstract `Pos.t` for UTF-16 offsets, typed delta and half-open range operations, and association/mapping variants such as `Before | After` and `Simple | Track_del | Track_after`. Centralize UTF-8 byte/UTF-16 offset conversion at native text boundaries. Preserve oriented selection `anchor/head` as well as ordered `from/to`. Batch changes with the editor's existing range semantics and preserve annotations and configuration precedence. A typed `'a Effect.key` and `'a Annotation.key` with existential packing can carry selected index, source publication, lint diagnostics, bracket markers, and picked completion.
2. **Use small typed records and variants for the public model.** An apply variant can be `Default_label | Insert_text of string | Custom_apply of callback`. Implement empty replacement fallback in its compatibility interpreter. Model info as `Text | Render` returning immediate/async optional content, with a destructor on an owned node. Sections can be `Named | Section` with rank `Default | Rank of float | Dynamic`. Capture matcher spans as pairs and flatten only at compatibility boundaries. Model source results as a record with `filter_mode`, `valid_for`, `map`, `update`, known range and options. A filter-policy variant clarifies ranking and callbacks. The compatibility input path should accept observed permissive combinations such as unfiltered plus validity checking. A closed lint severity variant should carry an explicit weight function.
3. **Keep identity explicit.** Assign stable typed IDs to sources, completions, diagnostics, and document versions in the respective host/editor scopes. Distinguish a completion from a ranked option occurrence referencing its source. A diagnostic stores the original reported record and stable identity, while render segments hold current offsets and memberships. Preserve object identity effects in duplicate resolution, selection retention, source reuse, weak cache behavior, lint row reuse and actions. Keep records immutable except for narrow scheduler/resource ownership. Use records for public data and GADTs at heterogeneous typed key/effect boundaries.
4. **Use reducers plus host effects.** Keep `Inactive | Pending of activation | Result of active_result`, a separate query lifecycle (`Running | Resolved of result option | Aborted`), and `Closed | Enabled | Disabled` completion dialog states. Keep lint source batches, panel/focus state, gutter hover timers, info request lifetime and snippet session explicit. Reducers consume transactions, modelled input/focus/IME events, timer wakes and typed source responses and produce effects such as Dispatch, Schedule, Start_query, Log, Cancel, Focus and Request_measure. Inject monotonic clock, cancellable scheduler, locale comparator, regex operations, and command/key event metadata. Preserve the two upstream batching algorithms separately. Generation IDs are suitable for delivering completion responses and cancelling stale info when their lifecycle predicates match the pinned code. Lint eligibility at this revision depends on document identity, including same-document reruns.
5. **Use one semantic rendering model with two widget adapters.** Expose completion row indexes, section headers and marker flags, selection/scroll requests, mapped lint spans/points, diagnostic rows and gutter markers. Accept measured rectangles through the common adapter contract for paging/info/gutter placement. Melange supplies JS/DOM nodes, event phases, ARIA attributes, styles and renderer callbacks. Native supplies widgets, accessibility roles/action names, focus transitions, hit-testing, styling and resources. An abstract `Ui.node` in a backend module signature or a functorized view callback type keeps DOM and native widgets out of document algorithms. Retain renderer callback ownership and exception boundaries.
6. **Compare against traces at the editor entry points.** Run equivalent scripts through both OCaml backends and the pinned JS reference. Compare document, oriented selections, command success, annotations, range maps, query/abort/restart sequences, effect ordering, projected rows and current versus original diagnostic coordinates. Use shared deterministic timer traces, plus host-level browser and native tests for focus, pointer/keyboard interplay, accessibility roles, measuring and disposal.

### Coverage required beyond the upstream suites

| Area | Additional parity fixtures |
| --- | --- |
| Completion API and source protocol | Default and merged configs, source precedence, empty override, source identity and language changes, mixed-language syntax guards, long/line-bound `matchBefore`, validity regex anchors/flags and predicates, mapped result invalidation, update with a new range, real end beyond cursor, effect order, picked reactivation. |
| Matching | Strict and fuzzy score/highlight vectors, astral and Unicode case behavior, overlapping adjacent scan candidates, threshold at unit 200, labels differing by composed/decomposed Unicode and locale, duplicate runs with identity/missing metadata, boost, mixed numeric/dynamic/absent sections, display labels and `getMatch`, unfiltered section interactions. |
| Completion async/time | Exact debounce and delay traces, pending with partial/disabled results, null versus rejection versus synchronous throw, replay ordering, abort-on-doc-change, abort listener errors, query aging, explicit close/source removal and plugin lifecycle behavior, blur focus transfer and IME. |
| Completion UI and apply | Key precedence and no-selection state, option wrapping vs page clamping, viewport render windows and section header boundaries, info callback timing/disposal and rejection, RTL placement and scaling, pointer/commit versus keyboard read-only/delay differences, Windows AltGr and per-option commit override, multi-selection with mismatches, line separators and annotations. |
| Word/snippet/brackets | Language word chars, repeated document occurrences and cached subtree behavior, escaped braces, repeated anonymous/named/numbered stops, mixed zero/named stops, newline indentation, pointer/Tab/backward/clear and deletion mapping, configured/nested/asymmetric and symmetric brackets, syntax prefixes, triples, astral pairs and all-or-nothing multi-range behavior. |
| Lint state and scheduling | Segment versus diagnostic count, duplicate identity and remapping span seams, clipping/EOF and zero vs line-break widgets, strongest-severity/mark classes, filters with reordered membership, late/rejected/partial batches and repeated same-document runs, config refresh, force and document invalidation. |
| Lint UI | Auto-panel with raw diagnostics filtered to empty, panel empty state, hover side boundaries and hideOn tri-state, empty content versus gutter tooltip filters, forward/backward commands with overlaps, mapped action spans and button deduplication, access keys and focus, per-line/block-widget gutter marks, movement cancellation and hover persistence. |

Treat source/comment discrepancies as explicit compatibility decisions backed by oracle fixtures. In particular, normalizing `diagnosticCount`, unifying the two lint tooltip filters, coercing all indices to Unicode scalar counts, or automatically dropping all older lint generations would change observed behavior at these pins.
