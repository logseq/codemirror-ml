# CodeMirror 6 commands and search port inventory

## Upstream baseline

| Component | Canonical commit | Scope |
| --- | --- | --- |
| `@codemirror/commands` 6.11.2 | [2d2511920a7201ba65e3a9d86e5bd941aef8dc25](https://code.haverbeke.berlin/codemirror/commands/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25) | Editing and navigation commands, keymaps, comments, history and four test suites |
| `@codemirror/search` 6.7.3 | [d1153bef3f36e9576108f928f0bc3251ff7ba4c9](https://code.haverbeke.berlin/codemirror/search/commit/d1153bef3f36e9576108f928f0bc3251ff7ba4c9) | Query and cursor APIs, search/replace, panels, occurrence selection and three test suites |
| `@codemirror/view` source baseline (package 6.44.2) | [8a90c7f7cd110aab365568221c37a3faa12794b8](https://code.haverbeke.berlin/codemirror/view/commit/8a90c7f7cd110aab365568221c37a3faa12794b8) | Rectangular selection and crosshair cursor, with relevant movement and key dispatch contracts |

The packages were cloned from their canonical host. The last GitHub commits point to the canonical host. [commands 5b9bac974f2c4af3e20b045adef949667872ecad](https://github.com/codemirror/commands/commit/5b9bac974f2c4af3e20b045adef949667872ecad) and [search 4db1811530f9e77239e5de8bd7bb155ffc0377e0](https://github.com/codemirror/search/commit/4db1811530f9e77239e5de8bd7bb155ffc0377e0). Versioned package entry points and their actual implementations determine the API. API links in comments may describe an earlier binding table.

## Commands API and behavior

### Navigation and selection

Most movement commands transform all ranges and rebuild the selection using its main index. The main head's text direction determines what visual left and right mean for the entire command. Forward/backward view movement still uses visual ordering within the directional context. Cursor operations compare selection including association. Range extension orients an undirectional range in the requested direction, retains the resulting anchor, and copies head, association, bidi level and goal column from movement. An unchanged result can return false. Typical dispatch sets user event `select` and requests scrolling. [Implementation](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/src/commands.ts#L16)

| Commands | Contract |
| --- | --- |
| `cursorCharLeft`, `cursorCharRight`, `cursorCharForward`, `cursorCharBackward`, `selectCharLeft`, `selectCharRight`, `selectCharForward`, `selectCharBackward` | Use view cluster motion. Cursor variants collapse nonempty ranges at the requested ordered end. Select variants move the head. |
| `cursorCharForwardLogical`, `cursorCharBackwardLogical`, `selectCharForwardLogical`, `selectCharBackwardLogical` | State-only, logical text indexing and cluster breaks. Cross a line break by one document position and clamp at ends. Forward movement gives assoc −1 and backward +1. Cursor variants collapse ranges first. |
| `cursorGroupLeft`, `cursorGroupRight`, `cursorGroupForward`, `cursorGroupBackward`, `selectGroupLeft`, `selectGroupRight`, `selectGroupForward`, `selectGroupBackward` | View movement across a category run, with whitespace handling and language-specific word characters. Cursor variants collapse ranges first. |
| `cursorGroupForwardWin`, `selectGroupForwardWin` | Reach the start of the next group. A nonspace start consumes the initial category followed by whitespace, while a whitespace start stops upon reaching a nonspace. |
| `cursorSubwordForward`, `cursorSubwordBackward`, `selectSubwordForward`, `selectSubwordBackward` | Case transitions and acronym boundaries, category changes, and special ASCII word punctuation such as underscores or configured dashes. Uses `Intl.Segmenter` word boundaries for an eligible monotonic BMP span with CJK-range characters when available. Cursor variants collapse ranges first. |
| `cursorSyntaxLeft`, `cursorSyntaxRight`, `selectSyntaxLeft`, `selectSyntaxRight` | Walk syntax children from the head, skipping short uninteresting whitespace/punctuation nodes. Use node boundary or jump over a matching bracket pair when node properties permit. Cursor syntax commands start at the head even for a nonempty range. |
| `cursorLineUp`, `cursorLineDown`, `selectLineUp`, `selectLineDown` | View vertical motion, including wrapping, folds, widgets, sticky horizontal goal and assoc. Cursor variants collapse a range or fall back to the directional line boundary when an empty cursor cannot move vertically. |
| `cursorPageUp`, `cursorPageDown`, `selectPageUp`, `selectPageDown` | Move by page height. With a self-scroller use client height minus maximum top/bottom scroll margins, otherwise window height, then subtract five pixels with a default-line-height floor. Cursor variants collapse existing ranges and can preserve the main cursor's on-screen vertical offset with an explicit scroll effect. |
| `cursorLineBoundaryForward`, `cursorLineBoundaryBackward`, `cursorLineBoundaryLeft`, `cursorLineBoundaryRight`, `selectLineBoundaryForward`, `selectLineBoundaryBackward`, `selectLineBoundaryLeft`, `selectLineBoundaryRight` | Go to visual wrap point, then physical boundary when stuck there. Backward logical start first targets the end of indentation (leading whitespace within a 100-position window), alternating with physical start. |
| `cursorLineStart`, `cursorLineEnd`, `selectLineStart`, `selectLineEnd` | Physical line boundary through view movement with wrapping disabled, retaining view affinity rules. |
| `cursorDocStart`, `cursorDocEnd`, `selectDocStart`, `selectDocEnd` | Single range at document limit or extend just the main anchor to that limit. Always dispatch and return true. |
| `selectAll`, `selectLine` | Always dispatch. Select entire document or undirectional whole-line blocks including a following break if present. These dispatch `select` without the common explicit scroll request. |
| `selectParentSyntax` | For a cursor, inspect the stack on each bias and favor a contained earlier node. Choose the nearest non-root strict containing construct and produce undirectional ranges. |
| `cursorMatchingBracket`, `selectMatchingBracket` | Test backward and forward at head, then adjacent before and after positions in source order. Accept a result with an end (the syntax jump separately checks `matched`). Destination is matching end's far side when the opening match starts at head, otherwise its near side. Select variant retains anchor. Leave unmatched ranges intact. |
| `addCursorAbove`, `addCursorBelow` | Start at each head and step through visual rows until reaching a different logical line, or stop if movement stalls. Deduplicate by head and make the last added range primary. |
| `simplifySelection` | Multiple ranges become just the main range. A single nonempty range collapses at its head. A single cursor returns false. |

### Editing, comments and indentation

| Commands | Contract |
| --- | --- |
| `deleteCharBackward`, `deleteCharBackwardStrict`, `deleteCharForward` | For an empty cursor, backward deletion can remove indentation to the prior indent stop or one tab when the preceding span is only tabs/spaces and within 200 positions of line start. Strict skips that indentation behavior. Forward uses the combining-aware cluster mode. Backward normally uses the single-code-point mode with additional handling for Unicode variation selectors. At a line boundary delete one break. |
| `deleteGroupBackward`, `deleteGroupForward`, `deleteGroupForwardWin` | Standard variants use position-specific categorization over grapheme-like clusters. A first ASCII space can be consumed with the next category, a longer whitespace group is its own run, and a newline is consumed alone only when starting at the line edge. Windows forward includes trailing whitespace as in Windows group motion. |
| `deleteToLineStart`, `deleteToLineEnd`, `deleteLineBoundaryBackward`, `deleteLineBoundaryForward` | First two use the line block edge and the latter two use a wrapped boundary. If already at the target edge, try one position further in that direction, clamped at the document limit. |
| `deleteTrailingWhitespace` | Remove whitespace at each line end and at EOF, including whitespace-only lines, preserving their breaks. Returns false with no changes and uses `delete`. |
| `deleteLine`, `moveLineUp`, `moveLineDown`, `copyLineUp`, `copyLineDown` | Build connected selected line blocks. A selection ending at a following line's start excludes that line. Move swaps with the neighbor and clips selection at EOF. A block already at the blocked document edge contributes neither changes nor ranges to a move that succeeds on other blocks. All blocked returns false. Copy preserves selection in the named copy through opposite mapping associations. Delete consumes the preceding break if possible, otherwise the next break, and maps a vertical movement through the deletion (wrapped geometry adjusts the vertical distance). User events are `delete.line`, `move.line`, and `input.copyline`. |
| `splitLine`, `transposeChars` | Split replaces ranges with one break, leaving cursors before it. Transpose swaps clusters or a cluster and a break around interior cursors, preserves nonempty ranges, and is unavailable for document-end cursors. Transpose uses `move.character`. |
| `insertNewline`, `insertNewlineKeepIndent` | Replace selection with configured newline, or with newline and the exact leading whitespace of the range's start line. Both dispatch with `input` and permit direct invocation in read-only state. |
| `insertNewlineAndIndent`, `insertBlankLine` | Newline uses language indent with simulated break and tab-expanded fallback. Eat following same-line whitespace. The prefix-clearing guard compares the cursor with the line start and a 100-position window, but tests whitespace with `line.text.slice(0, from)` using the absolute from position. Empty selections between matching brackets may replace whitespace with two breaks, placing the cursor on the indented middle line. Handles adjacent `()`, `[]`, `{}` and syntax-defined bracket pairs on one line. Blank-line mode inserts at the line end containing the range's end and disables bracket explosion. |
| `indentSelection`, `indentMore`, `indentLess` | Process selected lines once. A nonempty range ending exactly at a line start excludes that line. Auto-indent uses language service and preceding edits as context, normalizes whitespace-only lines to indent zero, and can reposition cursors inside indentation. No auto-indent changes still returns true when editable. Increase uses the configured indent unit. Decrease subtracts a visual indent unit and can split tabs, preserving a common prefix. User events `indent`, `input.indent`, `delete.dedent`. |
| `insertTab` | Any nonempty range delegates the entire command to `indentMore`. With all cursors, insert literal tabs and scroll using `input`. Only the indent branch has an explicit read-only guard. |
| `toggleTabFocusMode`, `temporarilySetTabFocusMode` | Delegate to view, return true. Temporary mode lasts two seconds or until a non-Tab, non-Escape, non-modifier key, and leaves permanent mode active when already enabled. The view also renews temporary mode on Escape. Mode lets Tab/Shift-Tab leave the editor. |

The shared deletion helper expands selected edges or the computed deletion target through view atomic ranges when the position is strictly inside such a range. It combines edits across cursors, requests scrolling, uses `delete.backward`/`delete.forward` for positional deletes and announces “Selection deleted” for a pure `delete.selection` transaction. Preserve per-command return values and guards even when a transaction's document change is empty. [Implementation](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/src/commands.ts#L522)

- `CommentTokens` holds optional line token and optional block open/close. Read language data with positive side and take its first result. `toggleComment` picks line toggle from the main range's starting line if available, then `toggleBlockCommentByLine`, else false. All comment mutations honor read-only.
- `toggleLineComment`, `lineComment`, `lineUncomment` use the first selected line's token per range, deduplicate lines, exclude a terminal line start, and align comment insertion to the minimum nonblank indent in the newly collected lines of each range. Skip blank lines in a multi-line range but allow directly targeted blank lines. When any eligible line is missing a token, comment the eligible set, including currently commented lines. Otherwise toggle removes recognized tokens plus at most one ASCII space. Selection maps forward after insertion.
- `toggleBlockComment`, `blockComment`, `blockUncomment` look for delimiters around or inside the range, with a 50-position margin and optional single whitespace margins. Require block tokens for every range. Toggle adds only to uncommented ranges if any, otherwise removes from commented ranges. `toggleBlockCommentByLine` expands to line text from first non-whitespace, excludes an end-at-line-start, and merges overlapping line spans. [Implementation](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/src/comment.ts)

### Commands keymaps

Read rows top to bottom. “/” between commands indicates the binding's Shift handler. An asterisk flags explicit `preventDefault` even when the command declines. `Mod` resolves to Command on macOS and Control elsewhere. An explicit platform key replaces the generic key for that platform. The `defaultKeymap` array places its own bindings before `standardKeymap`. Windows-style forward group commands are available separately. [Commands keymaps](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/src/commands.ts#L976) · [Key dispatch](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/src/keymap.ts)

| Standard key | Binding |
| --- | --- |
| ArrowLeft * | cursorCharLeft / selectCharLeft |
| Mod-ArrowLeft (Mac Alt-ArrowLeft) * | cursorGroupLeft / selectGroupLeft |
| Mac Cmd-ArrowLeft * | cursorLineBoundaryLeft / selectLineBoundaryLeft |
| ArrowRight * | cursorCharRight / selectCharRight |
| Mod-ArrowRight (Mac Alt-ArrowRight) * | cursorGroupRight / selectGroupRight |
| Mac Cmd-ArrowRight * | cursorLineBoundaryRight / selectLineBoundaryRight |
| ArrowUp * · Mac Cmd-ArrowUp · Mac Ctrl-ArrowUp | cursorLineUp / selectLineUp · cursorDocStart / selectDocStart · cursorPageUp / selectPageUp |
| ArrowDown * · Mac Cmd-ArrowDown · Mac Ctrl-ArrowDown | cursorLineDown / selectLineDown · cursorDocEnd / selectDocEnd · cursorPageDown / selectPageDown |
| PageUp · PageDown | cursorPageUp / selectPageUp · cursorPageDown / selectPageDown |
| Home * · Mod-Home | cursorLineBoundaryBackward / selectLineBoundaryBackward · cursorDocStart / selectDocStart |
| End * · Mod-End | cursorLineBoundaryForward / selectLineBoundaryForward · cursorDocEnd / selectDocEnd |
| Enter | insertNewlineAndIndent / insertNewlineAndIndent |
| Mod-a | selectAll |
| Backspace * · Delete * | deleteCharBackward / deleteCharBackward · deleteCharForward |
| Mod-Backspace (Mac Alt-Backspace) * · Mod-Delete (Mac Alt-Delete) * | deleteGroupBackward · deleteGroupForward |
| Mac Mod-Backspace * · Mac Mod-Delete * | deleteLineBoundaryBackward · deleteLineBoundaryForward |

`emacsStyleKeymap` contains the following bindings in order. Ctrl-b* → cursorCharLeft/selectCharLeft, Ctrl-f → cursorCharRight/selectCharRight, Ctrl-p → cursorLineUp/selectLineUp, Ctrl-n → cursorLineDown/selectLineDown, Ctrl-a → cursorLineStart/selectLineStart, Ctrl-e → cursorLineEnd/selectLineEnd, Ctrl-d → deleteCharForward, Ctrl-h → deleteCharBackward, Ctrl-k → deleteToLineEnd, Ctrl-Alt-h → deleteGroupBackward, Ctrl-o → splitLine, Ctrl-t → transposeChars, Ctrl-v → cursorPageDown. `standardKeymap` appends these as macOS-only rows by copying key, run, and shift. This drops Ctrl-b's explicit prevention. The documentation comment lists Alt-v, which the array omits.

| Default extras in source order | Binding |
| --- | --- |
| Alt-ArrowLeft, macOS Ctrl-ArrowLeft · Alt-ArrowRight, macOS Ctrl-ArrowRight | cursorSyntaxLeft / selectSyntaxLeft · cursorSyntaxRight / selectSyntaxRight |
| Alt-ArrowUp · Shift-Alt-ArrowUp · Alt-ArrowDown · Shift-Alt-ArrowDown | moveLineUp · copyLineUp · moveLineDown · copyLineDown |
| Mod-Alt-ArrowUp · Mod-Alt-ArrowDown | addCursorAbove · addCursorBelow |
| Escape · Mod-Enter | simplifySelection · insertBlankLine |
| Alt-l (Mac Ctrl-l) · Mod-i * | selectLine · selectParentSyntax |
| Mod-[ · Mod-] · Mod-Alt-\\ | indentLess · indentMore · indentSelection |
| Shift-Mod-k · Shift-Mod-\\ | deleteLine · cursorMatchingBracket |
| Mod-/ · Alt-A (Mac Ctrl-A) | toggleComment · toggleBlockComment |
| Ctrl-m (Mac Shift-Alt-m) | toggleTabFocusMode |

`indentWithTab` is an opt-in Tab → indentMore with Shift → indentLess binding. `historyKeymap` is separate. All five history entries explicitly prevent default. Mod-z → undo, Mod-y (Mac Mod-Shift-z) → redo, Linux Ctrl-Shift-z → redo, Mod-u → undoSelection, Alt-u (Mac Mod-Shift-u) → redoSelection. [History keys](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/src/history.ts#L408)

### History state machine

- The public API includes `history`, `historyKeymap`, `historyField`, `undo`, `redo`, `undoSelection`, `redoSelection`, `undoDepth`, `redoDepth`, `canUndoSelection`, `canRedoSelection`, `isolateHistory`, `invertedEffects`.
- Config defaults are `minDepth=100`, `newGroupDelay=500` ms and adjacency-based `joinToEvent(tr, adjacent)`. Combining configs takes maximum depth, minimum delay and logical OR of predicates.
- Maintain done/undone branches. Each normal event carries inverse changes, inverted effects, optional deferred mapping, starting selection and subsequent selection snapshots. A selection-only sentinel can anchor a branch before any edit. A new tracked edit clears redo. Depth excludes the sentinel. Selection queries inspect the top event's selection stack. Missing history returns zero/false.
- Group inverse changes when the previous event has document changes and the current user event is absent or belongs to `input.type`/`delete` (exact or dotted subtype). Ordinarily require strict elapsed time `< newGroupDelay`, absence of intervening selection snapshots and a successful join predicate. Adjacency compares changed spans in a common coordinate space including touching boundaries. Exact `input.type.compose` bypasses those three ordinary checks. `input.type.compose.start` still uses them. Compose inverses in undo order, map earlier/later effects into the correct coordinate spaces and retain the first selection.
- `isolateHistory` resets grouping on the `before`, `after` or both (`full`) side(s). `addToHistory=false` allows changes to rebase both branches, including inverse edits, effect payloads and selections, through a change description. Top events that map away propagate the mapping and snapshots to earlier events. Preserve local undo content through overlapping remote deletes, including inserted text inside a tracked change.
- Selection-only transactions store prior selections. Group rapid same-event `select` transactions only if number of ranges and empty/nonempty shape match. Deduplicate identical consecutive snapshots. Branch pruning uses slack of 20 beyond minimum, and selection snapshots are trimmed to the last 200 before appending.
- Ordinary undo/redo ignores selection-only events and returns false when read-only. Selection variants prioritize selection snapshots, then may undo/redo a document event, and their entry point accepts any read-only status for the same underlying pop routine. Popped edit/effect events dispatch changes, starting selection, effects, `filter=false`, scroll, and `undo` or `redo`. Popped snapshots dispatch `select.undo` or `select.redo`. Internal history annotation carries source branch and inverse-selection context so undo/redo updates the opposite branch.
- Inverse effects are provided by transaction-aware facet callbacks and are rebased with change mappings. History JSON stores done/undone, inverse changes, mapping, start selection and selection snapshots. Effect payloads and last event metadata are transient. The browser `beforeinput` bridge intercepts native `historyUndo`/`historyRedo`, prevents default, then dispatches through this history. [Implementation](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/src/history.ts)

## Search API and behavior

### Query model and cursors

- `SearchQuery` exposes `search`, `caseSensitive`, `literal`, `regexp`, `replace`, `valid`, `wholeWord`, `test`, `eq`, and `getCursor`. It also exposes the source members `unquoted`, `unquote` and `create`, marked internal. Defaults are false booleans and an empty replacement. Valid means a nonempty source and successful regex compilation when requested. Unquoting translates backslash-n/r/t and doubled backslash unless `literal` is enabled. Regex patterns are raw. Regex replacements use unquoting. Equality includes source, replacement, case, regex, whole-word and callback identity. It omits `literal`, which matters for panel synchronization. `getCursor` takes either editor state or a Text document and optional bounds. Passing Text creates a temporary state. It does not run the command-level validity check, so invalid regex construction can throw.
- The optional query predicate receives the original matched string, editor state and document offsets. Whole-word filtering comes first and uses the language's categorizer at main selection head. The edge rule rejects an edge when there is a word cluster both inside and outside that edge. Punctuation edges can therefore pass within adjacent words and empty regex matches pass the word test. String mode recovers adjacent document text outside the search buffer when needed. Regex mode evaluates neighboring clusters against the actual RegExp match input, so the visible boundary context can depend on cursor strategy. [Query and matching](https://code.haverbeke.berlin/codemirror/search/src/commit/d1153bef3f36e9576108f928f0bc3251ff7ba4c9/src/search.ts#L83)
- `SearchCursor(text, query, from?, to?, normalize?, test?)` exposes `value={from,to,precise}`, `done`, `next`, `nextOverlapping`, and iterator support. It applies NFKD then the optional custom transform, to the complete query and to each streamed source code point, then compares UTF-16 units. Matches can span chunks and line breaks. Source extents are UTF-16 positions even for compatibility folds and supplementary characters. Matches beginning or ending inside an expansion can be imprecise. An entire expansion is precise. `next` discards pending partials, whereas `nextOverlapping` retains them. The optional low-level filter gets bounds, current raw buffer, and its absolute offset. Filter rejection can continue scanning, and an empty query produces no string matches. [String cursor](https://code.haverbeke.berlin/codemirror/search/src/commit/d1153bef3f36e9576108f928f0bc3251ff7ba4c9/src/cursor.ts)
- `RegExpCursor(text, pattern, options?, from?, to?)` exposes `value={from,to,precise:true,match}`, `done`, `next`, and iterator support. `match` is a JavaScript `RegExpExecArray` with raw matched content, numbered captures, input/index and native named groups where available. Options are `ignoreCase` and a predicate receiving bounds and the match. Regex uses JavaScript global, multiline and supported Unicode flags, with optional ignore-case. Patterns with explicit newlines/returns, `\\s`, `\\W`, `\\D`, `\\n`, `\\r` or a negated class take a multi-line path. Otherwise it scans logical lines, retains pre-start line context and truncates the last line to the `to` bound. Multi-line matching starts with a 5,000-position line-aligned flattened window, grows it geometrically and defers matches within 10 positions of a provisional edge. Upstream caches flattened spans by Text identity. Preserve blank lines, empty documents, range clipping, anchors, code-point-safe advancement, and distinct handling of zero-width matches between the two paths. In line mode suppress an empty match at the previous returned match's end. Multiline mode retries from one unit later when a zero-width match occurs exactly at its current offset, including the initial offset. The regexp source module exports `validRegExp` and `RegExpCursorOptions` internally. The package entry point re-exports the cursor class. [Regex cursor](https://code.haverbeke.berlin/codemirror/search/src/commit/d1153bef3f36e9576108f928f0bc3251ff7ba4c9/src/regexp.ts)
- Search-next starts at the supplied end and wraps from zero. String navigation uses overlapping iteration, includes a search-length margin at wrap, and filters out a result exactly equal to the current bounds passed to it. String previous scans right-to-left in 10,000-position chunks using a pattern-length overlap and keeps the last candidate in each forward scan. Regex previous grows a reverse search window in 10,000-position steps and checks whether a match is within 10 positions of the provisional start. Regex next/previous use different wrap bounds from string mode and do not explicitly filter an equal result. Bulk matching uses non-overlapping iteration. [Directional queries](https://code.haverbeke.berlin/codemirror/search/src/commit/d1153bef3f36e9576108f928f0bc3251ff7ba4c9/src/search.ts#L219)
- String replacements are unquoted. Regex adds `$$`, `$&`, and numbered captures by choosing the longest valid nonzero numeric prefix, with any extra digits kept as literals. Unrecognized substitutions, including dollar substitutions outside that grammar, are left intact. The source directly concatenates unmatched capture slots, so JavaScript's string conversion of `undefined` is observable. [Replacement expansion](https://code.haverbeke.berlin/codemirror/search/src/commit/d1153bef3f36e9576108f928f0bc3251ff7ba4c9/src/search.ts#L326)

### Search extension, commands and keymap

| API | Contract |
| --- | --- |
| `search(config?)` | Installs search state, low-precedence decorations and theme. Config keys are `top`, `caseSensitive`, `literal`, `wholeWord`, `regexp`, `createPanel`, and `scrollToMatch`. Flags default false, with a bottom panel, default panel builder, and ordinary scroll effect. |
| `getSearchQuery`, `setSearchQuery`, `searchPanelOpen` | Getter derives a default query when state is absent. The effect changes the installed query without opening the panel. The open predicate reflects the panel constructor in state. |
| `findNext`, `findPrevious` | Require initialized, valid query or call open. Start at main selection's to/from with zero-width input bounds to the query engine. Replace selection with one result, announce match with context and 1-based line, scroll by configured effect, dispatch `select.search` and reselect the search input only if it is already active. A valid query can run with panel closed. Return false when no match. |
| `selectMatches` | Find all nonoverlapping matches before dispatch. Empty results or more than 1,000 abort without changing selection. Rebuild ranges and dispatch `select.search.matches`. |
| `selectSelectionMatches` | Require exactly one nonempty range. Find matching selected text case-sensitively with SearchCursor and preserve the original occurrence as main by start offset. The guard runs before push and checks `length > 1000`, so 1,001 results are allowed, 1,002 abort. Dispatch `select.search.matches`. |
| `selectNextOccurrence` | With any empty range, expand around every head to a word or retain a corresponding cursor. Otherwise require identical selected strings across ranges. Scan after the last range then wrap to the range ending at `max(0,last.from-1)`, skipping already-selected starts on wrap. A main selection exactly equal to its word demands full-word matches. A subword selection can match substrings. Add a match as a secondary range and scroll to its end. |
| `replaceNext` | After query-validity handling, reject read-only. Search starting at the main range start. A precise match is replaced only when the current selection exactly matches it. If different, select it. If the first result is imprecise, advance once without replacing that result. After replacing, find a subsequent result in pre-edit coordinates and map its selection through the edit. Emit replacement and match announcements when applicable, then `input.replace`. Once there is an initial match this dispatches and returns true even in some no-edit outcomes. |
| `replaceAll` | After query-validity handling, reject read-only. Compute against the original document with match cap 1,000,000,000 and apply precise matches together. Return false if no precise replacements. Announce replacement count and dispatch `input.replace.all`. |
| `openSearchPanel` | Returns true. Lazily installs the search extension when absent. Seed from main selected text up to 100 units, escaping newlines when not literal. Existing query is a fallback when the seed is empty. With a new nonempty seed, retain flags but reset replacement and predicate. If already open and main field is unfocused, apply the reseeded query only if valid, focus and select its text. If already focused, preserve query and focus. |
| `closeSearchPanel` | False if absent/closed. Returns editor focus before close if active element is inside the panel. Closing preserves query, and clears search decorations. |
| `gotoLine` | Open a focusable localized dialog seeded with current one-based line. Reselect input if already open. Accept optional sign, digits, colon+column, and trailing percent via anchored grammar with no whitespace. Blank or sign-only uses current line with column zero. Signed integer offsets are relative, signed percentages offset by fraction of document, percentages round to nearest line, and line/column clamp. Column is a zero-based UTF-16 offset. Invalid/canceled submission closes. Valid submission sets one cursor and centers its line. Submission interprets captured opening state. |

[Commands and panels](https://code.haverbeke.berlin/codemirror/search/src/commit/d1153bef3f36e9576108f928f0bc3251ff7ba4c9/src/search.ts#L363) · [Selection occurrence](https://code.haverbeke.berlin/codemirror/search/src/commit/d1153bef3f36e9576108f928f0bc3251ff7ba4c9/src/selection-match.ts#L140) · [Go to line](https://code.haverbeke.berlin/codemirror/search/src/commit/d1153bef3f36e9576108f928f0bc3251ff7ba4c9/src/goto-line.ts)

| `searchKeymap` key | Run / Shift | Scope | Explicit default prevention |
| --- | --- | --- | --- |
| Mod-f | openSearchPanel | editor and search-panel | |
| F3 | findNext / findPrevious | editor and search-panel | Yes |
| Mod-g | findNext / findPrevious | editor and search-panel | Yes |
| Escape | closeSearchPanel | editor and search-panel | |
| Mod-Shift-l | selectSelectionMatches | editor | |
| Mod-Alt-g | gotoLine | editor | |
| Mod-d | selectNextOccurrence | editor | Yes |

The built-in panel's search and replace inputs commit on change and keyup. Case/regex/word checkboxes commit on change. Panel fields mirror external `setSearchQuery` effects unless query equality suppresses an update. A panel edit constructs a fresh query from visible fields, omitting `literal` and `test`. Read-only at panel construction hides replacement controls. Buttons call next, previous, select all, replace, replace all, and close. Run `search-panel` scoped keys first, then Enter/Shift-Enter in Find and Enter in Replace. These handlers prevent default. Mount selects the search text. Custom panels provide the tagged main field and implement setting/query synchronization and keyboard behavior. Built-in panel position priority is 80. Names, labels, accessible announcements, and contextual excerpts matter on both hosts. Announcements take a roughly 30-position margin, clipped to enclosing first/last logical lines and nearby word/punctuation boundaries. [Panel and announcement source](https://code.haverbeke.berlin/codemirror/search/src/commit/d1153bef3f36e9576108f928f0bc3251ff7ba4c9/src/search.ts#L630)

### Highlighting

- Search query marks exist only with the search panel open and a valid query. Recompute on search state, document, selection or viewport changes. Merge visible parts separated by less than 500 positions. Pad string scans by unquoted query length on each side, and regex scans by 250 positions. Emit `cm-searchMatch`, plus `cm-searchMatch-selected` when any selection exactly matches the range. Keep mark coordinates in document positions. Default colors are light `#ffff0054`/`#ff6a0054` and dark `#00ffff8a`/`#ff00ff8a` for ordinary/selected marks. [Query highlight source](https://code.haverbeke.berlin/codemirror/search/src/commit/d1153bef3f36e9576108f928f0bc3251ff7ba4c9/src/search.ts#L398)
- `highlightSelectionMatches(options?)` is independent of panel state. The defaults are `highlightWordAroundCursor=false`, `minSelectionLength=1`, `maxMatches=100`, `wholeWords=false`. Combining options ORs the cursor-word switch and takes the minimum supplied min-length/limit. Require one selection. Normal length must be in the configured minimum through 200. Cursor mode uses its surrounding word. Whole-word selection mode checks both inner edge characters and exterior word boundaries, using individual UTF-16-unit slices. Iterate nonoverlapping matches within each visible range without padding. Exclude matches overlapping the explicit selection. Mark the word containing a cursor with both `cm-selectionMatch` and `cm-selectionMatch-main` rather than the ordinary class alone. If collected marks exceed the limit, remove all. Base theme uses `#99ff7780` and makes a selection-mark nested within a query search mark transparent. [Occurrence highlight source](https://code.haverbeke.berlin/codemirror/search/src/commit/d1153bef3f36e9576108f928f0bc3251ff7ba4c9/src/selection-match.ts#L6)

## Rectangular selection and crosshair

`rectangularSelection({eventFilter?})` and `crosshairCursor({key?})` are public exports of view. The rectangle starts on Alt + primary mouse down by default. A custom filter replaces that check. Hit-test to a document position without requiring a precise hit, derive its one-based line and raw offset, and count tab-expanded visual columns. At EOL estimate a virtual column by rounded absolute horizontal distance from the viewport start reference divided by default character width. A missing reference produces −1. An offset above 2,000 bypasses column counting.

For ordinary columns, use inclusive line bounds and ordered start/end columns. Convert each column using tab-aware `findColumn`. If a row is too short for the starting column, use an EOL cursor. Otherwise clamp the end to EOL. The raw-offset fallback at the pinned view commit has a different rule. If either offset exceeds 2,000 or either column is unknown, it adds `[line.from+startOff, line.to+endOff]` only for rows with `line.length <= endOff`. Capture this exact branch with a reference test before deciding how the portable rendition handles out-of-document ranges.

During an edit mid-drag, map the original anchor line start through the change, retain its virtual column, clip its raw offset, and map the saved pre-drag selection. Each event builds normalized ranges. Preserve pre-drag selection if empty, or concatenate its ranges when the host has enabled the multiple-selection gesture. View defaults to Meta on macOS and Ctrl elsewhere via the click-adds-range capability. The range style ignores the extend flag. Crosshair is independent and can use Alt, Control, Shift, or Meta. It tracks keydown, keyup and mousemove and updates editor content pointer style on a modifier-state transition. [View rectangle implementation](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/src/rectangular-selection.ts)

## OCaml specification and implementation boundaries

1. Establish one shared document-position contract. Use an abstract `Pos.t` measured in UTF-16 code units, with separate types for logical line number, visual column and pixels. Allow a native rope to store text efficiently behind that interface. Include split surrogate and combining sequences, CRLF input and per-document configured separators in differential fixtures. Model directional/undirectional selection, main identity, assoc, bidi level, goal column and selection normalization. Keep offsets across insertions, deleted spans, inverse change composition, and transaction atomicity explicit before implementing commands.
2. Return a typed command outcome carrying whether it handled the action, an optional transaction and ordered UI intents. Include distinct cases for handled without dispatch, selection-only dispatch, and edits. Use a common command runner over state, with small capabilities for visual motion, line/wrap/block geometry, viewport and scroll margins, atomic ranges, language token lookup, syntax/brackets and indentation. Keep observer events, clocks, geometry acquisition, focus and rendering outside the pure document state. Supply deterministic fake capabilities for shared tests and real capabilities in both backends.
3. Use immutable history events and opaque branch state with typed isolation and user-event values compatible with dotted strings. Inject time through transaction metadata. Parameterize inverted effects over a typed effect registry with invert and map operations. Ports must implement change composition and rebase laws before adding history convenience APIs. Replay each transaction trace and compare document, complete selection, handled flag, transaction metadata, effects and both depths. Test serialization independently of ephemeral effect payloads.
4. Represent search query mode, validation result, overlap policy and match precision explicitly. Maintain raw source/replacement alongside parsed behavior and model the identity of optional predicates independently of their function values. Share selection seeding, search panel open/closed reducer, replacement grammar, highlight span computation and go-to-line parse/resolve. Expose regex results with engine-independent captures, raw input and input-relative index, while matching JavaScript behavior. An explicit regex engine interface can use JS RegExp in Melange and a compatible implementation on native. Use pinned JavaScript traces as the gate before committing to a native engine. String matching needs NFKD plus upstream case mapping and original-position alignment, including transforms that expand or drop characters. An equivalent normalized byte string alone loses the precision used by replacement.
5. Use row-based rectangular drag state with abstract pointer and key events. Feed it the adapter's position, virtual column, multiple-selection modifier and document changes. Paint crosshair in the adapter. Classify highlight spans semantically by query/selection and primary status, then map to CSS classes or native styles. Build a shared panel view model for focus intent, action routing and state sync. Implement panel focus, read-only control visibility, accessible announcements, native undo commands, selection on mount, and viewport scroll on both hosts. Keep backend-only event quirks in adapter tests.
6. Preserve ordered binding tables and scoped fallback. Test Mod alias resolution, named vs printable Shift keys, runtime platform override and stop/prevent independently of command boolean. Platform integration should cover Mac Ctrl/Cmd variants, Linux secondary redo, Windows AltGr/layout handling, the Tab focus deadline and timing through IME. Use shared deterministic key-event fixtures and host smoke tests for focus and event cancellation. [Upstream view key dispatcher](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/src/keymap.ts)
7. Reuse the exact upstream fixtures where practical. A Node differential runner can produce a portable JSON oracle from the pinned clones. Run shared fixtures on native and Melange, then use browser/native harnesses for rendering, geometry and event integration. Preserve all publicly visible transaction metadata, selection orientation, cursors and marks in the comparison, alongside final text. Use deterministic reference geometries for wrapped/atomic behavior before native pixel tests.

### Source-derived cases to add beyond the dedicated suites

| Area | Required differential or host fixtures for parity |
| --- | --- |
| Command dispatch and text | All exported functions by target type, handled values and emitted metadata. Mixed-range collapse and extension, bidi affinity, grapheme vs backward code point, variation selectors, atomic interiors vs edges, CRLF/configured separator, indent limits 100/200, read-only branch distinctions, physical and wrapped boundaries, transpose across newline, copy selection mapping, move some blocks at document edge and multicursor delete. |
| History | 499/500-ms cutoff with fixed timestamps, touching vs adjacent-unrelated inverse ranges, dotted user-event prefix, non-typing input, composition start/update after selection, full/before/after isolation with nonhistory transactions, surviving vs mapped-away updates and invertible effects, redo reset, empty branch/serialization cases, selection variants on read-only, and native/browser undo event interception. |
| Search algorithms | Empty/invalid query, bounded string vs regex whole-word input, case and escape modes, nonword boundaries, overlapping next/previous on wrap vs bulk behavior, zero-width matches including anchors and supplementary characters, capture-prefix fallback and unset groups, ambiguous replacement syntax, both highlight window margins, long spans, query equality literal-only changes, and replace precision for full/partial folds. |
| Search command orchestration | Opening on missing/invalid query, closed-panel operations, select-vs-replace and next-match mapping after variable-length replacement, all-or-none selection caps around 1,000 and 1,001, mixed precise/imprecise replacement, read-only and no-change outcomes, reseed 100 vs 101 positions, retained/reset query fields and custom predicate identity. |
| Panel, goto and highlights | Find/Replace Enter and Shift precedence, both keyboard scopes, Escape focus return and fallthrough, query effect mirroring, custom search panel main field and scroll hook, accessible text, read-only construction, top/bottom/priority, wrap/fold viewport ranges, selection mark precedence, cap overflow and configuration combinations. Goto should cover absolute/relative/percent forms, rounding ties, empty/sign-only, invalid whitespace, cancel, out-of-range lines/columns and changed documents while open. |
| Rectangle/crosshair | Both drag directions, ragged rows and exact EOL, tabs, virtual columns beyond EOL, skipped rows/invalid fallback offsets at 2,000 vs 2,001 and absent coordinates, document edit during drag, saved multi-selection and platform-specific gesture, and modifier state transitions. |

## Upstream test inventory

Counts below distinguish statically declared test bodies from runtime instances. Parameterized comment suites instantiate 9 line-comment cases each for `//` and `#`, 8 block-comment cases each for `/*…*/` and `<!--…-->`, and one mixed-language case, totaling 35. The Web command suite declares 57 cases, two conditional on `Intl.Segmenter`. Search has no separate browser test file. The pinned view test tree has no direct references to `rectangularSelection`, `crosshairCursor`, or `rectangleFor`. Command browser tests cover shared geometry indirectly, particularly vertical motion, folding, wrapped lines, widgets, cursor affinity, direction and goal columns.

| Suite | Declared | Key fixtures and details |
| --- | ---: | --- |
| commands/test-commands | 61 | Indent more/less/auto, literal indent carry, simulated indentation (including bracket explosion and tab alignment), trailing whitespace, both delete-group directions and both move-line directions. Marker fixtures use multiple cursors and ranges with exact resulting offsets. |
| commands/test-comment | 18 (35 expanded) | Insertion/removal in toggling chains, repeated markers, mixed commented lines, blank lines with/without a cursor, full-line transforms, merged line selections, terminal line-start exclusion and mixed HTML/JavaScript language data. |
| commands/test-history | 47 | Document and selection history, grouping, bounds and isolation, collaboration/rebase and preservation, effect mapping and restoration, before/after selection, availability/depth, trimming, and round-tripping history through JSON. |
| commands/webtest-commands | 57 | Camel case/acronyms/punctuation/CJK, visual vertical movement around wrapping and decorations, selection at document limits and affinity, LTR/RTL and undirectional ranges. |
| search/test-cursor | 29 | 18 string cases and 11 regex cases. `fofofofo`/ `fofo` distinguishes [0,4), [4,8) from overlapping [0,4), [2,6), [4,8). Matching `ン` within `㌢` emits [5,6) with `precise=false`. Matching `センチ` is precise. `𝜎` occupies [0,2). Regex confirms `.*` on empty text, line boundaries, large multiline matches and end clipping. |
| search/test-query | 16 | String/regex case modes, escaped/multiple line breaks vs literal, word and punctuation edges, test callbacks with actual matched text and offsets, and continued regex matching after a word rejection. |
| search/test-selection-match | 4 | Word expansion from multiple head positions, next and wrap with current ranges, exhaustion and selected word vs subword. The source repeats one next-occurrence fixture verbatim. |

### Executed upstream suites

- Commands passed all 200 runtime cases with `npm test`, including 57 headless Chrome cases and both conditional CJK cases. The standalone package checkout required a local, unsaved installation of `@codemirror/lang-html@6.4.12`, which its mixed-language test imports but its package manifest omits.
- Search passed all 49 runtime cases with `npm test`.
- Both ran on Node v24.21.0 with npm dependencies including `@codemirror/state@6.7.6` and `@codemirror/view@6.44.2`. Commands also resolved `@codemirror/language@6.13.1` and `@codemirror/lang-javascript@6.2.5`. The passing runs verify the pinned command and search sources with these dependencies. Rectangle, search panel and other source-derived gaps above still need dedicated port fixtures.

The case-by-case index links each original fixture by source line. The names follow upstream verbatim, including source typos. Several named cases contain multiple trace steps or parameter variations.

### commands/test-commands

[Source suite](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/test-commands.ts)

**commands**


**indentMore**

- [adds indentation](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/test-commands.ts#L20)
- [indents all lines in a range](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/test-commands.ts#L23)
- [doesn't double-indent a given line](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/test-commands.ts#L26)
- [ignores lines if a range selection ends directly at their start](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/test-commands.ts#L29)

**indentLess**

- [removes indentation](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/test-commands.ts#L36)
- [removes one unit of indentation](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/test-commands.ts#L39)
- [dedents all lines in a range](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/test-commands.ts#L42)
- [takes tabs into account](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/test-commands.ts#L45)
- [can split tabs](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/test-commands.ts#L48)

**indentSelection**

- [auto-indents the current line](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/test-commands.ts#L57)
- [moves the cursor ahead of the indentation](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/test-commands.ts#L60)
- [indents blocks of lines](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/test-commands.ts#L63)
- [includes previous indentation changes in relative indentation](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/test-commands.ts#L66)

**insertNewlineKeepIndent**

- [keeps indentation](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/test-commands.ts#L75)
- [keeps zero indentation](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/test-commands.ts#L78)
- [deletes the selection](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/test-commands.ts#L81)

**insertNewlineAndIndent**

- [indents the new line](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/test-commands.ts#L90)
- [can handle multiple selections](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/test-commands.ts#L93)
- [isn't confused by text after the cursor](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/test-commands.ts#L96)
- [clears empty lines before the cursor](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/test-commands.ts#L99)
- [deletes selected text](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/test-commands.ts#L102)
- [can explode brackets](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/test-commands.ts#L105)
- [can explode in indented positions](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/test-commands.ts#L108)
- [can explode brackets with whitespace](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/test-commands.ts#L111)
- [doesn't try to explode already-exploded brackets](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/test-commands.ts#L114)
- [doesn't indent when previous line lacks indentation](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/test-commands.ts#L121)
- [indents when previous line uses two space indentation](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/test-commands.ts#L124)
- [indents when previous line uses four space indentation](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/test-commands.ts#L127)
- [indents when previous line uses tab indentation](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/test-commands.ts#L130)
- [indents when previous line uses tab indentation and short alignment](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/test-commands.ts#L133)

**deleteTrailingWhitespace**

- [deletes trailing whitespace](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/test-commands.ts#L142)
- [checks multiple lines](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/test-commands.ts#L145)
- [can handle empty lines](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/test-commands.ts#L148)

**deleteGroupForward**

- [deletes a word](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/test-commands.ts#L157)
- [deletes a word with leading space](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/test-commands.ts#L160)
- [deletes a group of punctuation](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/test-commands.ts#L163)
- [deletes a group of space](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/test-commands.ts#L166)
- [deletes a newline](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/test-commands.ts#L169)
- [stops deleting at a newline](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/test-commands.ts#L172)
- [stops deleting after a newline](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/test-commands.ts#L175)
- [deletes up to the end of the doc](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/test-commands.ts#L178)
- [does nothing at the end of the doc](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/test-commands.ts#L181)

**deleteGroupBackward**

- [deletes a word](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/test-commands.ts#L190)
- [deletes a word with trailing space](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/test-commands.ts#L193)
- [deletes a group of punctuation](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/test-commands.ts#L196)
- [deletes a group of space](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/test-commands.ts#L199)
- [deletes a newline](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/test-commands.ts#L202)
- [stops deleting at a newline](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/test-commands.ts#L205)
- [stops deleting after a newline](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/test-commands.ts#L208)
- [deletes up to the start of the doc](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/test-commands.ts#L211)

**moveLineUp**

- [can move a line up](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/test-commands.ts#L220)
- [preserves multiple cursors on a single line](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/test-commands.ts#L223)
- [moves selected blocks as one](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/test-commands.ts#L226)
- [moves blocks made of multiple ranges as one](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/test-commands.ts#L229)
- [does not include a trailing line after a range](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/test-commands.ts#L232)

**moveLineDown**

- [can move a line own](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/test-commands.ts#L241)
- [preserves multiple cursors on a single line](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/test-commands.ts#L244)
- [moves selected blocks as one](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/test-commands.ts#L247)
- [moves blocks made of multiple ranges as one](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/test-commands.ts#L250)
- [does not include a trailing line after a range](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/test-commands.ts#L253)
- [clips the selection when moving to the end of the doc](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/test-commands.ts#L256)

### commands/test-comment

[Source suite](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/test-comment.ts)

**comment**


**Line comments (tokens // and #)**

- [toggles in an empty single selection](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/test-comment.ts#L64)
- [toggles comments in a single line when the cursor is at the beginning](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/test-comment.ts#L89)
- [toggles comments in a single line selection](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/test-comment.ts#L94)
- [toggles comments in a multi-line selection](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/test-comment.ts#L100)
- [toggles comments in a multi-line multi-range selection](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/test-comment.ts#L121)
- [can handle multiple selections on one line](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/test-comment.ts#L126)
- [doesn't include lines in which a selection range ends](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/test-comment.ts#L131)
- [leaves empty lines alone](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/test-comment.ts#L136)
- [does comment empty lines with a cursor](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/test-comment.ts#L141)

**Block comments (tokens /*…*/ and <!--…-->)**

- [toggles block comment in multi-line selection](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/test-comment.ts#L158)
- [toggles block comment in multi-line multi-range selection](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/test-comment.ts#L163)
- [can toggle comments inside the selection](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/test-comment.ts#L168)
- [comments the entire line](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/test-comment.ts#L174)
- [comments multiple lines](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/test-comment.ts#L179)
- [joins selected blocks of lines](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/test-comment.ts#L184)
- [doesn't include lines that the selection stops at the start of](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/test-comment.ts#L189)
- [does include lines with cursor selection at the start](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/test-comment.ts#L193)
- [toggles line comment in multi-language doc](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/test-comment.ts#L207)

### commands/test-history

[Source suite](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/test-history.ts)

**history**

- [allows to undo a change](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/test-history.ts#L33)
- [allows to undo nearby changes in one change](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/test-history.ts#L40)
- [allows to redo a change](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/test-history.ts#L48)
- [allows to redo nearby changes in one change](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/test-history.ts#L56)
- [puts the cursor after the change on redo](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/test-history.ts#L65)
- [restores selection on undo-redo-undo](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/test-history.ts#L74)
- [tracks multiple levels of history](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/test-history.ts#L89)
- [starts a new event when newGroupDelay elapses](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/test-history.ts#L107)
- [supports a custom join predicate](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/test-history.ts#L119)
- [allows changes that aren't part of the history](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/test-history.ts#L136)
- [doesn't get confused by an undo not adding any redo item](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/test-history.ts#L145)
- [accurately maps changes through each other](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/test-history.ts#L153)
- [can handle complex editing sequences](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/test-history.ts#L164)
- [supports overlapping edits](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/test-history.ts#L180)
- [supports overlapping edits that aren't collapsed](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/test-history.ts#L192)
- [supports overlapping unsynced deletes](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/test-history.ts#L205)
- [can go back and forth through history multiple times](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/test-history.ts#L216)
- [supports non-tracked changes next to tracked changes](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/test-history.ts#L233)
- [can go back and forth through history when preserving items](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/test-history.ts#L242)
- [restores selection on undo](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/test-history.ts#L262)
- [restores the selection before the first change in an item (#46)](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/test-history.ts#L276)
- [doesn't merge document changes if there's a selection change in between](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/test-history.ts#L285)
- [rebases selection on undo](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/test-history.ts#L293)
- [supports querying for the undo and redo depth](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/test-history.ts#L304)
- [all functions gracefully handle EditorStates without history](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/test-history.ts#L320)
- [truncates history](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/test-history.ts#L328)
- [doesn't undo selection-only transactions](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/test-history.ts#L337)
- [isolates transactions when asked to](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/test-history.ts#L345)
- [can group events around a non-history transaction](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/test-history.ts#L356)
- [properly maps selections through non-history changes](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/test-history.ts#L365)
- [restores selection on redo](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/test-history.ts#L378)

**undoSelection**

- [allows to undo a change](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/test-history.ts#L390)
- [allows to undo selection-only transactions](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/test-history.ts#L397)
- [merges selection-only transactions from keyboard](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/test-history.ts#L405)
- [doesn't merge selection-only transactions from other sources](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/test-history.ts#L415)
- [doesn't merge selection-only transactions if they change the number of selections](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/test-history.ts#L429)
- [doesn't merge selection-only transactions if a selection changes empty state](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/test-history.ts#L442)
- [allows to redo a change](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/test-history.ts#L455)
- [allows to redo selection-only transactions](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/test-history.ts#L463)
- [only changes selection](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/test-history.ts#L472)
- [can undo a selection through remote changes](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/test-history.ts#L491)
- [preserves text inserted inside a change](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/test-history.ts#L504)
- [can be queried](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/test-history.ts#L512)

**effects**

- [includes inverted effects in the history](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/test-history.ts#L526)
- [can map effects](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/test-history.ts#L597)
- [can restore comments lost through deletion](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/test-history.ts#L631)

**JSON**

- [survives serialization](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/test-history.ts#L644)

### commands/webtest-commands

[Source suite](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/webtest-commands.ts)

**commands**


**cursorSubwordForward**

- [stops at first camelcase boundary](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/webtest-commands.ts#L28)
- [stops at inner camelcase boundary](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/webtest-commands.ts#L31)
- [stops at last camelcase boundary](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/webtest-commands.ts#L34)
- [treats ranges of capitals as a single word](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/webtest-commands.ts#L37)
- [stops at the end of word](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/webtest-commands.ts#L40)
- [stops before underscores](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/webtest-commands.ts#L43)
- [stops after underscores](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/webtest-commands.ts#L46)
- [stops before dashes](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/webtest-commands.ts#L49)
- [stops after dashes](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/webtest-commands.ts#L52)
- [stops on dashes at end of word](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/webtest-commands.ts#L55)
- [stops on CJK word boundaries](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/webtest-commands.ts#L59) (conditional on Intl.Segmenter)

**cursorSubwordBackward**

- [stops at camelcase boundary](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/webtest-commands.ts#L68)
- [stops at last camelcase boundary](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/webtest-commands.ts#L71)
- [treats ranges of capitals as a single word](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/webtest-commands.ts#L74)
- [stops at the end of word](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/webtest-commands.ts#L77)
- [stops before underscores](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/webtest-commands.ts#L80)
- [stops after underscores](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/webtest-commands.ts#L83)
- [stops before dashes](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/webtest-commands.ts#L86)
- [stops after dashes](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/webtest-commands.ts#L89)
- [stops on dashes at end of word](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/webtest-commands.ts#L92)
- [stops on CJK word boundaries](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/webtest-commands.ts#L96) (conditional on Intl.Segmenter)

**cursorLineDown**

- [can move to the next line](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/webtest-commands.ts#L109)
- [can move to a shorter line](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/webtest-commands.ts#L113)
- [goes to the end on last line](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/webtest-commands.ts#L117)
- [keeps a colum pos across a shorter line](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/webtest-commands.ts#L121)
- [can move in a wrapped line](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/webtest-commands.ts#L125)
- [isn't affected by folded lines](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/webtest-commands.ts#L130)
- [skips block widgets](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/webtest-commands.ts#L137)
- [skips multiple block widgets](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/webtest-commands.ts#L144)
- [skips inline widgets on their own line](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/webtest-commands.ts#L154)
- [can escape lines with padding](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/webtest-commands.ts#L170)
- [can move in a wrapped line with large line height](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/webtest-commands.ts#L177)
- [keeps assoc when moving through wrapped text](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/webtest-commands.ts#L184)

**cursorLineUp**

- [can move to the previous line](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/webtest-commands.ts#L191)
- [can move to a shorter line](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/webtest-commands.ts#L195)
- [goes to the start on first line](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/webtest-commands.ts#L199)
- [keeps a colum pos across a shorter line](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/webtest-commands.ts#L203)
- [can move in a wrapped line](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/webtest-commands.ts#L207)
- [isn't affected by folded lines](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/webtest-commands.ts#L212)
- [skips block widgets](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/webtest-commands.ts#L219)
- [skips multiple block widgets](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/webtest-commands.ts#L226)
- [can escape lines with padding](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/webtest-commands.ts#L236)

**selectLineDown**

- [selects to the next line](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/webtest-commands.ts#L245)
- [keeps the horizontal position](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/webtest-commands.ts#L249)
- [keeps a colum pos across a shorter line](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/webtest-commands.ts#L253)
- [moves to the end of doc when moving beyond the last line](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/webtest-commands.ts#L257)
- [clears goal column when hitting the end of doc](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/webtest-commands.ts#L261)
- [preserves assoc in wrapped text](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/webtest-commands.ts#L265)

**selectLineUp**

- [selects to the previous line](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/webtest-commands.ts#L272)
- [keeps the horizontal position](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/webtest-commands.ts#L276)
- [keeps a colum pos across a shorter line](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/webtest-commands.ts#L280)
- [moves to the start of doc when moving beyond the first line](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/webtest-commands.ts#L284)
- [clears goal column when hitting the start of doc](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/webtest-commands.ts#L288)

**selectCharLeft**

- [selects backwards left-to-right text](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/webtest-commands.ts#L294)
- [selects forward in right-to-left text](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/webtest-commands.ts#L298)
- [expands the start of an undirectional selection](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/webtest-commands.ts#L302)

**selectCharRight**

- [expands the end of an undirectional selection](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/webtest-commands.ts#L308)

### search/test-cursor

[Source suite](https://code.haverbeke.berlin/codemirror/search/src/commit/d1153bef3f36e9576108f928f0bc3251ff7ba4c9/test/test-cursor.ts)

**SearchCursor**

- [finds all matches in a simple string](https://code.haverbeke.berlin/codemirror/search/src/commit/d1153bef3f36e9576108f928f0bc3251ff7ba4c9/test/test-cursor.ts#L12)
- [finds only matches in the given region](https://code.haverbeke.berlin/codemirror/search/src/commit/d1153bef3f36e9576108f928f0bc3251ff7ba4c9/test/test-cursor.ts#L17)
- [can cross lines](https://code.haverbeke.berlin/codemirror/search/src/commit/d1153bef3f36e9576108f928f0bc3251ff7ba4c9/test/test-cursor.ts#L22)
- [can normalize case](https://code.haverbeke.berlin/codemirror/search/src/commit/d1153bef3f36e9576108f928f0bc3251ff7ba4c9/test/test-cursor.ts#L27)
- [doesn't get confused by expanding transforms](https://code.haverbeke.berlin/codemirror/search/src/commit/d1153bef3f36e9576108f928f0bc3251ff7ba4c9/test/test-cursor.ts#L32)
- [normalizes composed chars](https://code.haverbeke.berlin/codemirror/search/src/commit/d1153bef3f36e9576108f928f0bc3251ff7ba4c9/test/test-cursor.ts#L37)
- [can match across lines](https://code.haverbeke.berlin/codemirror/search/src/commit/d1153bef3f36e9576108f928f0bc3251ff7ba4c9/test/test-cursor.ts#L44)
- [can search an empty document](https://code.haverbeke.berlin/codemirror/search/src/commit/d1153bef3f36e9576108f928f0bc3251ff7ba4c9/test/test-cursor.ts#L49)
- [doesn't include overlapping results](https://code.haverbeke.berlin/codemirror/search/src/commit/d1153bef3f36e9576108f928f0bc3251ff7ba4c9/test/test-cursor.ts#L53)
- [includes overlapping results with nextOverlapping](https://code.haverbeke.berlin/codemirror/search/src/commit/d1153bef3f36e9576108f928f0bc3251ff7ba4c9/test/test-cursor.ts#L57)
- [will mark matched partial normalized content as imprecise](https://code.haverbeke.berlin/codemirror/search/src/commit/d1153bef3f36e9576108f928f0bc3251ff7ba4c9/test/test-cursor.ts#L64)
- [produces the correct range for astral chars that get normalized to non-astral](https://code.haverbeke.berlin/codemirror/search/src/commit/d1153bef3f36e9576108f928f0bc3251ff7ba4c9/test/test-cursor.ts#L68)
- [can handle normalizers that remove text](https://code.haverbeke.berlin/codemirror/search/src/commit/d1153bef3f36e9576108f928f0bc3251ff7ba4c9/test/test-cursor.ts#L72)
- [matches full compatibility-character expansions](https://code.haverbeke.berlin/codemirror/search/src/commit/d1153bef3f36e9576108f928f0bc3251ff7ba4c9/test/test-cursor.ts#L76)
- [matches prefixes inside compatibility-character expansions](https://code.haverbeke.berlin/codemirror/search/src/commit/d1153bef3f36e9576108f928f0bc3251ff7ba4c9/test/test-cursor.ts#L81)
- [matches suffixes inside compatibility-character expansions](https://code.haverbeke.berlin/codemirror/search/src/commit/d1153bef3f36e9576108f928f0bc3251ff7ba4c9/test/test-cursor.ts#L86)
- [matches characters completely inside compatibility-character expansions](https://code.haverbeke.berlin/codemirror/search/src/commit/d1153bef3f36e9576108f928f0bc3251ff7ba4c9/test/test-cursor.ts#L91)
- [matches across compatibility-character expansion boundaries](https://code.haverbeke.berlin/codemirror/search/src/commit/d1153bef3f36e9576108f928f0bc3251ff7ba4c9/test/test-cursor.ts#L95)

**RegExpCursor**

- [finds all matches in a simple string](https://code.haverbeke.berlin/codemirror/search/src/commit/d1153bef3f36e9576108f928f0bc3251ff7ba4c9/test/test-cursor.ts#L102)
- [matches by-line](https://code.haverbeke.berlin/codemirror/search/src/commit/d1153bef3f36e9576108f928f0bc3251ff7ba4c9/test/test-cursor.ts#L107)
- [handles empty lines](https://code.haverbeke.berlin/codemirror/search/src/commit/d1153bef3f36e9576108f928f0bc3251ff7ba4c9/test/test-cursor.ts#L112)
- [handles empty documents](https://code.haverbeke.berlin/codemirror/search/src/commit/d1153bef3f36e9576108f928f0bc3251ff7ba4c9/test/test-cursor.ts#L117)
- [properly cuts off long matches](https://code.haverbeke.berlin/codemirror/search/src/commit/d1153bef3f36e9576108f928f0bc3251ff7ba4c9/test/test-cursor.ts#L122)
- [can match case-insensitively](https://code.haverbeke.berlin/codemirror/search/src/commit/d1153bef3f36e9576108f928f0bc3251ff7ba4c9/test/test-cursor.ts#L126)
- [matches across lines](https://code.haverbeke.berlin/codemirror/search/src/commit/d1153bef3f36e9576108f928f0bc3251ff7ba4c9/test/test-cursor.ts#L130)
- [detects multi-line regexps](https://code.haverbeke.berlin/codemirror/search/src/commit/d1153bef3f36e9576108f928f0bc3251ff7ba4c9/test/test-cursor.ts#L134)
- [can match a large document](https://code.haverbeke.berlin/codemirror/search/src/commit/d1153bef3f36e9576108f928f0bc3251ff7ba4c9/test/test-cursor.ts#L141)
- [will match line starts properly in multiline mode](https://code.haverbeke.berlin/codemirror/search/src/commit/d1153bef3f36e9576108f928f0bc3251ff7ba4c9/test/test-cursor.ts#L151)
- [will match line ends properly in multiline mode](https://code.haverbeke.berlin/codemirror/search/src/commit/d1153bef3f36e9576108f928f0bc3251ff7ba4c9/test/test-cursor.ts#L155)

### search/test-query

[Source suite](https://code.haverbeke.berlin/codemirror/search/src/commit/d1153bef3f36e9576108f928f0bc3251ff7ba4c9/test/test-query.ts)

**SearchQuery**

- [can match plain strings](https://code.haverbeke.berlin/codemirror/search/src/commit/d1153bef3f36e9576108f928f0bc3251ff7ba4c9/test/test-query.ts#L18)
- [skips overlapping matches](https://code.haverbeke.berlin/codemirror/search/src/commit/d1153bef3f36e9576108f928f0bc3251ff7ba4c9/test/test-query.ts#L22)
- [can match case-insensitive strings](https://code.haverbeke.berlin/codemirror/search/src/commit/d1153bef3f36e9576108f928f0bc3251ff7ba4c9/test/test-query.ts#L26)
- [can match across lines](https://code.haverbeke.berlin/codemirror/search/src/commit/d1153bef3f36e9576108f928f0bc3251ff7ba4c9/test/test-query.ts#L30)
- [can match across multiple lines](https://code.haverbeke.berlin/codemirror/search/src/commit/d1153bef3f36e9576108f928f0bc3251ff7ba4c9/test/test-query.ts#L34)
- [can match literally](https://code.haverbeke.berlin/codemirror/search/src/commit/d1153bef3f36e9576108f928f0bc3251ff7ba4c9/test/test-query.ts#L38)
- [can match by word](https://code.haverbeke.berlin/codemirror/search/src/commit/d1153bef3f36e9576108f928f0bc3251ff7ba4c9/test/test-query.ts#L42)
- [doesn't match non-words by word](https://code.haverbeke.berlin/codemirror/search/src/commit/d1153bef3f36e9576108f928f0bc3251ff7ba4c9/test/test-query.ts#L46)
- [properly applies by-word rules at the end of the search range](https://code.haverbeke.berlin/codemirror/search/src/commit/d1153bef3f36e9576108f928f0bc3251ff7ba4c9/test/test-query.ts#L50)
- [can match regular expressions](https://code.haverbeke.berlin/codemirror/search/src/commit/d1153bef3f36e9576108f928f0bc3251ff7ba4c9/test/test-query.ts#L54)
- [can match case-insensitive regular expressions](https://code.haverbeke.berlin/codemirror/search/src/commit/d1153bef3f36e9576108f928f0bc3251ff7ba4c9/test/test-query.ts#L58)
- [can match regular expressions by word](https://code.haverbeke.berlin/codemirror/search/src/commit/d1153bef3f36e9576108f928f0bc3251ff7ba4c9/test/test-query.ts#L62)
- [can filter string matches with a test function](https://code.haverbeke.berlin/codemirror/search/src/commit/d1153bef3f36e9576108f928f0bc3251ff7ba4c9/test/test-query.ts#L66)
- [combines whole-word matches with a test function](https://code.haverbeke.berlin/codemirror/search/src/commit/d1153bef3f36e9576108f928f0bc3251ff7ba4c9/test/test-query.ts#L76)
- [can continue after whole-word regexp mismatches](https://code.haverbeke.berlin/codemirror/search/src/commit/d1153bef3f36e9576108f928f0bc3251ff7ba4c9/test/test-query.ts#L87)
- [can filter regexp matches with a test function](https://code.haverbeke.berlin/codemirror/search/src/commit/d1153bef3f36e9576108f928f0bc3251ff7ba4c9/test/test-query.ts#L91)

### search/test-selection-match

[Source suite](https://code.haverbeke.berlin/codemirror/search/src/commit/d1153bef3f36e9576108f928f0bc3251ff7ba4c9/test/test-selection-match.ts)

**selectNextOccurrence**

- [expands to the surrounding word](https://code.haverbeke.berlin/codemirror/search/src/commit/d1153bef3f36e9576108f928f0bc3251ff7ba4c9/test/test-selection-match.ts#L38)
- [selects the next occurrence](https://code.haverbeke.berlin/codemirror/search/src/commit/d1153bef3f36e9576108f928f0bc3251ff7ba4c9/test/test-selection-match.ts#L45)
- [matches full words](https://code.haverbeke.berlin/codemirror/search/src/commit/d1153bef3f36e9576108f928f0bc3251ff7ba4c9/test/test-selection-match.ts#L54)
- [matches subwords if a subword is selected](https://code.haverbeke.berlin/codemirror/search/src/commit/d1153bef3f36e9576108f928f0bc3251ff7ba4c9/test/test-selection-match.ts#L58)
