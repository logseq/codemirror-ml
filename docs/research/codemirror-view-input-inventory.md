# CodeMirror 6 view input and interaction inventory

## Baseline

This inventory covers the input and interaction behavior of `@codemirror/view`, including the state and commands contracts needed to reproduce it, the default setup that wires it together, and selected extension consumers that exercise the hooks. Geometry, decoration, and rendering are included where they affect interaction. Syntax, search algorithms, completion ranking, and generic UI extensions are separate package workstreams.

The GitHub CodeMirror repositories forward to the current Forgejo upstream. This inventory uses the canonical checkouts. The view package manifest says 6.44.2 at the selected HEAD, and that HEAD contains two commits after the published 6.44.2 source. The first hides custom iOS selection handles when the editor loses focus. The second starts or extends the Android Chrome selection-handle suppression on a selection-only flush with a matching endpoint. The published release starts this suppression from `touchcancel` and extends it on selectionchange. Choose one oracle before porting and record it in parity fixtures. The behavior below uses HEAD. [Published tag and source commit][view_release] · [Branch comparison][view_compare] · [GitHub forwarding repository](https://github.com/codemirror/view)

| Repository | Commit | Role |
| --- | --- | --- |
| [codemirror/view][view_commit] | `8a90c7f7cd110aab365568221c37a3faa12794b8` | Input, selection, mutation, geometry, composition, and browser fixtures |
| [codemirror/view release][view_release] | `139478818ccfd18b2625d3b6a7e5449087065225` | Published 6.44.2 source reference, confirmed against npm gitHead and the peeled tag |
| [codemirror/commands][cmd_commit] | `2d2511920a7201ba65e3a9d86e5bd941aef8dc25` | Standard/default bindings, movement/editing commands, and undo history |
| [codemirror/state][state_commit] | `651084c8a322b3a19b2bb3e00eee7d4a61d641af` | Selection, text, change mapping, transaction annotations and filters |
| [codemirror/basic-setup][setup_commit] | `62c0e6c5249f90cd4261624a2423bcf68ccb6b91` | Public `codemirror` basic and minimal setup order |
| [codemirror/dev][dev_commit] | `fcab058c5b4713a6d3965278589d8ec9960bca70` | Upstream cross-package test entry points |
| [codemirror/search][search_commit] | `d1153bef3f36e9576108f928f0bc3251ff7ba4c9` | Search panel scoped key handlers |
| [codemirror/autocomplete][ac_commit] | `5e4c57ab8d0bfd0a8428c6c129741f4a47faa8fc` | Completion keymap precedence and bracket input-hook consumers |
| [marijnh/w3c-keyname][keys_commit] | `5ea93b04bb62230c7de4165e3a9b5c840f05cd44` | Keyboard normalization package 2.2.8 inspected at npm gitHead. View declares `^2.2.4` |

## Event routing and extension contracts

- For a non-bubbling event, the view takes the direct route. For a bubbling event, it rejects a pre-cancelled event, an ancestry chain that never reaches the content element or crosses a fragment, and events a visible widget claims through `ignoreEvent`. Then it suppresses composition-sensitive key events and gives keydown its mandatory bookkeeping and host-quirk handling before plugin dispatch. While the view is updating or measuring, actual handler/observer execution is deferred to a promise microtask. Log extension handler/observer exceptions through the configured exception sink and continue the chain. [Event intake][v_input_route] · [Widget API][v_widget]
- Each event type has two ordered lists. All observers run before any handler and their return values are ignored. Plugin entries use resolved extension order, have the plugin instance as their receiver, and precede built-ins in the corresponding list. Handlers stop when `defaultPrevented` is observed or a handler returns true, which calls `preventDefault`. The normal content listener is passive for observer-only types and gets swapped if reconfiguration changes that. Scroll is delivered by the observer's scroll infrastructure. [Handler construction and dispatch][v_input_route] · [Public hooks][v_hooks]
- Expose `domEventHandlers` and `domEventObservers` as DOM APIs in Melange alongside typed shared hooks for normalized events. Expose the `inputHandler` chain, `clipboardInputFilter`, `clipboardOutputFilter`, `focusChangeEffect`, `mouseSelectionStyle`, `clickAddsSelectionRange`, `dragMovesSelection`, `atomicRanges`, `scrollHandler`, `scrollMargins`, and `cursorScrollMargin`. Preserve hook order, first-success semantics, and the lazy default transaction in `inputHandler`. `editable` controls the content element and host input attachment. `readOnly` is a state facet checked by editing paths and commands. These are independent inputs and the state can still be updated programmatically. [Public hooks][v_hooks] · [Atomic ranges and scroll margins][v_hooks2] · [State facets][s_facets]

## Keyboard and keymaps

1. Keydown stores code and time before plugin handling, checks for a missed composition end through `isComposing === false`, possibly hands Tab to the host, handles delayed mobile keys, and otherwise force-flushes dirty DOM before running handlers except for code 229. Built-in keydown records selection origin `select`. An Escape that reaches the built-in handler enables temporary tab focus for 2,000 ms. Tab and Shift-Tab bypass handlers during the mode. Temporary mode expires or is cleared by another non-modifier, non-Escape key. Sticky mode (explicit enable) survives Escape and temporary requests. Expose the public no-argument toggle, boolean setting, and numeric duration. [Keydown][v_input_key] · [Built-in Escape][v_paste] · [Tab focus API][v_tab]
2. Input identity starts with `w3c-keyname` and preserves separate base/shift legacy tables. It prefers `event.key`, except for `Unidentified`, Mac Cmd+Shift without Ctrl/Alt, and old IE single-character Shift. It falls back to appropriate keyCode tables, resolves old Esc/Del/directional aliases, and ultimately retains the event key or `Unidentified`. The lookup table assumes US layout and should be the fallback path for the browser compatibility profile. [Keyboard name source][keys_source]
3. Normalize modifier aliases case-insensitively, including abbreviated aliases and `Mod` (Meta on the Mac view profile including iOS, Ctrl elsewhere). Canonical modifier order is `Shift-Meta-Ctrl-Alt-key` with absent modifiers omitted. Recognize the named `Space` and literal hyphen. Unrecognized modifier names throw during map construction. Platform binding strings override generic ones when present and truthy. Missing keys are ignored. `shift` appends a separate binding by prefixing Shift to the chosen binding string. The view's Mac flag includes iOS. The `w3c-keyname` Mac fallback independently examines `navigator.platform`. [Keymap grammar and platform selection][v_key_compile] · [Browser profile][v_browser]
4. Keymap facets flatten according to extension order. The facet's DOM key event handler itself has default precedence irrespective of the individual keymap facet priority. During a key dispatch, try each distinct wrapper or command by identity once across the potential matches. A false command permits the next candidate. A successful command stops the chain. Accumulate forced-cancel flags for matched bindings even when commands fail. `stopPropagation` is applied for a successful or force-cancelled binding with that flag. `runScopeHandlers` returns handled and callers decide how to prevent default. The named editor scope is the default. A binding may opt into several space-separated scopes. `any` joins the chain at registration order and is tried through the matched binding or the scope's catch-all without rerunning the same wrapper. Pin prefix-plus-`any` ordering against the implementation. Prefix handlers return true immediately, and an already-existing prefix entry can have later `any` wrappers appended behind it. [Keymap compiler][v_key_compile] · [Matching and cancellation][v_key_run] · [Search panel integration][search_scope]
5. A character is exactly one Unicode code point other than space. Non-character matching includes Shift immediately. Character matching first uses the produced character without the Shift prefix, then eligible base/shift table names for modified character keys, or an explicit shifted match as in the source branch order. Windows Ctrl+Alt (AltGr) and plain Mac Alt (Option-produced text) skip keyCode fallback. Under the eligible fallback branch, try the base with Shift included and then the shifted table name without Shift when distinct. Preserve IDs and order for duplicate commands, particularly when more than one spelling could match. [Matching and cancellation][v_key_run]
6. Multi-stroke key sequences share one pending prefix slot at module level. The slot stores view and scope identity, plus an object-identity-guarded 4,000 ms timeout. Unrelated view/scope events do not consume it. A non-modifier event in the matching scope consumes the old prefix and is considered handled even when no continuation matches. A modifier-only event leaves it stored. A successful longer prefix sets a fresh timeout. Regular-versus-prefix collisions are checked across scopes in one built map because the prefix index is shared. [Prefix build and dispatch][v_key_compile] · [Matching and cancellation][v_key_run]
7. Port `emacsStyleKeymap`, `standardKeymap`, `defaultKeymap`, `historyKeymap` and optional `indentWithTab` as literal, ordered binding data, including platform entries, same-command Shift variants, and forced default prevention when editing commands fail at a boundary. Standard binds arrows, group/subword motion, Home/End and page motion, Enter, Mod-a, and deletion. Default prepends structural motion/selection, line movement/copy and multicursors, Escape simplification, blank lines, comments, indentation, bracket matching, and tab-focus toggle. Basic setup enables history, custom selection, multiple selections, drop cursor, rectangular selection and crosshair, then lists close-brackets, default, search, history, fold, completion and lint keymaps in that order. Minimal setup wires history, draw selection, default and history keymaps without the basic setup interaction extensions. Autocomplete contributes its own highest-precedence optional default keymap. Search-panel keydown runs the panel scope before its local Enter behavior. [Command binding tables][cmd_keys] · [History keymap][cmd_history_pop] · [Setup source][setup_src] · [Completion precedence][ac_keys] · [Search panel][search_scope]

## Mouse, touch and range selection

- Touch start records the first target touch position, time, active flag and `select.pointer` origin. Touch move refreshes the origin. Touch end and cancel clear the active flag. Mouse down flushes pending changes first and declines simulated mouse selection if a touch start was within the last 2 seconds. The first style that returns a selection strategy wins. Basic style is available for button 0 and a no-style click records pointer origin for a browser selection. [Pointer intake][v_mouse]
- The initial pointer gesture captures Shift-to-extend, multicursor eligibility and atomic range sets. Multiple selection requires the state facet and defaults to Meta-click on Mac or Ctrl-click elsewhere, with the first custom facet value taking precedence. Single click creates a cursor with hit-test affinity. Double click expands the same character category on the selected side using grapheme boundaries and state language word categorization. Triple and higher click counts use visual line/tile when available, with the logical line break included when that visual line reaches it and it exists. Old IE versions use a 400 ms and less-than-2 px click count heuristic. Selection geometry uses imprecise hit-testing where needed, including beyond text and viewport edges. [Click range construction][v_mouse] · [Character grouping and coordinate rules][v_cursor]
- A drag selection joins the anchor and current click ranges with directed anchor/head. Shift extends the original main range and takes precedence over the add-range branch. A modifier single click inside an existing range removes it when more than one range exists, with main-index adjustment. Otherwise it adds and makes the new range main. The strategy maps its starting position and selection across document edits. Atomic ranges push cursors out or expand affected range boundaries. During an existing gesture, the controller stops on lost button state, on pointer up, or after an `input.type` transaction. A custom style can request reselection about 20 ms after an update. [Gesture controller][v_gesture] · [Selection construction][v_mouse] · [Atomic range skipping][v_atomic]
- Single-clicking inside the primary selection uses the DOM selection rectangles if present and starts in a pending drag/click state. The editor waits until max-axial movement reaches 10 px to update that selection on mouse movement. A normal up from pending commits the last position. Native `dragstart` takes over and an up during an actual drag leaves browser defaults intact. Clicking from blur forces the first selection dispatch even if equal and focuses with scroll preservation. The dispatched selection is marked `select.pointer`. [Gesture controller][v_gesture] · [Mouse down focus path][v_mouse]
- Selection dragging auto-scrolls within 6 px of the clipped edges, separately for each axis. Speed magnitude is `8 + 0.7 * max(0, outside distance)`, on a 50 ms interval. Pick the nearest eligible scroll parent for each axis and use the window for any missing axis. Update the selection after scrolling when `dragging === false`. Covered panel/gutter margins participate in clipping. [Gesture scrolling][v_gesture] · [Scroll parent geometry][v_scroll_dom]
- Rectangular selection defaults to Alt plus button 0 and accepts a custom event predicate. It builds one range per covered logical line with tab-stop-aware columns, clamps short lines to cursors, supports adding existing ranges, and remaps the start line across editing. A line offset above 2,000 or an unavailable column takes the literal source's fallback branch. Preserve that branch as a separate differential case, including short lines and position validation. The crosshair extension is a modifier observer, uses Alt by default, changes content attributes and resynchronizes from mousemove modifier state. [Rectangular selection and crosshair][v_rectangle]
- Draw selection renders primary and secondary cursors/ranges according to configuration and platform. The real browser selection still tracks the primary range. iOS leaves main selection painting to the host, suppresses the draw-range primary cursor when custom handles are enabled, and renders custom endpoint handles only while focused at this pin. It keeps native selection/caret styling for focused subwidgets where configured. [Selection drawing][v_draw_sel] · [Mobile handle visibility][v_theme_handle]

## Drag and drop

- Drag start records the main range or a non-overlapping draggable widget's model range. Use the clipboard output filter pipeline on the dragged text and put it in `DataTransfer` as `Text`, with `effectAllowed = "copyMove"`. Record true native dragging in an active mouse gesture. Map the recorded source range through document changes while it is active and clear it on drag end or gesture cleanup. [Drag intake][v_drag] · [Drag range mapping][v_input_key]
- Drop returns unhandled without transfer, and consumes the event with no edit in read-only state if a transfer exists. For direct text, use `getData("Text")`, then input filters. Empty raw text is unhandled, while a non-empty payload filtered to empty consumes the event without dispatch. Hit-test the drop position imprecisely, decide move versus copy from the drop event modifiers (Mac Alt requests copy, other platforms Ctrl) or first configured predicate, and require an active source range in this view to move. A move combines deletion and insertion in one ChangeSet, including same-range and boundary drops. Focus and select the inserted range using negative/positive association mapping at the destination. Annotate `move.drop` or `input.drop`. [Drop implementation][v_drag] · [Modifier predicates][v_gesture]
- Files take precedence over text. Read concurrently as text, retain input order, omit failed reads, reject strings with adjacent bytes from `[\\x00-\\x08\\x0e-\\x1f]`, join accepted files with the current state line break on completion, then run the same input filters. File insertion uses copy semantics. This closure observes the live editor state when reads complete. Differential cases should include a document or focus change between drop and completion and test read-only reconfiguration at that point. [File drop implementation][v_drag]
- Drop cursor is an optional state field/effect and rendering plugin. Dragover hit-tests a precise position. Map it through changes, clear on real leave (including related target rules), dragend and drop, even if another handler processes the event. Recompute geometry after position, document or geometry changes, using scroller origin, offsets and scales. [Drop cursor source][v_drop_cursor]

## Clipboard, cut and paste

- Copy and cut require the cached DOM selection anchor to be contained by this editor. A parent selection spanning the editor can dispatch a bubbling copy while its anchor is outside and the editor then declines. If any modeled selection ranges are non-empty, copy those ranges in order and skip empty ranges. With all cursors empty, collect unique logical lines, with the delete range extending through any following line separator. Join copied fragments with `state.lineBreak`, then apply output filters in facet order. Empty output returns unhandled for ordinary selection. A linewise copy may still produce and record empty output. Set module-global `lastLinewiseCopy` to the filtered string for linewise copy or clear it on successful ordinary copy. A writable cut dispatches the computed range deletions with `delete.cut` and scroll request. A read-only cut still copies. [Copy and cut][v_copy] · [Host selection ownership][v_dom_util]
- Paste consumes read-only requests. A writable paste flushes the observer, prefers `text/plain` and falls back to `text/uri-list`, then applies all input filters in order before interpreting the text. The ClipboardEvent route consumes the event even for empty data. A legacy textarea route temporarily focuses an offscreen textarea, waits 50 ms and refocuses the editor. Copy similarly selects a textarea's contents and cleans it up after 50 ms. IE/legacy Edge below 15 and iOS WebKit below 604 pretend to expose clipboard APIs and take the fallback. Gecko installs document-level copy and cut listeners once to make empty-selection events fire. [Paste and clipboard fallback][v_paste] · [Native clipboard handlers][v_copy] · [Gecko workaround][v_beforeinput]
- Normalize input through `state.toText`. When pasted line count equals selection range count, map one line to each range. Otherwise insert the whole text at each range. A special linewise path applies when all ranges are empty and the normalized text string equals the module's last linewise copy. Insert above each unique destination line and advance the affected cursor by inserted length, retaining the untouched duplicate via `changeByRange`. In by-line mode each unique destination consumes one source line. Other cursor placements use the actual inserted length and backwards association. The global marker is string-based and can span editors in the same module. A configured multi-character line separator and filters can change whether the comparison succeeds. Dispatch `input.paste` and request scroll. [Paste algorithm][v_paste] · [State multi-range and separator semantics][s_ranges]
- Reuse the host clipboard for transfer only. Preserve the shared marker, clipboard filters, read-only split, and transaction annotation in the common policy. Verify clipboard changes caused by applications outside the editor, same payload in two editor instances, `CRLF`/custom separators, empty payload, duplicate destination lines, and intentionally opposed filters.

## DOM mutations and text input

1. The observer batches child-list, character-data and attribute records, including old text values. Ignore widget-owned records, mark known tiles dirty, and coalesce model bounds. Child-list ranges use relevant previous/next modeled children. Equal old/current character text is a type-over hint. Attributes cause repair without a text change. `ignore` stops observation during editor writes, resumes it and drains old records. The flush path redraws when a mutation or selection was observed but the state stayed unchanged, including read-only or intercepted edits. DOM selection can be processed with no text change. [Observer setup][v_obs_start] · [Mutation batching and repair][v_obs_flush]
2. Read the affected DOM between intact boundaries. The reader honors a tile's model-text override and break metadata, block wrappers, non-terminal BR nodes, text nodes, CR/LF or the configured separator, and selection endpoints encountered while walking. Internal line breaks use U+FFFF while diffing. It adjusts selection offsets for multicode-unit line separators. Preserve underlying model text when widgets or collapsed text would otherwise be read literally. [DOM change constructor][v_domchange] · [DOM reader][v_domreader]
3. Prefer a modeled selection replacement if content outside that selection still matches and the text changed or a type-over was seen. Otherwise find the UTF-16 common prefix and suffix and use preferred cursor position to align repeated content. A recent (100 ms) Backspace or Android shrinking edit prefers the old selection end. Chrome double line-break insertion after Enter may be reduced to one. Chrome leading wrapped space misread as newline-space is corrected. A recent (50 ms) beforeinput text payload replaces the flattened DOM inference for a selection ending on a widget-bearing later line. Mac/Android double-space-to-period is converted back to a space for the specific position and `autocorrect=off` case. [Diff and input reconciliation][v_domchange] · [Default transaction and diff implementation][v_domchange_inner]
4. `applyDOMChangeInner` first offers iOS/Android synthetic-key reinterpretations where applicable. Then it passes `from`, `to`, plain inserted text, and a memoized lazy default insert transaction to input handlers. The first one that claims the edit wins. The default transaction handles inserts displaced to an adjacent atomic boundary, propagates selection replacements to other ranges in qualifying non-composition edits, and preserves or updates the main selection when a DOM range fits within the new doc. Composition-specific secondary changes have separate guards below. Default typing uses `input.type` plus composition suffixes and requests scroll. Test custom handlers that decline, claim and dispatch their own transaction, and request the same default transaction twice. [Default insertion][v_domchange_inner] · [Public input handler contract][v_hooks]
5. An external view update can consume a pending delayed DOM read before applying its own transactions. The delayed change is eligible for later application only when the external transaction leaves doc and selection equal. In the ordinary non-delayed path the observer clears queued records, retaining dirty state for redraw. Preserve edit order when typing, programmatic transactions, and deferred key handling race. [View update integration][v_update]

## Composition and platform input

### Contenteditable composition

- Preserve two public predicates. `compositionStarted` holds from start/update when the counter is 0 or greater, whereas `composing` holds after a change increments it above 0. On start over a non-empty selection spanning visual line blocks, delete the non-empty ranges first in a separate `input` transaction if writable. Set the first-change marker. Ordinary key events are suppressed when active changes have happened; synthesized keys bypass this gate. Desktop Safari ignores the first ordinary key close to composition end (100 ms) because Enter can finalize the IME before the browser emits the keydown. [Public predicates][v_composing] · [Key suppression][v_input_key] · [Lifecycle][v_comp]
- A valid composition holds a concrete text node and its ancestry across view updates. The preservation code finds the text node from the DOM selection, including before/after-cursor cases, checks that it is single-line and matches modeled text, and maps its range through the changes. Without a fresh DOM change selection, the preservation path requires that no change touch the live composition interior and that the update set no explicit selection. Disjoint changes, decoration changes, insertion next to it, and shifts into a new line can continue without replacing the node. Assert the actual caret node and offset as well as model text. [Composition view update][v_dv_update] · [Composition node inference][v_dv_comp]
- Eligible edits near the main selection end (within 10 position units in either direction) can be mirrored to secondary selections when replacing the same text at the equivalent relative offset. Ranges touching the live composition node's modeled region, or the fallback line, are skipped. Map selections for each accepted edit and preserve direction/positions. First typed composition transaction is `input.type.compose.start`, then `input.type.compose`. The exact annotation follows the counter, first flag and pending-change timing. End records outstanding observer records, clears the first-change marker, schedules a microtask if pending outside Android Chrome, uses a frame on Android Chrome, or schedules cleanup after 50 ms when no pending records. A recently ended composition can still tag its already-pending mutation `input.type.compose`. [Default multi-cursor composition and tags][v_domchange_inner] · [Composition lifecycle][v_comp]
- `beforeinput` records recent `insertText` and `insertCompositionText` payloads, and may infer a lost composition end from `isComposing === false`. Safari attaches a no-op input listener to avoid losing a composition on Enter and schedules a 20 ms end workaround for dead-key sequences that only emit insertText. Close-brackets uses a different composition predicate on Android (`composing`) and other hosts (`compositionStarted`), plus its own read-only check. [Beforeinput][v_beforeinput] · [Safari listener][v_input_route] · [Close-brackets input hook][ac_brackets]

### EditContext

- The adapter activates only when `window.EditContext` is available, the Android predicate holds, the static override is enabled, and Chrome is at least 126 if identified as Chrome. Keep the manager alive and attach or detach `contentDOM.editContext` with `editable`. Contenteditable composition event handlers give way to its lifecycle. [Activation and reconfiguration][v_obs_start] · [Manager lifecycle][v_obs_lifecycle] · [Composition observers][v_comp]
- The manager keeps a text window around selection head, initially up to 10,000 units on each side, resets near a 500-unit internal boundary, and limits length to 30,000. Clamp the anchor to the window. Model changes wholly before it remap the interval, interior changes patch it, and boundary/oversized changes reset it. Track a pending host change, acknowledge an exactly matching transaction without writing it back, and revert if the edit is declined, filtered or mismatched. During composition, disjoint non-typing changes touching the context window can put it in drift mode. Map the editor-side base during drift, avoid disruptive context writes, and reset on end. [EditContext source][v_edit_context]
- Its `textupdate` diffs incoming text, maps selection, handles pure selection updates, optionally extends a clipped range to the anchor, and shares default insertion. A read-only model rejects changes and the context is restored. Some empty or deletion updates can infer a missing composition end. Character-bounds updates yield one rectangle per requested UTF-16 position using last usable or empty rectangle as fallback. Formatting updates turn IME underlines into decoration effects, including the old and new enum spellings. Integrate selection bounds through measurement. EditContext spellcheck `insertReplacementText` uses plain DataTransfer text and the first browser target range from beforeinput. [EditContext source][v_edit_context] · [Spellcheck beforeinput][v_beforeinput]

### Mobile and legacy ordering

| Trigger | Observable upstream rule |
| --- | --- |
| Android Chrome real Enter/Backspace keydown or beforeinput Enter/Backspace/Delete | Queue one frame, with Enter taking priority. On the frame, flush mutations first. If no change was handled, send a synthetic key only if the pending flag was forced by no recent (50 ms) edit or an already forced key. Shape-matched DOM edits may also synthesize Enter, Backspace or Delete before default insertion. This includes Gboard removing a space just before a newline. [Keydown][v_input_key] · [Delayed Android keys][v_obs_flush] · [Android mutations][v_domchange_inner] |
| Android Chrome near uneditable DOM | On deletion beforeinput, recheck visual viewport after 100 ms and cycle focus if height grew more than 10 and the editor is still focused. Selection sync also cycles focus when focus lies in an uneditable node. [Beforeinput][v_beforeinput] · [Selection writing][v_sel_write] |
| iOS virtual or physical keyboard | Let eligible real Backspace/Enter/Delete, or Ctrl plus `dthko`, proceed natively when other modifier gates permit it. Copy modifiers, stripping Shift with active autocapitalize and detected virtual keyboard. Flush a synthetic key when records are clear, with a 50 ms fallback. Treat a non-whitespace replacement before Enter as likely autocorrection and leave Enter pending. Synthetic handling cancels replacement; otherwise normal DOM diff still applies. Delay forward delete beforeinput for external-keyboard Ctrl-d ordering. [Key routing and pending keys][v_input_key] · [Beforeinput][v_beforeinput] |
| Delayed observer reads | iOS composition can delete then reinsert text, and iOS block insertion may be premature. IE11 can report deletion/selection before the DOM update and uses legacy character-data events as backup. Defer relevant callbacks to the animation frame. Old Chrome Android selection collapse during deletion can also need delay. [Observer scheduling and selection intake][v_obs_start] · [Selection intake][v_sel_read] |
| Android Chrome selection handles at HEAD | A selection-only flush with the same sorted start or end as the old main range starts/extends a 1,000 ms write-suppression timer. Contextmenu ends it. A pending selection write flushes once suppression ends. This is a browser selection repair heuristic. [Latest commit][view_commit] · [Observer flush][v_obs_flush] · [Selection writing][v_sel_write] |

## Browser selection, focus and scroll

- Keep cached anchor/head DOM points and a dirty flag. Read only from a connected editor. A document/ShadowRoot adapter finds the correct selection object. Safari ShadowRoot uses composed ranges where available or a captured beforeinput `getTargetRanges` read triggered through `execCommand("indent")`, then reconstructs direction using the prior anchor. Suppress selection changes that do not meet root focus/containment rules or come from a widget that ignores them. Immediately correct browser focus resetting the selection to content start if the focus occurred within 200 ms, touch was more than 300 ms ago, and the view is idle. [Selection intake][v_sel_read] · [Shadow DOM fallback][v_shadow] · [DOM utilities][v_dom_util]
- Model selection reads preserve cached imprecise endpoints, or the previous model endpoint when the DOM point is outside content. iOS/Chrome can present only visible content in native select-all, and the repair recognizes viewport-edge patterns and promotes to the full document. Preserve secondary ranges for selection-only composition. A wrapped caret recently placed by touch can infer side from touch Y. An unchanged selection causes no dispatch. A near-term (`<50 ms`) key or pointer origin controls the exact user event, optional scroll flag, and skipping atoms for pointer selection. [Model selection read and reconciliation][v_domchange]
- Write the primary model range when focused, on a pointer-origin update, or for an already-owned non-editable, unfocusable selection. Compare semantically equivalent DOM positions to avoid unnecessary writes. Range direction uses collapse/extend where possible with an old Range fallback and safe handling of WebKit visibility errors. Preserve cursor side, the prior imprecise DOM endpoints, Gecko bidi caret level, and Gecko behavior around uneditable nodes, including dummy text nodes where needed. Avoid disrupting widget/composition cursors. The nonfocus path restores the previous active element if a DOM Selection write stole focus. Inline positions, wrappers, hidden text, and tiles need independent round trips. [Selection write][v_sel_write] · [Equivalent DOM points][v_dom_util]
- `hasFocus` requires the content element to be the root's active element and the owner document to be focused. Safari's recent context menu time (30 s) bypasses the document-focused test. Public `focus` focuses without scrolling and refreshes the model selection under observer suppression. The host uses feature detection for `preventScroll`, falls back to the ancestor scroll stack, and uses IE `setActive` where available. A focus observer remembers its timestamp and may restore the last inner scroll offsets when the current scrollTop has reset to zero. Blur clears cached selection. A 10 ms deferred focus check dispatches focus effects only on a real transition, or triggers a view update with focus flag if there are none. A concurrent transaction can detect that transition first and schedule a separate focus transaction if there are effects. [Focus observers and effect collection][v_comp] · [View update focus flag][v_update] · [Focus/getRoot API][v_focus] · [Focus without scroll][v_focus_dom]
- Transaction scroll requests target the primary head with cursor association and configured cursor margins. Explicit `EditorView.scrollIntoView` maps and clips its range, supports nearest/start/end/center per axis and defaults to margins of 5. The last effective request in transaction/effect order wins. The target brings off-viewport content into measurement. Before default geometry, first successful `scrollHandler` can claim a target. Default scrolls the union of a range's endpoint rectangles or the cursor rect, with direction-aware horizontal positioning, clipped covered margins, transform scaling, nested scroll owners, and actual offsets after scroll clamping. A scroll snapshot restores the editor's own scroller (vertical anchor/offset and saved horizontal offset); it can be mapped through changes. [Scroll application][v_update] · [API and snapshots][v_tab] · [DOM target geometry][v_dv_scroll] · [Nested scrolling][v_scroll_dom] · [Viewport target][v_viewport]
- View updates stabilize scroll against a mapped top anchor or the bottom when pinned there. Compensation checks a more-than-one-pixel difference and computes scale before/after. For non-editor scrollers it requires editor focus or a recent wheel/touch interaction. It avoids writes during recorded iOS momentum (last 100 ms). Small visual viewports can require native scrollIntoView on the target line, then restoring horizontal scroll. The observer subscribes to scrolling ancestors and window, intersection/size changes and gap visibility. At intersecting scroll it flushes pending DOM records, requests EditContext measure if active and invokes scroll hooks and measure. [Scroll measurement][v_measure] · [Viewport anchoring][v_viewport] · [Target fallback][v_dv_scroll] · [Observer scroll callbacks][v_obs_start]
- Coordinate and motion parity depends on physical versus logical direction, wrapping and caret association, cluster boundaries and language word grouping, dynamic block/inline widgets, fold/replacement spans, bidi isolates and goal column. In the common interface, keep both precise and approximate hit tests and monotonically version geometry. Implement geometry in the chosen renderer and use comparable screen-space fixtures rather than promising identical pixel values for different fonts. [Cursor source][v_cursor] · [Coordinates tests][tv_coords] · [Direction tests][tv_direction] · [Bidi tests][tv_bidi]

## Undo, redo and selection history

- History is an extension and has no history state if unconfigured. Normal undo/redo return false with no applicable event and in read-only mode. Selection variants may traverse selection records when read-only. The source also falls back from a selection command to a document history event if no selection snapshot exists and a change event does. Preserve that actual sequence semantics in tests. `undoDepth` and `redoDepth` count change/effect events and exclude the leading selection-only sentinel. `canUndoSelection` and `canRedoSelection` check stored selections on the top event. The [history source][cmd_history] and [test suite][tc_history] are the reference for effect-only events and filtered history transactions.
- Default `newGroupDelay` is 500 ms, `minDepth` 100, and adjacency is default join predicate. Grouping checks event kind (unannotated, `input.type` descendants or `delete` descendants), time, adjacency/plugin predicate, no intervening snapshots and a preceding non-empty inverse change. `input.type.compose` has a fast path joining the previous eligible change even through a gap; `input.type.compose.start` is subject to the ordinary rule and may join adjacent preceding typing. Test adjacent/non-adjacent previous input, time boundaries, mouse selection between edits, and the last delayed composition frame. `input.paste`, `input.drop` and `move.drop` are outside the joinable event kinds. `delete.cut` is inside and may join. Selection-only grouping uses the same select event, elapsed time, same number of ranges and emptiness shape. Test explicit `isolateHistory` in each direction, branch limits (with pruning slack), history serialization, inverse effects, and both branches across `addToHistory=false` mappings. [History field and configuration][cmd_history] · [Grouping and branch pruning][cmd_history_group]
- Undo/redo dispatch with `filter: false` for document history, correct inverse effects/selection/userEvent, and scroll request. Selection history uses `select.undo` or `select.redo`. The history extension consumes browser `beforeinput` of `historyUndo` and `historyRedo` by calling preventDefault before trying the command, even when the command fails. The history keymap forces preventDefault for Mod-z, redo variants (Mod-y or Mod-Shift-z on Mac, plus Ctrl-Shift-z on Linux), Mod-u and selection redo variants (Alt-u or Mod-Shift-u on Mac). Verify document, all ranges, inverse effects, both depths, command result and host cancellation for every route. [History extension and queries][cmd_history] · [Pop and bindings][cmd_history_pop]

## OCaml ownership and type design

| Domain | Shared OCaml | Melange/DOM | Native host |
| --- | --- | --- | --- |
| Positions and selection | Abstract UTF-16 unit position type, validated changes, normalized ranges, primary index, anchor/head, association, bidi hint and goal column. Keep all model indices in the upstream unit even if internal text storage is UTF-8. | Convert DOM child slots and UTF-16 text offsets through tile/document mapping. | Convert GTK, AppKit, SDL, or other host offsets at a typed boundary. Distinguish UTF-8 bytes, scalars, graphemes, and platform text units. |
| Keys and event routing | Typed keys/modifiers, scope, binding IDs, option/precedence resolution, prefix session owner, timer tokens, handled/prevent/stop result, default command data and history. Represent native descriptors for legacy code fallback only where needed. | Read real KeyboardEvent fields, defer/flush DOM effects, prevent or stop at the original cancellable event, implement browser-specific synthetic replay. | Normalize native shortcut and text events separately, route Tab/focus traversal to host, report composed text independently of keydown. Decide Cmd/Ctrl/Option policy per native platform. |
| Mouse/touch | Gesture variant for idle, pending selection or drag, selection extension rules, atomic skipping, stable drag source, and autoscroll intent. Layout query interface returns model position, side, and visual-line identity. | Document mouse capture/listeners, native drag handshake, mobile touch and selection handle reconciliation. | Capture/release pointer via toolkit, use shaped layout hit testing and native handles/drag session where available. |
| Clipboard and drop | Filter pipeline, linewise copy marker lifecycle, distribute paste, construct grouped move/copy changes and annotations. Represent no payload separately from empty or filtered-empty payload. | ClipboardEvent/DataTransfer, hidden textarea fallback, DOM ownership, async FileReader and browser input capabilities. | Native pasteboard/MIME mapping and asynchronous file access. Feed path-independent accepted text plus pointer location into common drop policy. |
| Text edit and IME | Use typed edit proposals, last known doc revision, selection seeds and composing phase, then shared edit-to-transaction rules, with adapter-provided reconciliation facts for composition footprints. Inject clock and cancellation scheduler. | MutationObserver, DOM reader/diff inputs, contenteditable and EditContext, late/mobile heuristics, retaining composing node and native Selection. | Native preedit, commit and cancel events, surrounding text/cursor and IME candidate-window geometry. For instance AppKit marked text or SDL text editing and text input events. Map preedit and commit change timing to common history contract. |
| Focus and scroll | Focus transition tracking, focus effects, scroll request priorities, target range/affinity, anchor math, and drag scroll cadence. | Document/root focus, observer suppression, scroll parents/margins/scales, visual viewport and measured rectangles, accessibility and focus traversal. | Window/view focus notifications, native scroll and pointer APIs, layout/viewport updates and own accessibility bridge. |
| Extension and lifecycle | Use signatures/functors or small capability records for state, geometry, clock, host effects and extension registration. Type known user-event origins with a canonical string conversion and an extension path for unknown strings. Keep reversible transactions and concrete effect mapping. | Adapter constructs DOM views and dispatches ordered native event phases. Move window listeners on root changes and dispose observers, timers, frame callbacks and gestures. | Cancel captures, composition, and asynchronous completions when a view or input context is destroyed. Model host teardown and stale-event revisions explicitly. |

Use a shared `Handled`/pass decision with separate cancellation bits because command success, forced browser prevention and propagation are distinct. Model origin, hit-test precision and selection side explicitly. Keep layout and timers injectable and preserve the code point versus code unit versus grapheme boundaries. Use explicit module-/editor-scoped ownership for the two cross-editor behaviors (key prefix and last linewise copy). Make legacy browser quirks testable by profile so their timings and conditionals can be differential fixtures.

## Test inventory and verification

The test appendix enumerates checked-in named cases by source line. Full view suites are listed, including supporting rendering and geometry cases, along with the adjacent Commands and State cases and autocomplete fixture registrations. Test kind matters.

| Suite | Coverage and limits |
| --- | --- |
| [view event routing][tv_events] | Built-in and custom handlers, precedence, stop after handled, all-observers-first, dynamic reconfiguration and plugin receiver binding. Dispatches synthetic generic events in the DOM; the built-in test uses focus bookkeeping. |
| [DOM change][tv_domchange] | Edits observed in text and adjacent lines, Enter-like node changes, ambiguous Backspace, selection replacement with shared prefix/suffix, preserved node identity and collapsed/widget model text, read-only, input handlers, line separators and dirty attribute repair. Mutates the DOM directly and usually calls observer flush. |
| [Composition][tv_composition] | Empty, existing and new text nodes, both line edges, Android-style trailing newline, replacement, mark/highlighter/widget preservation, wrapping/reparenting, cancellation on overlap, disjoint edits and shifts, rapid consecutive sessions, secondary cursors and DOM span merging/expansion. Fixture explicitly disables EditContext. It dispatches CompositionEvents and mutates focused DOM while asserting DOM ancestry, caret position, composition decorations and final text. |
| [Selection sync][tv_motion] | Two cases with 18 inline checks of DOM ↔ state collapsed selection around text nodes, equivalent parent points and an empty line. Uses a focused browser and explicit flush. |
| [Coordinates][tv_coords], [direction][tv_direction], [bidi][tv_bidi] | Hit-test and bounds support for wrap, direction, non-visible text, range sides, widgets, decoration boundaries, nested spans, visual reordering and grapheme-aware caret motion. |
| [Render and scrolling][tv_draw], [decorations][tv_decor], [heightmap][tv_height] | Scroll-to-selection/range and scroll stabilization, long or non-rendered content, tile and geometry invariants, wrapping and replacement/atomic widgets. Heightmap exercises geometry bookkeeping as Node tests. |
| [View extensions][tv_extension], [hover][tv_hover] | Viewport and plugin updates, reconfiguration, tooltip pointer exit/enter; no general pointer selection simulation. |
| [Commands direct][tc_commands], [comment commands][tc_comment], [browser commands][tc_web] | Editing and motion command outcomes, composed-character deletion, multiple selection, atomic regions, selection and visual line movement across wrapping, bidi, folds, widgets, column goals and CJK where segmentation is available. These call commands directly and do not establish the keymap handler contracts. |
| [History][tc_history] | 47 source tests. Undo/redo, grouping, delays, selection shape, timestamps, truncation/depth, absence of history, mapped remote edits, effects, and serialization. Browser history beforeinput and composition-to-history traces need their own fixtures. |
| [State selection][ts_sel], [change][ts_change], [state][ts_state], [text][ts_text], [char categorizer][ts_category], [facets][ts_facet], [range sets][ts_range] | Selection and mapping primitives, normalization, transaction filters, state facets and data structures needed by input. |
| [Autocomplete browser fixtures][ta_web], [search tests][search_tests] | Completion cases drive direct TS transactions tagged as typing/deletion, async updates and commands. Search tests target search internals; the search-panel keyboard scope behavior is a source integration in this audit. |

**Executed for this inventory** — 115 tests passed from the pinned sources using esbuild aliases into the actual source trees and Mocha. These were the commands history suite (47), state change suite (40), state selection suite (4) and view heightmap suite (24). Browser suites and hardware input were source-inspected. Upstream `dev` exposes the Node route via `npm run test-node`, and package tests use `cm-runtests`. For browser baselines use the pinned dev harness and check its browser switches. At the audited dev commit, Chrome is the default and the explicit `--chrome` branch refers to `browser` instead of `browsers`. Capture exact runner/dependency versions in replay. [Dev runner][dev_runner] · [View package manifest][view_manifest]

### Additional parity fixtures

These are coverage requirements derived from the source. Existing upstream tests exercise parts of them. At this pin the view/commands test tree contains no dedicated end-to-end suites for the first six rows below.

| Area | Minimal fixture matrix |
| --- | --- |
| Key dispatch | Platform generic/override map, alias grammar, Space/hyphen/invalid modifier, Unicode produced key plus Shift, Windows AltGr and Mac Option, same command identity across fallbacks, observer/handler/keymap precedence, force-cancel, scope/focus, `any` before/after prefix, invalid cross-scope collision, modifiers during chord, expired/changing-view prefix, Escape-to-Tab, explicit sticky/temporary behavior. |
| Mouse and touch | Single/double/triple clicks including wrap/replaced visual line and newline, backward drag, Shift extension, primary-range removal and addition, atom edges, lost buttons, concurrent edits, touch→mouse suppression, rectangle with tabs, long/short lines and multiple selection, pointer autoscroll on two different ancestors and in covered margins. |
| Drag/drop | Internal move versus copy at drop-time modifiers, same-range and edge cases, other-view and external transfers, overlapping versus draggable widget source, remapping during drag, canceled and plugin-claimed drops, mixed files with failures/control bytes and delayed arrival, selection span and undo, drop-caret clearing and scaled geometry. |
| Clipboard | ClipboardEvent ownership in nested editors and ShadowRoot, linewise unique copy and cut at EOF, mixed empty/non-empty selections, multi-line distribution and default replacement, custom separator/filter order, marker equality and cross-view behavior, read-only copy/cut/paste split, missing/legacy data and URI fallback, output filtered to empty. |
| Browser selection and focus | Actual selectionchange ordering, equivalent and reversed selection, hidden/widget endpoint, touch association, viewport select-all, host/window focus outside and re-entry, shadow root/iframe reparenting, first-focus caret reset with event race, focus effects and notifications without duplicate dispatch, preserved ancestor scroll, Safari contextmenu and iOS handle visibility. |
| EditContext | Availability/version gate, offset mapping with window edge and clipped anchor, textupdate with no diff, accepted/filtered/read-only changes, edit drift and composition reset, character/selection bounds, underline decorations, spellcheck replacement and detach/dispose. |
| Mobile composition/keys | Actual iOS Safari physical/virtual Enter, Shift/backspace and autocorrect ordering, WebKit dead key, Android Gboard plus a second IME, duplicate and contradictory DOM mutations, Enter beating false backspace, selection handles during viewport drag plus after contextmenu, span preservation and multi-cursor application. Assert model and host state after each frame. |
| Scroll | Nested ancestors, RTL horizontal start/end, large target direction/affinity, scale and covered margins, snapshots after edits, last-effect wins, hidden editor, compensation during wheel/touch versus iOS momentum, visual keyboard shrinking viewport. |
| History integration | Group depths for timed typing and repeated composition, first-vs-continuation composition with explicit timestamps, composition/selection late frames, word delete/cut versus paste/drop/move, selection undo/redo and branch remapping, no-history/read-only paths and browser beforeinput cancellation when undo/redo fails. |

Run upstream and port traces against identical state input (document, selection, facets, time, modifiers, payloads). Compare each transaction's old-coordinate edits, resulting doc, all directed ranges and associations, annotations, effects, focus/pending-scroll intent, history depths and return/cancellation flags. Run DOM adapter traces in Chromium, Firefox and WebKit, including ShadowRoot and iframe. Escalate mobile event-order fixtures to real iOS Safari and Android browsers/keyboards. A test that mutates DOM and manually flushes does not establish native clipboard, drag/drop or hardware IME event sequencing. Run equivalent normalized fixtures in Melange and native, then exercise each native host's actual text-input, clipboard and focus APIs. Use first-class selectors for legacy branches if they are included in the supported compatibility matrix.

## Open oracle questions for the port specification

- Pin HEAD versus npm release explicitly. The two mobile selection differences exist at identical package version strings.
- Treat current source off-by-one/practical quirks as differential fixtures before deciding equivalence. Examples include high-offset rectangle fallback, custom-separator linewise paste comparisons, the exact transient Android suppression window, and an async drop resolving after state changes.
- Preserve user event labels and exact grouping behavior under live adapter input. Checking only final text misses changes in selection, scroll, cancellation, and history depth.
- Pin the native target/toolkit and event/offset contracts. The native presentation layer has toolkit-specific IME and clipboard lifecycles. Test the same semantic outputs through real native events.
- Desktop browser fixtures do not establish trusted events, hardware IME, OS clipboard interoperability, browser security prompts, or legacy-browser behavior. The manual/real-host matrix identifies an evidence gap, not a claimed failure.

## Appendix — test case index

Entries link to fixture definitions at the pinned revisions. Repeated names represent separate declarations in their upstream contexts. Bidi registers cases dynamically. Autocomplete uses one browser test wrapper for the separately indexed fixture registrations.

### [view/test/webtest-events.ts](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-events.ts)

- runs built-in handlers ([line 19](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-events.ts#L19))
- runs custom handlers ([line 25](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-events.ts#L25))
- runs handlers in the right order ([line 32](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-events.ts#L32))
- stops running handlers on handled events ([line 43](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-events.ts#L43))
- runs observers before handlers ([line 53](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-events.ts#L53))
- can dynamically change event handlers ([line 63](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-events.ts#L63))
- runs handlers with this bound to the plugin ([line 80](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-events.ts#L80))

### [view/test/webtest-composition.ts](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-composition.ts)

- supports composition on an empty line ([line 79](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-composition.ts#L79))
- supports composition at end of line in existing node ([line 88](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-composition.ts#L88))
- supports composition at end of line in a new node ([line 97](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-composition.ts#L97))
- supports composition at start of line in a new node ([line 105](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-composition.ts#L105))
- supports composition inside existing text ([line 116](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-composition.ts#L116))
- can deal with Android-style newline-after-composition ([line 126](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-composition.ts#L126))
- handles replacement of existing words ([line 140](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-composition.ts#L140))
- doesn't get interrupted by changes in decorations ([line 149](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-composition.ts#L149))
- works inside highlighted text ([line 157](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-composition.ts#L157))
- can handle compositions spanning multiple tokens ([line 166](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-composition.ts#L166))
- doesn't overwrite widgets next to the composition ([line 179](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-composition.ts#L179))
- works for composition in the middle of a mark ([line 190](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-composition.ts#L190))
- works when composition rewraps the middle of a mark ([line 201](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-composition.ts#L201))
- cancels composition when a change fully overlaps with it ([line 220](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-composition.ts#L220))
- cancels composition when a change partially overlaps with it ([line 228](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-composition.ts#L228))
- cancels composition when a change happens inside of it ([line 236](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-composition.ts#L236))
- doesn't cancel composition when a change happens elsewhere ([line 244](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-composition.ts#L244))
- doesn't cancel composition when the composition is moved into a new line ([line 254](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-composition.ts#L254))
- doesn't cancel composition when a line break is inserted in front of it ([line 264](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-composition.ts#L264))
- works before a block widget ([line 274](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-composition.ts#L274))
- properly handles line break insertion at end of composition ([line 283](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-composition.ts#L283))
- can handle browsers inserting new wrapper nodes around the composition ([line 291](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-composition.ts#L291))
- can handle siblings being moved into a new wrapper ([line 302](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-composition.ts#L302))
- doesn't cancel composition when a newline is added immediately in front ([line 315](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-composition.ts#L315))
- handles compositions rapidly following each other ([line 325](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-composition.ts#L325))
- applies compositions at secondary cursors ([line 348](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-composition.ts#L348))
- applies compositions at secondary cursors even when the change is before the cursor ([line 358](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-composition.ts#L358))
- doesn't try to apply multi-cursor composition in a single node ([line 368](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-composition.ts#L368))
- can handle IME merging spans ([line 377](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-composition.ts#L377))
- can handle IME extending text nodes ([line 404](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-composition.ts#L404))

### [view/test/webtest-domchange.ts](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-domchange.ts)

- notices text changes ([line 11](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-domchange.ts#L11))
- handles browser enter behavior ([line 18](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-domchange.ts#L18))
- supports deleting lines ([line 26](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-domchange.ts#L26))
- can deal with large insertions ([line 33](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-domchange.ts#L33))
- properly handles selection for ambiguous backspace ([line 42](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-domchange.ts#L42))
- notices text changes at the end of a long document ([line 52](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-domchange.ts#L52))
- handles replacing a selection with a prefix of itself ([line 59](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-domchange.ts#L59))
- handles replacing a selection with a suffix of itself ([line 67](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-domchange.ts#L67))
- handles replacing a selection with a prefix of itself and something else ([line 75](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-domchange.ts#L75))
- handles replacing a selection with a suffix of itself and something else ([line 83](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-domchange.ts#L83))
- handles replacing a selection with new content that shares a prefix and a suffix ([line 91](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-domchange.ts#L91))
- handles appending ([line 99](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-domchange.ts#L99))
- handles deleting the first line and the newline after it ([line 107](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-domchange.ts#L107))
- handles deleting a line with an empty line after it ([line 114](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-domchange.ts#L114))
- doesn't drop collapsed text ([line 121](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-domchange.ts#L121))
- preserves text nodes when edited in the middle ([line 133](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-domchange.ts#L133))
- preserves text nodes when edited at the start ([line 140](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-domchange.ts#L140))
- preserves text nodes when edited at the end ([line 147](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-domchange.ts#L147))
- doesn't insert newlines for block widgets ([line 154](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-domchange.ts#L154))
- correctly handles changes ending on a widget ([line 169](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-domchange.ts#L169))
- calls input handlers ([line 187](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-domchange.ts#L187))
- ignores dom-changes in read-only mode ([line 197](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-domchange.ts#L197))
- can handle crlf insertion ([line 205](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-domchange.ts#L205))
- works when line breaks are multiple characters ([line 215](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-domchange.ts#L215))
- doesn't insert a newline after a block widget ([line 225](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-domchange.ts#L225))
- can repair attributes on lines ([line 237](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-domchange.ts#L237))
- can repair attributes on marks ([line 247](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-domchange.ts#L247))

### [view/test/webtest-motion.ts](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-motion.ts)

- can read the DOM selection ([line 33](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-motion.ts#L33))
- syncs the DOM selection with the editor selection ([line 56](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-motion.ts#L56))

### [view/test/webtest-coords.ts](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-coords.ts)

- can find coordinates for simple text ([line 30](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-coords.ts#L30))
- can find coordinates in text scrolled into view horizontally ([line 40](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-coords.ts#L40))
- can find coordinates in decorated text ([line 49](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-coords.ts#L49))
- can find coordinates in line-wrapped text ([line 60](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-coords.ts#L60))
- returns the proper position for coordinates past the end of a wrapped line ([line 68](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-coords.ts#L68))
- can find coordinates in decorated line-wrapped text ([line 74](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-coords.ts#L74))
- can find coordinates in RTL text ([line 88](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-coords.ts#L88))
- can find coordinates in bidi text ([line 104](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-coords.ts#L104))
- can find coordinates in wrapped bidi text ([line 117](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-coords.ts#L117))
- takes coordinates before side=1 widgets ([line 138](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-coords.ts#L138))
- takes coordinates after side=-1 widgets ([line 150](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-coords.ts#L150))
- respects sides for widgets wrapped in marks ([line 162](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-coords.ts#L162))
- takes coordinates between widgets ([line 177](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-coords.ts#L177))
- takes coordinates before side=1 block widgets ([line 190](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-coords.ts#L190))
- takes coordinates after side=-1 block widgets ([line 204](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-coords.ts#L204))
- takes coordinates around non-inclusive block widgets ([line 218](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-coords.ts#L218))
- takes proper coordinates for elements on decoration boundaries ([line 226](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-coords.ts#L226))
- can find coordinates around a side=1 block widget ([line 232](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-coords.ts#L232))
- can find coordinates around a side=-1 block widget ([line 240](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-coords.ts#L240))
- can handle positions between non-uniform lines ([line 248](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-coords.ts#L248))
- can handle coordinates above small text in a non-uniform line ([line 255](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-coords.ts#L255))
- returns reasonable coords ([line 267](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-coords.ts#L267))
- returns null for non-rendered characters ([line 280](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-coords.ts#L280))
- returns proper rectangles in right-to-left text ([line 287](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-coords.ts#L287))
- doesn't include space taken up by widgets ([line 295](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-coords.ts#L295))
- returns positions for wrap points ([line 308](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-coords.ts#L308))
- works in right-to-left text ([line 323](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-coords.ts#L323))
- returns the outside of the line points out of a non-dominant span at line end/start (LTR) ([line 337](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-coords.ts#L337))
- returns the outside of the line points out of a non-dominant span at line end/start (RTL) ([line 345](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-coords.ts#L345))
- can handle nested elements with direction breaks ([line 353](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-coords.ts#L353))
- doesn't crash on non-rendered content ([line 359](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-coords.ts#L359))

### [view/test/webtest-direction.ts](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-direction.ts)

- notices the text direction ([line 7](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-direction.ts#L7))
- can compute direction per-line ([line 13](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-direction.ts#L13))

### [view/test/webtest-bidi.ts](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-bidi.ts)

- handles extending characters ([line 103](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-bidi.ts#L103))
- handles a misplaced non-joiner without going in a loop ([line 114](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-bidi.ts#L114))
- properly handles isolates in RTL ([line 163](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-bidi.ts#L163))
- properly handles isolates in LTR ([line 168](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-bidi.ts#L168))
- properly handles isolates in RTL text in LTR context ([line 173](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-bidi.ts#L173))
- handles LTR isolates in nested numerals ([line 178](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-bidi.ts#L178))
- handles RTL isolates in nested numerals ([line 183](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-bidi.ts#L183))
- works for multiple isolates ([line 188](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-bidi.ts#L188))
- handles multiple isolates in a row ([line 193](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-bidi.ts#L193))
- supports nested isolates ([line 198](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-bidi.ts#L198))
- includes isolates at the end of spans in the base direction ([line 205](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-bidi.ts#L205))
- normalizes neutrals between isolates ([line 210](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-bidi.ts#L210))
- matches brackets across isolates ([line 215](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-bidi.ts#L215))
- resolves auto isolates as a whole ([line 220](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-bidi.ts#L220))

The browser-order and visual-motion loops also register 120 generated cases (20 strings in LTR/RTL contexts with LTR/RTL forward and backward motion). See [order](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-bidi.ts#L71) and [motion](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-bidi.ts#L77).

- "codemirror" ([data line 33](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-bidi.ts#L33))
- "كودالمرآة" ([data line 34](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-bidi.ts#L34))
- "codeمرآة" ([data line 35](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-bidi.ts#L35))
- "الشفرةmirror" ([data line 36](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-bidi.ts#L36))
- "codeمرآةabc" ([data line 37](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-bidi.ts#L37))
- "كود1234المرآة" ([data line 38](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-bidi.ts#L38))
- "كودabcالمرآة" ([data line 39](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-bidi.ts#L39))
- "كو," ([data line 40](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-bidi.ts#L40))
- "code123مرآة157abc" ([data line 41](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-bidi.ts#L41))
- "  foo  " ([data line 42](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-bidi.ts#L42))
- "  مرآة  " ([data line 43](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-bidi.ts#L43))
- "ab12-34%م" ([data line 44](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-bidi.ts#L44))
- "م1234%bc" ([data line 45](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-bidi.ts#L45))
- "ر12:34ر" ([data line 46](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-bidi.ts#L46))
- "xyאהxyאהxyאהxyאהxyאהxyאהxyאה" ([data line 47](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-bidi.ts#L47))
- "ab مرآة10 cde 20مرآة!" ([data line 48](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-bidi.ts#L48))
- "(ء)و)" ([data line 49](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-bidi.ts#L49))
- "(([^ء-ي]|^)و)" ([data line 50](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-bidi.ts#L50))
- "ء(و)" ([data line 51](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-bidi.ts#L51))
- "[foo(barء)]" ([data line 52](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-bidi.ts#L52))

### [view/test/webtest-draw.ts](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-draw.ts)

- follows updates to the document ([line 35](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-draw.ts#L35))
- works in multiple lines ([line 46](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-draw.ts#L46))
- can split a line ([line 62](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-draw.ts#L62))
- redraws lazily ([line 68](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-draw.ts#L68))
- notices the doc needs to be redrawn when only inserting empty lines ([line 80](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-draw.ts#L80))
- draws BR nodes on empty lines ([line 86](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-draw.ts#L86))
- only draws visible content ([line 95](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-draw.ts#L95))
- scrolls the selection into view when asked ([line 110](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-draw.ts#L110))
- can scroll ranges into view ([line 120](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-draw.ts#L120))
- keeps a drawn area around selection ends ([line 142](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-draw.ts#L142))
- can handle replace-all like events ([line 152](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-draw.ts#L152))
- can replace across line boundaries ([line 164](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-draw.ts#L164))
- can handle deleting a line's content ([line 170](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-draw.ts#L170))
- can insert blank lines at the end of the document ([line 176](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-draw.ts#L176))
- can handle deleting the end of a line ([line 182](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-draw.ts#L182))
- correctly handles very complicated transactions ([line 189](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-draw.ts#L189))
- notices it is added to the DOM even if initially detached ([line 218](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-draw.ts#L218))
- hides parts of long lines that are horizontally out of view ([line 229](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-draw.ts#L229))
- stabilizes the scroll position in the middle ([line 245](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-draw.ts#L245))
- stabilizes the scroll position at the end ([line 253](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-draw.ts#L253))
- doesn't overcompensate scroll position for poorly estimated height ([line 261](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-draw.ts#L261))
- hides parts of long lines that are vertically out of view ([line 287](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-draw.ts#L287))
- properly attaches styles in shadow roots ([line 308](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-draw.ts#L308))
- allows editor attributes to override each other ([line 320](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-draw.ts#L320))
- updates height info when a widget changes size ([line 329](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-draw.ts#L329))
- reuses line nodes ([line 347](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-draw.ts#L347))
- splits long stretches of text into chunks ([line 359](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-draw.ts#L359))

### [view/test/webtest-draw-decoration.ts](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-draw-decoration.ts)

- renders tag names ([line 49](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-draw-decoration.ts#L49))
- renders attributes ([line 55](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-draw-decoration.ts#L55))
- updates for added decorations ([line 63](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-draw-decoration.ts#L63))
- updates for removed decorations ([line 74](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-draw-decoration.ts#L74))
- doesn't update DOM that doesn't need to change ([line 82](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-draw-decoration.ts#L82))
- nests decoration elements ([line 90](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-draw-decoration.ts#L90))
- drops entirely deleted decorations ([line 102](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-draw-decoration.ts#L102))
- doesn't merge separate decorations ([line 108](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-draw-decoration.ts#L108))
- merges joined decorations ([line 115](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-draw-decoration.ts#L115))
- properly joins decorations when partially reusing them ([line 122](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-draw-decoration.ts#L122))
- keeps identical but separate decorations separate ([line 135](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-draw-decoration.ts#L135))
- merges stacked decorations ([line 142](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-draw-decoration.ts#L142))
- keeps decorations together when deleting inside of them ([line 151](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-draw-decoration.ts#L151))
- does merge recreated decorations ([line 158](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-draw-decoration.ts#L158))
- breaks high-precedence ranges for low-precedence wrappers ([line 168](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-draw-decoration.ts#L168))
- draws outer decorations around others ([line 178](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-draw-decoration.ts#L178))
- properly updates the viewport gap when changes fall inside it ([line 189](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-draw-decoration.ts#L189))
- reuses mark nodes ([line 202](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-draw-decoration.ts#L202))
- doesn't get confused by marked sections that don't draw anything ([line 211](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-draw-decoration.ts#L211))
- properly handles random decorations and changes ([line 222](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-draw-decoration.ts#L222))
- draws widgets ([line 292](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-draw-decoration.ts#L292))
- supports editing around widgets ([line 301](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-draw-decoration.ts#L301))
- compares widgets with their eq method ([line 308](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-draw-decoration.ts#L308))
- notices replaced replacement decorations ([line 318](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-draw-decoration.ts#L318))
- allows replacements to shadow inner replacements ([line 325](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-draw-decoration.ts#L325))
- doesn't consider different widgets types equivalent ([line 333](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-draw-decoration.ts#L333))
- orders widgets by side ([line 343](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-draw-decoration.ts#L343))
- places the cursor based on side ([line 354](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-draw-decoration.ts#L354))
- preserves widgets alongside edits regardless of side ([line 367](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-draw-decoration.ts#L367))
- reuses widgets on empty lines ([line 376](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-draw-decoration.ts#L376))
- can update widgets in an empty document ([line 383](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-draw-decoration.ts#L383))
- doesn't duplicate widgets on line splitting ([line 389](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-draw-decoration.ts#L389))
- can remove widgets at the end of a line ([line 395](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-draw-decoration.ts#L395))
- can wrap widgets in marks ([line 401](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-draw-decoration.ts#L401))
- includes negative-side widgets in marks that end at their position ([line 419](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-draw-decoration.ts#L419))
- includes positive-side widgets in marks that start at their position ([line 425](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-draw-decoration.ts#L425))
- wraps widgets even when the mark starts at the same offset ([line 431](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-draw-decoration.ts#L431))
- merges text around a removed widget ([line 443](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-draw-decoration.ts#L443))
- draws buffers around widgets ([line 449](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-draw-decoration.ts#L449))
- doesn't draw unnecessary buffers between adjacent widgets ([line 454](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-draw-decoration.ts#L454))
- doesn't wrap buffers at the start of a mark in the mark ([line 460](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-draw-decoration.ts#L460))
- puts a buffer in front of widgets spanned by marks ([line 465](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-draw-decoration.ts#L465))
- reuses buffers on redraw ([line 473](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-draw-decoration.ts#L473))
- calls the destroy method on destroyed widgets ([line 481](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-draw-decoration.ts#L481))
- calls the destroy method widgets when the editor is destroyed ([line 494](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-draw-decoration.ts#L494))
- calls destroy on updated widgets ([line 504](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-draw-decoration.ts#L504))
- can show inline and block widgets next to each other after a position ([line 517](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-draw-decoration.ts#L517))
- can show inline and block widgets next to each other before a position ([line 531](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-draw-decoration.ts#L531))
- updates widgets when appropriate ([line 545](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-draw-decoration.ts#L545))
- omits replaced content ([line 566](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-draw-decoration.ts#L566))
- can replace across lines ([line 571](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-draw-decoration.ts#L571))
- draws replacement widgets ([line 577](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-draw-decoration.ts#L577))
- can handle multiple overlapping replaced ranges ([line 582](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-draw-decoration.ts#L582))
- allows splitting a replaced range ([line 588](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-draw-decoration.ts#L588))
- allows replacing a single replaced range with two adjacent ones ([line 597](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-draw-decoration.ts#L597))
- can handle changes inside replaced content ([line 607](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-draw-decoration.ts#L607))
- preserves selection endpoints inside replaced ranges ([line 613](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-draw-decoration.ts#L613))
- draws buffers around replacements ([line 627](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-draw-decoration.ts#L627))
- properly handles marks growing to include replaced ranges ([line 634](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-draw-decoration.ts#L634))
- covers block ranges at the end of a replaced range ([line 644](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-draw-decoration.ts#L644))
- raises errors for replacing decorations from plugins if they cross lines ([line 652](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-draw-decoration.ts#L652))
- doesn't get confused by replaced ranges changing length ([line 663](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-draw-decoration.ts#L663))
- adds line attributes ([line 687](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-draw-decoration.ts#L687))
- updates when line attributes are added ([line 692](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-draw-decoration.ts#L692))
- updates when line attributes are removed ([line 701](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-draw-decoration.ts#L701))
- handles line joining properly ([line 709](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-draw-decoration.ts#L709))
- handles line splitting properly ([line 715](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-draw-decoration.ts#L715))
- can handle insertion ([line 721](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-draw-decoration.ts#L721))
- draws block widgets in the right place ([line 756](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-draw-decoration.ts#L756))
- adds widgets when they appear ([line 761](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-draw-decoration.ts#L761))
- removes widgets when they vanish ([line 767](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-draw-decoration.ts#L767))
- draws block ranges ([line 774](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-draw-decoration.ts#L774))
- can add widgets at the end and start of the doc ([line 779](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-draw-decoration.ts#L779))
- can add widgets around inner lines ([line 785](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-draw-decoration.ts#L785))
- can replace an empty line with a range ([line 791](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-draw-decoration.ts#L791))
- can put a block range in the middle of a line ([line 796](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-draw-decoration.ts#L796))
- can draw a block range that partially overlaps with a collapsed range ([line 805](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-draw-decoration.ts#L805))
- doesn't redraw unchanged widgets ([line 812](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-draw-decoration.ts#L812))
- does redraw changed widgets ([line 825](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-draw-decoration.ts#L825))
- allows splitting a block widget ([line 834](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-draw-decoration.ts#L834))
- block replacements cover inline widgets but not block widgets on their sides ([line 843](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-draw-decoration.ts#L843))
- block replacements cover inline replacements at their sides ([line 853](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-draw-decoration.ts#L853))
- doesn't draw replaced lines even when decorated ([line 862](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-draw-decoration.ts#L862))
- draws lines around non-inclusive block widgets ([line 870](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-draw-decoration.ts#L870))
- raises an error when providing block widgets from plugins ([line 879](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-draw-decoration.ts#L879))
- can wrap a line ([line 917](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-draw-decoration.ts#L917))
- can wrap multiple lines ([line 922](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-draw-decoration.ts#L922))
- only takes effect at the start of a line ([line 927](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-draw-decoration.ts#L927))
- can nest wrappers ([line 932](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-draw-decoration.ts#L932))
- uses precedence to determine nesting order ([line 939](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-draw-decoration.ts#L939))
- uses rank to determine nesting order within a source ([line 947](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-draw-decoration.ts#L947))
- doesn't join individual wrappers ([line 956](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-draw-decoration.ts#L956))
- can handle changes in wrappers ([line 961](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-draw-decoration.ts#L961))
- can handle replacements at end of wrappers ([line 967](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-draw-decoration.ts#L967))
- can skip large distances correctly ([line 973](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-draw-decoration.ts#L973))
- represents wrapper padding and borders as ghost widgets ([line 981](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-draw-decoration.ts#L981))
- properly measures nested wrapper padding ([line 1003](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-draw-decoration.ts#L1003))

### [view/test/test-heightmap.ts](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/test-heightmap.ts)

- starts empty ([line 14](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/test-heightmap.ts#L14))
- grows to match the document ([line 29](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/test-heightmap.ts#L29))
- separates lines with decorations on them ([line 43](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/test-heightmap.ts#L43))
- ignores irrelevant decorations ([line 51](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/test-heightmap.ts#L51))
- drops decorations from the tree when they are deleted ([line 59](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/test-heightmap.ts#L59))
- updates the length of replaced decorations for changes ([line 67](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/test-heightmap.ts#L67))
- stores information about block widgets ([line 75](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/test-heightmap.ts#L75))
- stores information about block ranges ([line 90](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/test-heightmap.ts#L90))
- handles empty lines correctly ([line 104](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/test-heightmap.ts#L104))
- joins ranges ([line 114](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/test-heightmap.ts#L114))
- joins lines ([line 122](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/test-heightmap.ts#L122))
- materializes lines for measured heights ([line 134](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/test-heightmap.ts#L134))
- doesn't set the heightChanged flag for small within-line replacements ([line 142](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/test-heightmap.ts#L142))
- can update lines across the tree ([line 152](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/test-heightmap.ts#L152))
- balances a big tree ([line 167](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/test-heightmap.ts#L167))
- can handle inserting a line break ([line 185](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/test-heightmap.ts#L185))
- can handle insertion in the middle of a line ([line 196](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/test-heightmap.ts#L196))
- properly shrinks gaps when partially replaced ([line 206](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/test-heightmap.ts#L206))
- finds blocks in a gap ([line 216](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/test-heightmap.ts#L216))
- finds blocks in lines ([line 230](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/test-heightmap.ts#L230))
- finds widget blocks ([line 245](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/test-heightmap.ts#L245))
- finds lines in gaps ([line 272](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/test-heightmap.ts#L272))
- finds lines in lines ([line 289](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/test-heightmap.ts#L289))
- includes adjacent widgets in lines ([line 302](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/test-heightmap.ts#L302))

### [view/test/webtest-extension.ts](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-extension.ts)

- calls update when the viewport changes ([line 7](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-extension.ts#L7))
- calls update on plugins ([line 33](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-extension.ts#L33))
- allows content attributes to be changed through effects ([line 54](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-extension.ts#L54))
- allows editor attributes to be changed through effects ([line 59](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-extension.ts#L59))
- redraws the view when phrases change ([line 65](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-extension.ts#L65))
- supports plugins with arguments ([line 83](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-extension.ts#L83))

### [view/test/webtest-hover.ts](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-hover.ts)

- renders one tooltip view in container ([line 57](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-hover.ts#L57))
- renders two tooltip views in container ([line 64](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-hover.ts#L64))
- adds tooltip view if mouse moves into the range ([line 72](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-hover.ts#L72))
- removes tooltip view if mouse moves outside of the range ([line 85](https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-hover.ts#L85))

### [commands/test/test-commands.ts](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/test-commands.ts)

- adds indentation ([line 20](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/test-commands.ts#L20))
- indents all lines in a range ([line 23](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/test-commands.ts#L23))
- doesn't double-indent a given line ([line 26](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/test-commands.ts#L26))
- ignores lines if a range selection ends directly at their start ([line 29](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/test-commands.ts#L29))
- removes indentation ([line 36](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/test-commands.ts#L36))
- removes one unit of indentation ([line 39](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/test-commands.ts#L39))
- dedents all lines in a range ([line 42](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/test-commands.ts#L42))
- takes tabs into account ([line 45](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/test-commands.ts#L45))
- can split tabs ([line 48](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/test-commands.ts#L48))
- auto-indents the current line ([line 57](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/test-commands.ts#L57))
- moves the cursor ahead of the indentation ([line 60](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/test-commands.ts#L60))
- indents blocks of lines ([line 63](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/test-commands.ts#L63))
- includes previous indentation changes in relative indentation ([line 66](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/test-commands.ts#L66))
- keeps indentation ([line 75](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/test-commands.ts#L75))
- keeps zero indentation ([line 78](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/test-commands.ts#L78))
- deletes the selection ([line 81](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/test-commands.ts#L81))
- indents the new line ([line 90](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/test-commands.ts#L90))
- can handle multiple selections ([line 93](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/test-commands.ts#L93))
- isn't confused by text after the cursor ([line 96](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/test-commands.ts#L96))
- clears empty lines before the cursor ([line 99](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/test-commands.ts#L99))
- deletes selected text ([line 102](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/test-commands.ts#L102))
- can explode brackets ([line 105](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/test-commands.ts#L105))
- can explode in indented positions ([line 108](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/test-commands.ts#L108))
- can explode brackets with whitespace ([line 111](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/test-commands.ts#L111))
- doesn't try to explode already-exploded brackets ([line 114](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/test-commands.ts#L114))
- doesn't indent when previous line lacks indentation ([line 121](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/test-commands.ts#L121))
- indents when previous line uses two space indentation ([line 124](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/test-commands.ts#L124))
- indents when previous line uses four space indentation ([line 127](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/test-commands.ts#L127))
- indents when previous line uses tab indentation ([line 130](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/test-commands.ts#L130))
- indents when previous line uses tab indentation and short alignment ([line 133](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/test-commands.ts#L133))
- deletes trailing whitespace ([line 142](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/test-commands.ts#L142))
- checks multiple lines ([line 145](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/test-commands.ts#L145))
- can handle empty lines ([line 148](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/test-commands.ts#L148))
- deletes a word ([line 157](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/test-commands.ts#L157))
- deletes a word with leading space ([line 160](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/test-commands.ts#L160))
- deletes a group of punctuation ([line 163](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/test-commands.ts#L163))
- deletes a group of space ([line 166](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/test-commands.ts#L166))
- deletes a newline ([line 169](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/test-commands.ts#L169))
- stops deleting at a newline ([line 172](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/test-commands.ts#L172))
- stops deleting after a newline ([line 175](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/test-commands.ts#L175))
- deletes up to the end of the doc ([line 178](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/test-commands.ts#L178))
- does nothing at the end of the doc ([line 181](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/test-commands.ts#L181))
- deletes a word ([line 190](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/test-commands.ts#L190))
- deletes a word with trailing space ([line 193](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/test-commands.ts#L193))
- deletes a group of punctuation ([line 196](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/test-commands.ts#L196))
- deletes a group of space ([line 199](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/test-commands.ts#L199))
- deletes a newline ([line 202](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/test-commands.ts#L202))
- stops deleting at a newline ([line 205](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/test-commands.ts#L205))
- stops deleting after a newline ([line 208](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/test-commands.ts#L208))
- deletes up to the start of the doc ([line 211](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/test-commands.ts#L211))
- can move a line up ([line 220](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/test-commands.ts#L220))
- preserves multiple cursors on a single line ([line 223](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/test-commands.ts#L223))
- moves selected blocks as one ([line 226](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/test-commands.ts#L226))
- moves blocks made of multiple ranges as one ([line 229](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/test-commands.ts#L229))
- does not include a trailing line after a range ([line 232](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/test-commands.ts#L232))
- can move a line own ([line 241](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/test-commands.ts#L241))
- preserves multiple cursors on a single line ([line 244](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/test-commands.ts#L244))
- moves selected blocks as one ([line 247](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/test-commands.ts#L247))
- moves blocks made of multiple ranges as one ([line 250](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/test-commands.ts#L250))
- does not include a trailing line after a range ([line 253](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/test-commands.ts#L253))
- clips the selection when moving to the end of the doc ([line 256](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/test-commands.ts#L256))

### [commands/test/test-comment.ts](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/test-comment.ts)

- toggles in an empty single selection ([line 64](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/test-comment.ts#L64))
- toggles comments in a single line when the cursor is at the beginning ([line 89](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/test-comment.ts#L89))
- toggles comments in a single line selection ([line 94](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/test-comment.ts#L94))
- toggles comments in a multi-line selection ([line 100](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/test-comment.ts#L100))
- toggles comments in a multi-line multi-range selection ([line 121](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/test-comment.ts#L121))
- can handle multiple selections on one line ([line 126](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/test-comment.ts#L126))
- doesn't include lines in which a selection range ends ([line 131](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/test-comment.ts#L131))
- leaves empty lines alone ([line 136](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/test-comment.ts#L136))
- does comment empty lines with a cursor ([line 141](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/test-comment.ts#L141))
- toggles block comment in multi-line selection ([line 158](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/test-comment.ts#L158))
- toggles block comment in multi-line multi-range selection ([line 163](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/test-comment.ts#L163))
- can toggle comments inside the selection ([line 168](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/test-comment.ts#L168))
- comments the entire line ([line 174](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/test-comment.ts#L174))
- comments multiple lines ([line 179](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/test-comment.ts#L179))
- joins selected blocks of lines ([line 184](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/test-comment.ts#L184))
- doesn't include lines that the selection stops at the start of ([line 189](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/test-comment.ts#L189))
- does include lines with cursor selection at the start ([line 193](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/test-comment.ts#L193))
- toggles line comment in multi-language doc ([line 207](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/test-comment.ts#L207))

### [commands/test/webtest-commands.ts](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/webtest-commands.ts)

- stops at first camelcase boundary ([line 28](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/webtest-commands.ts#L28))
- stops at inner camelcase boundary ([line 31](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/webtest-commands.ts#L31))
- stops at last camelcase boundary ([line 34](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/webtest-commands.ts#L34))
- treats ranges of capitals as a single word ([line 37](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/webtest-commands.ts#L37))
- stops at the end of word ([line 40](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/webtest-commands.ts#L40))
- stops before underscores ([line 43](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/webtest-commands.ts#L43))
- stops after underscores ([line 46](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/webtest-commands.ts#L46))
- stops before dashes ([line 49](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/webtest-commands.ts#L49))
- stops after dashes ([line 52](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/webtest-commands.ts#L52))
- stops on dashes at end of word ([line 55](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/webtest-commands.ts#L55))
- stops on CJK word boundaries ([line 59](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/webtest-commands.ts#L59))
- stops at camelcase boundary ([line 68](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/webtest-commands.ts#L68))
- stops at last camelcase boundary ([line 71](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/webtest-commands.ts#L71))
- treats ranges of capitals as a single word ([line 74](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/webtest-commands.ts#L74))
- stops at the end of word ([line 77](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/webtest-commands.ts#L77))
- stops before underscores ([line 80](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/webtest-commands.ts#L80))
- stops after underscores ([line 83](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/webtest-commands.ts#L83))
- stops before dashes ([line 86](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/webtest-commands.ts#L86))
- stops after dashes ([line 89](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/webtest-commands.ts#L89))
- stops on dashes at end of word ([line 92](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/webtest-commands.ts#L92))
- stops on CJK word boundaries ([line 96](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/webtest-commands.ts#L96))
- can move to the next line ([line 109](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/webtest-commands.ts#L109))
- can move to a shorter line ([line 113](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/webtest-commands.ts#L113))
- goes to the end on last line ([line 117](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/webtest-commands.ts#L117))
- keeps a colum pos across a shorter line ([line 121](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/webtest-commands.ts#L121))
- can move in a wrapped line ([line 125](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/webtest-commands.ts#L125))
- isn't affected by folded lines ([line 130](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/webtest-commands.ts#L130))
- skips block widgets ([line 137](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/webtest-commands.ts#L137))
- skips multiple block widgets ([line 144](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/webtest-commands.ts#L144))
- skips inline widgets on their own line ([line 154](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/webtest-commands.ts#L154))
- can escape lines with padding ([line 170](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/webtest-commands.ts#L170))
- can move in a wrapped line with large line height ([line 177](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/webtest-commands.ts#L177))
- keeps assoc when moving through wrapped text ([line 184](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/webtest-commands.ts#L184))
- can move to the previous line ([line 191](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/webtest-commands.ts#L191))
- can move to a shorter line ([line 195](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/webtest-commands.ts#L195))
- goes to the start on first line ([line 199](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/webtest-commands.ts#L199))
- keeps a colum pos across a shorter line ([line 203](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/webtest-commands.ts#L203))
- can move in a wrapped line ([line 207](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/webtest-commands.ts#L207))
- isn't affected by folded lines ([line 212](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/webtest-commands.ts#L212))
- skips block widgets ([line 219](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/webtest-commands.ts#L219))
- skips multiple block widgets ([line 226](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/webtest-commands.ts#L226))
- can escape lines with padding ([line 236](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/webtest-commands.ts#L236))
- selects to the next line ([line 245](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/webtest-commands.ts#L245))
- keeps the horizontal position ([line 249](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/webtest-commands.ts#L249))
- keeps a colum pos across a shorter line ([line 253](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/webtest-commands.ts#L253))
- moves to the end of doc when moving beyond the last line ([line 257](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/webtest-commands.ts#L257))
- clears goal column when hitting the end of doc ([line 261](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/webtest-commands.ts#L261))
- preserves assoc in wrapped text ([line 265](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/webtest-commands.ts#L265))
- selects to the previous line ([line 272](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/webtest-commands.ts#L272))
- keeps the horizontal position ([line 276](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/webtest-commands.ts#L276))
- keeps a colum pos across a shorter line ([line 280](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/webtest-commands.ts#L280))
- moves to the start of doc when moving beyond the first line ([line 284](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/webtest-commands.ts#L284))
- clears goal column when hitting the start of doc ([line 288](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/webtest-commands.ts#L288))
- selects backwards left-to-right text ([line 294](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/webtest-commands.ts#L294))
- selects forward in right-to-left text ([line 298](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/webtest-commands.ts#L298))
- expands the start of an undirectional selection ([line 302](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/webtest-commands.ts#L302))
- expands the end of an undirectional selection ([line 308](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/webtest-commands.ts#L308))

### [commands/test/test-history.ts](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/test-history.ts)

- allows to undo a change ([line 33](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/test-history.ts#L33))
- allows to undo nearby changes in one change ([line 40](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/test-history.ts#L40))
- allows to redo a change ([line 48](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/test-history.ts#L48))
- allows to redo nearby changes in one change ([line 56](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/test-history.ts#L56))
- puts the cursor after the change on redo ([line 65](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/test-history.ts#L65))
- restores selection on undo-redo-undo ([line 74](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/test-history.ts#L74))
- tracks multiple levels of history ([line 89](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/test-history.ts#L89))
- starts a new event when newGroupDelay elapses ([line 107](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/test-history.ts#L107))
- supports a custom join predicate ([line 119](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/test-history.ts#L119))
- allows changes that aren't part of the history ([line 136](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/test-history.ts#L136))
- doesn't get confused by an undo not adding any redo item ([line 145](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/test-history.ts#L145))
- accurately maps changes through each other ([line 153](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/test-history.ts#L153))
- can handle complex editing sequences ([line 164](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/test-history.ts#L164))
- supports overlapping edits ([line 180](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/test-history.ts#L180))
- supports overlapping edits that aren't collapsed ([line 192](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/test-history.ts#L192))
- supports overlapping unsynced deletes ([line 205](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/test-history.ts#L205))
- can go back and forth through history multiple times ([line 216](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/test-history.ts#L216))
- supports non-tracked changes next to tracked changes ([line 233](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/test-history.ts#L233))
- can go back and forth through history when preserving items ([line 242](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/test-history.ts#L242))
- restores selection on undo ([line 262](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/test-history.ts#L262))
- restores the selection before the first change in an item (#46) ([line 276](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/test-history.ts#L276))
- doesn't merge document changes if there's a selection change in between ([line 285](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/test-history.ts#L285))
- rebases selection on undo ([line 293](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/test-history.ts#L293))
- supports querying for the undo and redo depth ([line 304](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/test-history.ts#L304))
- all functions gracefully handle EditorStates without history ([line 320](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/test-history.ts#L320))
- truncates history ([line 328](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/test-history.ts#L328))
- doesn't undo selection-only transactions ([line 337](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/test-history.ts#L337))
- isolates transactions when asked to ([line 345](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/test-history.ts#L345))
- can group events around a non-history transaction ([line 356](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/test-history.ts#L356))
- properly maps selections through non-history changes ([line 365](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/test-history.ts#L365))
- restores selection on redo ([line 378](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/test-history.ts#L378))
- allows to undo a change ([line 390](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/test-history.ts#L390))
- allows to undo selection-only transactions ([line 397](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/test-history.ts#L397))
- merges selection-only transactions from keyboard ([line 405](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/test-history.ts#L405))
- doesn't merge selection-only transactions from other sources ([line 415](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/test-history.ts#L415))
- doesn't merge selection-only transactions if they change the number of selections ([line 429](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/test-history.ts#L429))
- doesn't merge selection-only transactions if a selection changes empty state ([line 442](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/test-history.ts#L442))
- allows to redo a change ([line 455](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/test-history.ts#L455))
- allows to redo selection-only transactions ([line 463](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/test-history.ts#L463))
- only changes selection ([line 472](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/test-history.ts#L472))
- can undo a selection through remote changes ([line 491](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/test-history.ts#L491))
- preserves text inserted inside a change ([line 504](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/test-history.ts#L504))
- can be queried ([line 512](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/test-history.ts#L512))
- includes inverted effects in the history ([line 526](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/test-history.ts#L526))
- can map effects ([line 597](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/test-history.ts#L597))
- can restore comments lost through deletion ([line 631](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/test-history.ts#L631))
- survives serialization ([line 644](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/test-history.ts#L644))

### [state/test/test-selection.ts](https://code.haverbeke.berlin/codemirror/state/src/commit/651084c8a322b3a19b2bb3e00eee7d4a61d641af/test/test-selection.ts)

- stores ranges with a primary range ([line 5](https://code.haverbeke.berlin/codemirror/state/src/commit/651084c8a322b3a19b2bb3e00eee7d4a61d641af/test/test-selection.ts#L5))
- merges and sorts ranges when normalizing ([line 14](https://code.haverbeke.berlin/codemirror/state/src/commit/651084c8a322b3a19b2bb3e00eee7d4a61d641af/test/test-selection.ts#L14))
- merges adjacent point ranges when normalizing ([line 28](https://code.haverbeke.berlin/codemirror/state/src/commit/651084c8a322b3a19b2bb3e00eee7d4a61d641af/test/test-selection.ts#L28))
- preserves the direction of the last range when merging ranges ([line 39](https://code.haverbeke.berlin/codemirror/state/src/commit/651084c8a322b3a19b2bb3e00eee7d4a61d641af/test/test-selection.ts#L39))

### [state/test/test-change.ts](https://code.haverbeke.berlin/codemirror/state/src/commit/651084c8a322b3a19b2bb3e00eee7d4a61d641af/test/test-change.ts)

- can compose unrelated changes ([line 39](https://code.haverbeke.berlin/codemirror/state/src/commit/651084c8a322b3a19b2bb3e00eee7d4a61d641af/test/test-change.ts#L39))
- cancels insertions with deletions ([line 42](https://code.haverbeke.berlin/codemirror/state/src/commit/651084c8a322b3a19b2bb3e00eee7d4a61d641af/test/test-change.ts#L42))
- joins adjacent insertions ([line 45](https://code.haverbeke.berlin/codemirror/state/src/commit/651084c8a322b3a19b2bb3e00eee7d4a61d641af/test/test-change.ts#L45))
- joins adjacent deletions ([line 48](https://code.haverbeke.berlin/codemirror/state/src/commit/651084c8a322b3a19b2bb3e00eee7d4a61d641af/test/test-change.ts#L48))
- allows a delete to shadow multiple operations ([line 51](https://code.haverbeke.berlin/codemirror/state/src/commit/651084c8a322b3a19b2bb3e00eee7d4a61d641af/test/test-change.ts#L51))
- can handle empty sets ([line 54](https://code.haverbeke.berlin/codemirror/state/src/commit/651084c8a322b3a19b2bb3e00eee7d4a61d641af/test/test-change.ts#L54))
- can join multiple replaces ([line 57](https://code.haverbeke.berlin/codemirror/state/src/commit/651084c8a322b3a19b2bb3e00eee7d4a61d641af/test/test-change.ts#L57))
- throws for inconsistent lengths ([line 63](https://code.haverbeke.berlin/codemirror/state/src/commit/651084c8a322b3a19b2bb3e00eee7d4a61d641af/test/test-change.ts#L63))
- can map over an insertion ([line 78](https://code.haverbeke.berlin/codemirror/state/src/commit/651084c8a322b3a19b2bb3e00eee7d4a61d641af/test/test-change.ts#L78))
- can map over a deletion ([line 81](https://code.haverbeke.berlin/codemirror/state/src/commit/651084c8a322b3a19b2bb3e00eee7d4a61d641af/test/test-change.ts#L81))
- orders insertions ([line 84](https://code.haverbeke.berlin/codemirror/state/src/commit/651084c8a322b3a19b2bb3e00eee7d4a61d641af/test/test-change.ts#L84))
- can map a deletion over an overlapping replace ([line 89](https://code.haverbeke.berlin/codemirror/state/src/commit/651084c8a322b3a19b2bb3e00eee7d4a61d641af/test/test-change.ts#L89))
- can handle changes after ([line 94](https://code.haverbeke.berlin/codemirror/state/src/commit/651084c8a322b3a19b2bb3e00eee7d4a61d641af/test/test-change.ts#L94))
- joins deletions ([line 97](https://code.haverbeke.berlin/codemirror/state/src/commit/651084c8a322b3a19b2bb3e00eee7d4a61d641af/test/test-change.ts#L97))
- keeps insertions in deletions ([line 100](https://code.haverbeke.berlin/codemirror/state/src/commit/651084c8a322b3a19b2bb3e00eee7d4a61d641af/test/test-change.ts#L100))
- keeps replacements ([line 105](https://code.haverbeke.berlin/codemirror/state/src/commit/651084c8a322b3a19b2bb3e00eee7d4a61d641af/test/test-change.ts#L105))
- doesn't join replacements ([line 113](https://code.haverbeke.berlin/codemirror/state/src/commit/651084c8a322b3a19b2bb3e00eee7d4a61d641af/test/test-change.ts#L113))
- drops duplicate deletion ([line 117](https://code.haverbeke.berlin/codemirror/state/src/commit/651084c8a322b3a19b2bb3e00eee7d4a61d641af/test/test-change.ts#L117))
- handles overlapping replaces ([line 122](https://code.haverbeke.berlin/codemirror/state/src/commit/651084c8a322b3a19b2bb3e00eee7d4a61d641af/test/test-change.ts#L122))
- maps through an insertion ([line 142](https://code.haverbeke.berlin/codemirror/state/src/commit/651084c8a322b3a19b2bb3e00eee7d4a61d641af/test/test-change.ts#L142))
- maps through deletion ([line 145](https://code.haverbeke.berlin/codemirror/state/src/commit/651084c8a322b3a19b2bb3e00eee7d4a61d641af/test/test-change.ts#L145))
- maps through multiple insertions ([line 153](https://code.haverbeke.berlin/codemirror/state/src/commit/651084c8a322b3a19b2bb3e00eee7d4a61d641af/test/test-change.ts#L153))
- maps through multiple deletions ([line 157](https://code.haverbeke.berlin/codemirror/state/src/commit/651084c8a322b3a19b2bb3e00eee7d4a61d641af/test/test-change.ts#L157))
- maps through mixed edits ([line 161](https://code.haverbeke.berlin/codemirror/state/src/commit/651084c8a322b3a19b2bb3e00eee7d4a61d641af/test/test-change.ts#L161))
- stays on its own side of replacements ([line 165](https://code.haverbeke.berlin/codemirror/state/src/commit/651084c8a322b3a19b2bb3e00eee7d4a61d641af/test/test-change.ts#L165))
- maps through insertions around replacements ([line 171](https://code.haverbeke.berlin/codemirror/state/src/commit/651084c8a322b3a19b2bb3e00eee7d4a61d641af/test/test-change.ts#L171))
- stays in between replacements ([line 177](https://code.haverbeke.berlin/codemirror/state/src/commit/651084c8a322b3a19b2bb3e00eee7d4a61d641af/test/test-change.ts#L177))
- can create change sets ([line 183](https://code.haverbeke.berlin/codemirror/state/src/commit/651084c8a322b3a19b2bb3e00eee7d4a61d641af/test/test-change.ts#L183))
- can apply change sets ([line 195](https://code.haverbeke.berlin/codemirror/state/src/commit/651084c8a322b3a19b2bb3e00eee7d4a61d641af/test/test-change.ts#L195))
- can apply composed sets ([line 201](https://code.haverbeke.berlin/codemirror/state/src/commit/651084c8a322b3a19b2bb3e00eee7d4a61d641af/test/test-change.ts#L201))
- can clip inserted strings on compose ([line 210](https://code.haverbeke.berlin/codemirror/state/src/commit/651084c8a322b3a19b2bb3e00eee7d4a61d641af/test/test-change.ts#L210))
- can apply mapped sets ([line 216](https://code.haverbeke.berlin/codemirror/state/src/commit/651084c8a322b3a19b2bb3e00eee7d4a61d641af/test/test-change.ts#L216))
- can apply inverted sets ([line 222](https://code.haverbeke.berlin/codemirror/state/src/commit/651084c8a322b3a19b2bb3e00eee7d4a61d641af/test/test-change.ts#L222))
- can be iterated ([line 227](https://code.haverbeke.berlin/codemirror/state/src/commit/651084c8a322b3a19b2bb3e00eee7d4a61d641af/test/test-change.ts#L227))
- mapping before produces the same result as mapping the other after ([line 239](https://code.haverbeke.berlin/codemirror/state/src/commit/651084c8a322b3a19b2bb3e00eee7d4a61d641af/test/test-change.ts#L239))
- mapping still converges when mapping through multiple changes ([line 256](https://code.haverbeke.berlin/codemirror/state/src/commit/651084c8a322b3a19b2bb3e00eee7d4a61d641af/test/test-change.ts#L256))
- compose produces the same result as individual changes ([line 270](https://code.haverbeke.berlin/codemirror/state/src/commit/651084c8a322b3a19b2bb3e00eee7d4a61d641af/test/test-change.ts#L270))
- composing is associative ([line 279](https://code.haverbeke.berlin/codemirror/state/src/commit/651084c8a322b3a19b2bb3e00eee7d4a61d641af/test/test-change.ts#L279))
- survives random sequences of changes ([line 290](https://code.haverbeke.berlin/codemirror/state/src/commit/651084c8a322b3a19b2bb3e00eee7d4a61d641af/test/test-change.ts#L290))
- can be serialized to JSON ([line 318](https://code.haverbeke.berlin/codemirror/state/src/commit/651084c8a322b3a19b2bb3e00eee7d4a61d641af/test/test-change.ts#L318))

### [state/test/test-state.ts](https://code.haverbeke.berlin/codemirror/state/src/commit/651084c8a322b3a19b2bb3e00eee7d4a61d641af/test/test-state.ts)

- holds doc and selection properties ([line 5](https://code.haverbeke.berlin/codemirror/state/src/commit/651084c8a322b3a19b2bb3e00eee7d4a61d641af/test/test-state.ts#L5))
- can apply changes ([line 11](https://code.haverbeke.berlin/codemirror/state/src/commit/651084c8a322b3a19b2bb3e00eee7d4a61d641af/test/test-state.ts#L11))
- maps selection through changes ([line 17](https://code.haverbeke.berlin/codemirror/state/src/commit/651084c8a322b3a19b2bb3e00eee7d4a61d641af/test/test-state.ts#L17))
- can store annotations on transactions ([line 28](https://code.haverbeke.berlin/codemirror/state/src/commit/651084c8a322b3a19b2bb3e00eee7d4a61d641af/test/test-state.ts#L28))
- throws when a change's bounds are invalid ([line 33](https://code.haverbeke.berlin/codemirror/state/src/commit/651084c8a322b3a19b2bb3e00eee7d4a61d641af/test/test-state.ts#L33))
- stores and updates tab size ([line 40](https://code.haverbeke.berlin/codemirror/state/src/commit/651084c8a322b3a19b2bb3e00eee7d4a61d641af/test/test-state.ts#L40))
- stores and updates the line separator ([line 48](https://code.haverbeke.berlin/codemirror/state/src/commit/651084c8a322b3a19b2bb3e00eee7d4a61d641af/test/test-state.ts#L48))
- stores and updates fields ([line 58](https://code.haverbeke.berlin/codemirror/state/src/commit/651084c8a322b3a19b2bb3e00eee7d4a61d641af/test/test-state.ts#L58))
- allows fields to have an initializer ([line 69](https://code.haverbeke.berlin/codemirror/state/src/commit/651084c8a322b3a19b2bb3e00eee7d4a61d641af/test/test-state.ts#L69))
- can be serialized to JSON ([line 76](https://code.haverbeke.berlin/codemirror/state/src/commit/651084c8a322b3a19b2bb3e00eee7d4a61d641af/test/test-state.ts#L76))
- can preserve fields across reconfiguration ([line 91](https://code.haverbeke.berlin/codemirror/state/src/commit/651084c8a322b3a19b2bb3e00eee7d4a61d641af/test/test-state.ts#L91))
- can replace extension groups ([line 99](https://code.haverbeke.berlin/codemirror/state/src/commit/651084c8a322b3a19b2bb3e00eee7d4a61d641af/test/test-state.ts#L99))
- raises an error on duplicate extension groups ([line 112](https://code.haverbeke.berlin/codemirror/state/src/commit/651084c8a322b3a19b2bb3e00eee7d4a61d641af/test/test-state.ts#L112))
- preserves compartments on reconfigure ([line 120](https://code.haverbeke.berlin/codemirror/state/src/commit/651084c8a322b3a19b2bb3e00eee7d4a61d641af/test/test-state.ts#L120))
- forgets dropped compartments ([line 129](https://code.haverbeke.berlin/codemirror/state/src/commit/651084c8a322b3a19b2bb3e00eee7d4a61d641af/test/test-state.ts#L129))
- allows facets computed from fields ([line 141](https://code.haverbeke.berlin/codemirror/state/src/commit/651084c8a322b3a19b2bb3e00eee7d4a61d641af/test/test-state.ts#L141))
- blocks multiple selections when not allowed ([line 154](https://code.haverbeke.berlin/codemirror/state/src/commit/651084c8a322b3a19b2bb3e00eee7d4a61d641af/test/test-state.ts#L154))
- can make simple changes ([line 165](https://code.haverbeke.berlin/codemirror/state/src/commit/651084c8a322b3a19b2bb3e00eee7d4a61d641af/test/test-state.ts#L165))
- does the right thing when there are multiple selections ([line 173](https://code.haverbeke.berlin/codemirror/state/src/commit/651084c8a322b3a19b2bb3e00eee7d4a61d641af/test/test-state.ts#L173))
- can cancel changes ([line 190](https://code.haverbeke.berlin/codemirror/state/src/commit/651084c8a322b3a19b2bb3e00eee7d4a61d641af/test/test-state.ts#L190))
- can split changes ([line 202](https://code.haverbeke.berlin/codemirror/state/src/commit/651084c8a322b3a19b2bb3e00eee7d4a61d641af/test/test-state.ts#L202))
- combines filter masks ([line 211](https://code.haverbeke.berlin/codemirror/state/src/commit/651084c8a322b3a19b2bb3e00eee7d4a61d641af/test/test-state.ts#L211))
- can be turned off ([line 219](https://code.haverbeke.berlin/codemirror/state/src/commit/651084c8a322b3a19b2bb3e00eee7d4a61d641af/test/test-state.ts#L219))
- can constrain the selection ([line 227](https://code.haverbeke.berlin/codemirror/state/src/commit/651084c8a322b3a19b2bb3e00eee7d4a61d641af/test/test-state.ts#L227))
- can append sequential changes ([line 239](https://code.haverbeke.berlin/codemirror/state/src/commit/651084c8a322b3a19b2bb3e00eee7d4a61d641af/test/test-state.ts#L239))
- can add annotations ([line 251](https://code.haverbeke.berlin/codemirror/state/src/commit/651084c8a322b3a19b2bb3e00eee7d4a61d641af/test/test-state.ts#L251))
- allows multipe extenders to take effect ([line 262](https://code.haverbeke.berlin/codemirror/state/src/commit/651084c8a322b3a19b2bb3e00eee7d4a61d641af/test/test-state.ts#L262))

### [state/test/test-text.ts](https://code.haverbeke.berlin/codemirror/state/src/commit/651084c8a322b3a19b2bb3e00eee7d4a61d641af/test/test-text.ts)

- handles basic replacement ([line 13](https://code.haverbeke.berlin/codemirror/state/src/commit/651084c8a322b3a19b2bb3e00eee7d4a61d641af/test/test-text.ts#L13))
- can append documents ([line 18](https://code.haverbeke.berlin/codemirror/state/src/commit/651084c8a322b3a19b2bb3e00eee7d4a61d641af/test/test-text.ts#L18))
- preserves length ([line 22](https://code.haverbeke.berlin/codemirror/state/src/commit/651084c8a322b3a19b2bb3e00eee7d4a61d641af/test/test-text.ts#L22))
- creates a balanced tree when loading a document ([line 26](https://code.haverbeke.berlin/codemirror/state/src/commit/651084c8a322b3a19b2bb3e00eee7d4a61d641af/test/test-text.ts#L26))
- rebalances on insert ([line 31](https://code.haverbeke.berlin/codemirror/state/src/commit/651084c8a322b3a19b2bb3e00eee7d4a61d641af/test/test-text.ts#L31))
- collapses on delete ([line 39](https://code.haverbeke.berlin/codemirror/state/src/commit/651084c8a322b3a19b2bb3e00eee7d4a61d641af/test/test-text.ts#L39))
- handles deleting at start ([line 46](https://code.haverbeke.berlin/codemirror/state/src/commit/651084c8a322b3a19b2bb3e00eee7d4a61d641af/test/test-text.ts#L46))
- handles deleting at end ([line 50](https://code.haverbeke.berlin/codemirror/state/src/commit/651084c8a322b3a19b2bb3e00eee7d4a61d641af/test/test-text.ts#L50))
- can handle deleting the entire document ([line 54](https://code.haverbeke.berlin/codemirror/state/src/commit/651084c8a322b3a19b2bb3e00eee7d4a61d641af/test/test-text.ts#L54))
- can insert on node boundaries ([line 58](https://code.haverbeke.berlin/codemirror/state/src/commit/651084c8a322b3a19b2bb3e00eee7d4a61d641af/test/test-text.ts#L58))
- can build up a doc by repeated appending ([line 63](https://code.haverbeke.berlin/codemirror/state/src/commit/651084c8a322b3a19b2bb3e00eee7d4a61d641af/test/test-text.ts#L63))
- properly maintains content during editing ([line 73](https://code.haverbeke.berlin/codemirror/state/src/commit/651084c8a322b3a19b2bb3e00eee7d4a61d641af/test/test-text.ts#L73))
- returns the correct strings for slice ([line 88](https://code.haverbeke.berlin/codemirror/state/src/commit/651084c8a322b3a19b2bb3e00eee7d4a61d641af/test/test-text.ts#L88))
- can be compared ([line 101](https://code.haverbeke.berlin/codemirror/state/src/commit/651084c8a322b3a19b2bb3e00eee7d4a61d641af/test/test-text.ts#L101))
- can be compared despite different tree shape ([line 112](https://code.haverbeke.berlin/codemirror/state/src/commit/651084c8a322b3a19b2bb3e00eee7d4a61d641af/test/test-text.ts#L112))
- can compare small documents ([line 116](https://code.haverbeke.berlin/codemirror/state/src/commit/651084c8a322b3a19b2bb3e00eee7d4a61d641af/test/test-text.ts#L116))
- is iterable ([line 121](https://code.haverbeke.berlin/codemirror/state/src/commit/651084c8a322b3a19b2bb3e00eee7d4a61d641af/test/test-text.ts#L121))
- is iterable in reverse ([line 137](https://code.haverbeke.berlin/codemirror/state/src/commit/651084c8a322b3a19b2bb3e00eee7d4a61d641af/test/test-text.ts#L137))
- allows negative skip values in iteration ([line 143](https://code.haverbeke.berlin/codemirror/state/src/commit/651084c8a322b3a19b2bb3e00eee7d4a61d641af/test/test-text.ts#L143))
- is partially iterable ([line 151](https://code.haverbeke.berlin/codemirror/state/src/commit/651084c8a322b3a19b2bb3e00eee7d4a61d641af/test/test-text.ts#L151))
- is partially iterable in reverse ([line 157](https://code.haverbeke.berlin/codemirror/state/src/commit/651084c8a322b3a19b2bb3e00eee7d4a61d641af/test/test-text.ts#L157))
- can partially iter over subsections at the start and end ([line 163](https://code.haverbeke.berlin/codemirror/state/src/commit/651084c8a322b3a19b2bb3e00eee7d4a61d641af/test/test-text.ts#L163))
- can iterate over lines ([line 170](https://code.haverbeke.berlin/codemirror/state/src/commit/651084c8a322b3a19b2bb3e00eee7d4a61d641af/test/test-text.ts#L170))
- can convert to JSON ([line 186](https://code.haverbeke.berlin/codemirror/state/src/commit/651084c8a322b3a19b2bb3e00eee7d4a61d641af/test/test-text.ts#L186))
- can get line info by line number ([line 192](https://code.haverbeke.berlin/codemirror/state/src/commit/651084c8a322b3a19b2bb3e00eee7d4a61d641af/test/test-text.ts#L192))
- can get line info by position ([line 204](https://code.haverbeke.berlin/codemirror/state/src/commit/651084c8a322b3a19b2bb3e00eee7d4a61d641af/test/test-text.ts#L204))
- can delete a range at the start of a child node ([line 216](https://code.haverbeke.berlin/codemirror/state/src/commit/651084c8a322b3a19b2bb3e00eee7d4a61d641af/test/test-text.ts#L216))
- can retrieve pieces of text ([line 220](https://code.haverbeke.berlin/codemirror/state/src/commit/651084c8a322b3a19b2bb3e00eee7d4a61d641af/test/test-text.ts#L220))
- clips out-of-range boundaries ([line 229](https://code.haverbeke.berlin/codemirror/state/src/commit/651084c8a322b3a19b2bb3e00eee7d4a61d641af/test/test-text.ts#L229))

### [state/test/test-charcategory.ts](https://code.haverbeke.berlin/codemirror/state/src/commit/651084c8a322b3a19b2bb3e00eee7d4a61d641af/test/test-charcategory.ts)

- categorises into alphanumeric ([line 9](https://code.haverbeke.berlin/codemirror/state/src/commit/651084c8a322b3a19b2bb3e00eee7d4a61d641af/test/test-charcategory.ts#L9))
- categorises into whitespace ([line 15](https://code.haverbeke.berlin/codemirror/state/src/commit/651084c8a322b3a19b2bb3e00eee7d4a61d641af/test/test-charcategory.ts#L15))
- categorises into other ([line 20](https://code.haverbeke.berlin/codemirror/state/src/commit/651084c8a322b3a19b2bb3e00eee7d4a61d641af/test/test-charcategory.ts#L20))

### [state/test/test-facet.ts](https://code.haverbeke.berlin/codemirror/state/src/commit/651084c8a322b3a19b2bb3e00eee7d4a61d641af/test/test-facet.ts)

- allows querying of facets ([line 11](https://code.haverbeke.berlin/codemirror/state/src/commit/651084c8a322b3a19b2bb3e00eee7d4a61d641af/test/test-facet.ts#L11))
- includes sub-extenders ([line 17](https://code.haverbeke.berlin/codemirror/state/src/commit/651084c8a322b3a19b2bb3e00eee7d4a61d641af/test/test-facet.ts#L17))
- only includes duplicated extensions once ([line 23](https://code.haverbeke.berlin/codemirror/state/src/commit/651084c8a322b3a19b2bb3e00eee7d4a61d641af/test/test-facet.ts#L23))
- returns an empty array for absent facet ([line 29](https://code.haverbeke.berlin/codemirror/state/src/commit/651084c8a322b3a19b2bb3e00eee7d4a61d641af/test/test-facet.ts#L29))
- sorts extensions by priority ([line 34](https://code.haverbeke.berlin/codemirror/state/src/commit/651084c8a322b3a19b2bb3e00eee7d4a61d641af/test/test-facet.ts#L34))
- lets sub-extensions inherit their parent's priority ([line 42](https://code.haverbeke.berlin/codemirror/state/src/commit/651084c8a322b3a19b2bb3e00eee7d4a61d641af/test/test-facet.ts#L42))
- supports dynamic facet ([line 48](https://code.haverbeke.berlin/codemirror/state/src/commit/651084c8a322b3a19b2bb3e00eee7d4a61d641af/test/test-facet.ts#L48))
- only recomputes a facet value when necessary ([line 53](https://code.haverbeke.berlin/codemirror/state/src/commit/651084c8a322b3a19b2bb3e00eee7d4a61d641af/test/test-facet.ts#L53))
- can handle dependencies on facets that aren't present in the state ([line 60](https://code.haverbeke.berlin/codemirror/state/src/commit/651084c8a322b3a19b2bb3e00eee7d4a61d641af/test/test-facet.ts#L60))
- can specify a dependency on the document ([line 66](https://code.haverbeke.berlin/codemirror/state/src/commit/651084c8a322b3a19b2bb3e00eee7d4a61d641af/test/test-facet.ts#L66))
- can specify a dependency on the selection ([line 76](https://code.haverbeke.berlin/codemirror/state/src/commit/651084c8a322b3a19b2bb3e00eee7d4a61d641af/test/test-facet.ts#L76))
- can provide multiple values at once ([line 88](https://code.haverbeke.berlin/codemirror/state/src/commit/651084c8a322b3a19b2bb3e00eee7d4a61d641af/test/test-facet.ts#L88))
- works with a static combined facet ([line 95](https://code.haverbeke.berlin/codemirror/state/src/commit/651084c8a322b3a19b2bb3e00eee7d4a61d641af/test/test-facet.ts#L95))
- works with a dynamic combined facet ([line 101](https://code.haverbeke.berlin/codemirror/state/src/commit/651084c8a322b3a19b2bb3e00eee7d4a61d641af/test/test-facet.ts#L101))
- survives reconfiguration ([line 109](https://code.haverbeke.berlin/codemirror/state/src/commit/651084c8a322b3a19b2bb3e00eee7d4a61d641af/test/test-facet.ts#L109))
- survives unrelated reconfiguration even without deep-compare ([line 116](https://code.haverbeke.berlin/codemirror/state/src/commit/651084c8a322b3a19b2bb3e00eee7d4a61d641af/test/test-facet.ts#L116))
- preserves static facets across reconfiguration ([line 125](https://code.haverbeke.berlin/codemirror/state/src/commit/651084c8a322b3a19b2bb3e00eee7d4a61d641af/test/test-facet.ts#L125))
- creates newly added fields when reconfiguring ([line 131](https://code.haverbeke.berlin/codemirror/state/src/commit/651084c8a322b3a19b2bb3e00eee7d4a61d641af/test/test-facet.ts#L131))
- applies effects from reconfiguring transaction to new fields ([line 149](https://code.haverbeke.berlin/codemirror/state/src/commit/651084c8a322b3a19b2bb3e00eee7d4a61d641af/test/test-facet.ts#L149))
- errors on cyclic dependencies ([line 167](https://code.haverbeke.berlin/codemirror/state/src/commit/651084c8a322b3a19b2bb3e00eee7d4a61d641af/test/test-facet.ts#L167))
- updates facets computed from static values on reconfigure ([line 172](https://code.haverbeke.berlin/codemirror/state/src/commit/651084c8a322b3a19b2bb3e00eee7d4a61d641af/test/test-facet.ts#L172))
- preserves dynamic facet values when dependencies stay the same ([line 179](https://code.haverbeke.berlin/codemirror/state/src/commit/651084c8a322b3a19b2bb3e00eee7d4a61d641af/test/test-facet.ts#L179))

### [state/test/test-rangeset.ts](https://code.haverbeke.berlin/codemirror/state/src/commit/651084c8a322b3a19b2bb3e00eee7d4a61d641af/test/test-rangeset.ts)

- divides a set into chunks and layers ([line 62](https://code.haverbeke.berlin/codemirror/state/src/commit/651084c8a322b3a19b2bb3e00eee7d4a61d641af/test/test-rangeset.ts#L62))
- complains about misordered ranges ([line 70](https://code.haverbeke.berlin/codemirror/state/src/commit/651084c8a322b3a19b2bb3e00eee7d4a61d641af/test/test-rangeset.ts#L70))
- can add ranges ([line 76](https://code.haverbeke.berlin/codemirror/state/src/commit/651084c8a322b3a19b2bb3e00eee7d4a61d641af/test/test-rangeset.ts#L76))
- can add a large amount of ranges ([line 82](https://code.haverbeke.berlin/codemirror/state/src/commit/651084c8a322b3a19b2bb3e00eee7d4a61d641af/test/test-rangeset.ts#L82))
- can filter ranges ([line 90](https://code.haverbeke.berlin/codemirror/state/src/commit/651084c8a322b3a19b2bb3e00eee7d4a61d641af/test/test-rangeset.ts#L90))
- can filter all over ([line 97](https://code.haverbeke.berlin/codemirror/state/src/commit/651084c8a322b3a19b2bb3e00eee7d4a61d641af/test/test-rangeset.ts#L97))
- collapses the chunks when removing almost all ranges ([line 103](https://code.haverbeke.berlin/codemirror/state/src/commit/651084c8a322b3a19b2bb3e00eee7d4a61d641af/test/test-rangeset.ts#L103))
- calls filter on precisely those ranges touching the filter range ([line 109](https://code.haverbeke.berlin/codemirror/state/src/commit/651084c8a322b3a19b2bb3e00eee7d4a61d641af/test/test-rangeset.ts#L109))
- returns the empty set when filter removes everything ([line 120](https://code.haverbeke.berlin/codemirror/state/src/commit/651084c8a322b3a19b2bb3e00eee7d4a61d641af/test/test-rangeset.ts#L120))
- can map through changes ([line 135](https://code.haverbeke.berlin/codemirror/state/src/commit/651084c8a322b3a19b2bb3e00eee7d4a61d641af/test/test-rangeset.ts#L135))
- takes inclusivity into account ([line 138](https://code.haverbeke.berlin/codemirror/state/src/commit/651084c8a322b3a19b2bb3e00eee7d4a61d641af/test/test-rangeset.ts#L138))
- uses side to determine mapping of points ([line 141](https://code.haverbeke.berlin/codemirror/state/src/commit/651084c8a322b3a19b2bb3e00eee7d4a61d641af/test/test-rangeset.ts#L141))
- defaults to exclusive on both sides ([line 144](https://code.haverbeke.berlin/codemirror/state/src/commit/651084c8a322b3a19b2bb3e00eee7d4a61d641af/test/test-rangeset.ts#L144))
- drops point ranges ([line 147](https://code.haverbeke.berlin/codemirror/state/src/commit/651084c8a322b3a19b2bb3e00eee7d4a61d641af/test/test-rangeset.ts#L147))
- drops ranges in deleted regions ([line 150](https://code.haverbeke.berlin/codemirror/state/src/commit/651084c8a322b3a19b2bb3e00eee7d4a61d641af/test/test-rangeset.ts#L150))
- shrinks ranges ([line 153](https://code.haverbeke.berlin/codemirror/state/src/commit/651084c8a322b3a19b2bb3e00eee7d4a61d641af/test/test-rangeset.ts#L153))
- leaves point ranges on change boundaries ([line 156](https://code.haverbeke.berlin/codemirror/state/src/commit/651084c8a322b3a19b2bb3e00eee7d4a61d641af/test/test-rangeset.ts#L156))
- can collapse chunks ([line 159](https://code.haverbeke.berlin/codemirror/state/src/commit/651084c8a322b3a19b2bb3e00eee7d4a61d641af/test/test-rangeset.ts#L159))
- rearranges points that change order ([line 166](https://code.haverbeke.berlin/codemirror/state/src/commit/651084c8a322b3a19b2bb3e00eee7d4a61d641af/test/test-rangeset.ts#L166))
- spills ranges that overlap ([line 179](https://code.haverbeke.berlin/codemirror/state/src/commit/651084c8a322b3a19b2bb3e00eee7d4a61d641af/test/test-rangeset.ts#L179))
- spills ranges that mapping puts out of order ([line 186](https://code.haverbeke.berlin/codemirror/state/src/commit/651084c8a322b3a19b2bb3e00eee7d4a61d641af/test/test-rangeset.ts#L186))
- rearranges a point that moves before several others ([line 191](https://code.haverbeke.berlin/codemirror/state/src/commit/651084c8a322b3a19b2bb3e00eee7d4a61d641af/test/test-rangeset.ts#L191))
- keeps chunk offsets relative when reordering points ([line 204](https://code.haverbeke.berlin/codemirror/state/src/commit/651084c8a322b3a19b2bb3e00eee7d4a61d641af/test/test-rangeset.ts#L204))
- keeps a point after a range that starts before it ([line 209](https://code.haverbeke.berlin/codemirror/state/src/commit/651084c8a322b3a19b2bb3e00eee7d4a61d641af/test/test-rangeset.ts#L209))
- notices added ranges ([line 238](https://code.haverbeke.berlin/codemirror/state/src/commit/651084c8a322b3a19b2bb3e00eee7d4a61d641af/test/test-rangeset.ts#L238))
- notices deleted ranges ([line 243](https://code.haverbeke.berlin/codemirror/state/src/commit/651084c8a322b3a19b2bb3e00eee7d4a61d641af/test/test-rangeset.ts#L243))
- recognizes identical ranges ([line 248](https://code.haverbeke.berlin/codemirror/state/src/commit/651084c8a322b3a19b2bb3e00eee7d4a61d641af/test/test-rangeset.ts#L248))
- skips changes ([line 254](https://code.haverbeke.berlin/codemirror/state/src/commit/651084c8a322b3a19b2bb3e00eee7d4a61d641af/test/test-rangeset.ts#L254))
- ignores identical sub-nodes ([line 260](https://code.haverbeke.berlin/codemirror/state/src/commit/651084c8a322b3a19b2bb3e00eee7d4a61d641af/test/test-rangeset.ts#L260))
- ignores changes in points ([line 270](https://code.haverbeke.berlin/codemirror/state/src/commit/651084c8a322b3a19b2bb3e00eee7d4a61d641af/test/test-rangeset.ts#L270))
- notices adding a point ([line 279](https://code.haverbeke.berlin/codemirror/state/src/commit/651084c8a322b3a19b2bb3e00eee7d4a61d641af/test/test-rangeset.ts#L279))
- notices removing a point ([line 285](https://code.haverbeke.berlin/codemirror/state/src/commit/651084c8a322b3a19b2bb3e00eee7d4a61d641af/test/test-rangeset.ts#L285))
- can handle multiple changes ([line 291](https://code.haverbeke.berlin/codemirror/state/src/commit/651084c8a322b3a19b2bb3e00eee7d4a61d641af/test/test-rangeset.ts#L291))
- reports point decorations with different cover ([line 303](https://code.haverbeke.berlin/codemirror/state/src/commit/651084c8a322b3a19b2bb3e00eee7d4a61d641af/test/test-rangeset.ts#L303))
- separates the range in covering spans ([line 330](https://code.haverbeke.berlin/codemirror/state/src/commit/651084c8a322b3a19b2bb3e00eee7d4a61d641af/test/test-rangeset.ts#L330))
- can retrieve a limited range ([line 335](https://code.haverbeke.berlin/codemirror/state/src/commit/651084c8a322b3a19b2bb3e00eee7d4a61d641af/test/test-rangeset.ts#L335))
- reads from multiple sets at once ([line 345](https://code.haverbeke.berlin/codemirror/state/src/commit/651084c8a322b3a19b2bb3e00eee7d4a61d641af/test/test-rangeset.ts#L345))
- orders active ranges by origin set ([line 351](https://code.haverbeke.berlin/codemirror/state/src/commit/651084c8a322b3a19b2bb3e00eee7d4a61d641af/test/test-rangeset.ts#L351))
- doesn't get confused by same-place points ([line 358](https://code.haverbeke.berlin/codemirror/state/src/commit/651084c8a322b3a19b2bb3e00eee7d4a61d641af/test/test-rangeset.ts#L358))
- properly resyncs active ranges after points ([line 363](https://code.haverbeke.berlin/codemirror/state/src/commit/651084c8a322b3a19b2bb3e00eee7d4a61d641af/test/test-rangeset.ts#L363))
- doesn't split spans on ignored ranges ([line 368](https://code.haverbeke.berlin/codemirror/state/src/commit/651084c8a322b3a19b2bb3e00eee7d4a61d641af/test/test-rangeset.ts#L368))
- omits points that are covered by the previous point ([line 377](https://code.haverbeke.berlin/codemirror/state/src/commit/651084c8a322b3a19b2bb3e00eee7d4a61d641af/test/test-rangeset.ts#L377))
- puts smaller spans inside bigger ones with the same rank ([line 386](https://code.haverbeke.berlin/codemirror/state/src/commit/651084c8a322b3a19b2bb3e00eee7d4a61d641af/test/test-rangeset.ts#L386))
- iterates over ranges ([line 393](https://code.haverbeke.berlin/codemirror/state/src/commit/651084c8a322b3a19b2bb3e00eee7d4a61d641af/test/test-rangeset.ts#L393))
- can iterate over a subset ([line 402](https://code.haverbeke.berlin/codemirror/state/src/commit/651084c8a322b3a19b2bb3e00eee7d4a61d641af/test/test-rangeset.ts#L402))
- iterates over ranges ([line 413](https://code.haverbeke.berlin/codemirror/state/src/commit/651084c8a322b3a19b2bb3e00eee7d4a61d641af/test/test-rangeset.ts#L413))
- returns ranges in a zero-length set ([line 424](https://code.haverbeke.berlin/codemirror/state/src/commit/651084c8a322b3a19b2bb3e00eee7d4a61d641af/test/test-rangeset.ts#L424))

### [autocomplete/test/webtest-autocomplete.ts](https://code.haverbeke.berlin/codemirror/autocomplete/src/commit/5e4c57ab8d0bfd0a8428c6c129741f4a47faa8fc/test/webtest-autocomplete.ts)

- works ([line 133](https://code.haverbeke.berlin/codemirror/autocomplete/src/commit/5e4c57ab8d0bfd0a8428c6c129741f4a47faa8fc/test/webtest-autocomplete.ts#L133))
- Registered completion fixture: prefers by-word matches ([line 138](https://code.haverbeke.berlin/codemirror/autocomplete/src/commit/5e4c57ab8d0bfd0a8428c6c129741f4a47faa8fc/test/webtest-autocomplete.ts#L138))
- Registered completion fixture: can merge multiple sources ([line 140](https://code.haverbeke.berlin/codemirror/autocomplete/src/commit/5e4c57ab8d0bfd0a8428c6c129741f4a47faa8fc/test/webtest-autocomplete.ts#L140))
- Registered completion fixture: only shows prefix matches for single-letter queries ([line 142](https://code.haverbeke.berlin/codemirror/autocomplete/src/commit/5e4c57ab8d0bfd0a8428c6c129741f4a47faa8fc/test/webtest-autocomplete.ts#L142))
- Registered completion fixture: doesn't allow split matches for two-letter queries ([line 144](https://code.haverbeke.berlin/codemirror/autocomplete/src/commit/5e4c57ab8d0bfd0a8428c6c129741f4a47faa8fc/test/webtest-autocomplete.ts#L144))
- Registered completion fixture: prefers case-matched completions ([line 146](https://code.haverbeke.berlin/codemirror/autocomplete/src/commit/5e4c57ab8d0bfd0a8428c6c129741f4a47faa8fc/test/webtest-autocomplete.ts#L146))
- Registered completion fixture: allows everything for empty patterns ([line 148](https://code.haverbeke.berlin/codemirror/autocomplete/src/commit/5e4c57ab8d0bfd0a8428c6c129741f4a47faa8fc/test/webtest-autocomplete.ts#L148))
- Registered completion fixture: sorts alphabetically when score is equal ([line 150](https://code.haverbeke.berlin/codemirror/autocomplete/src/commit/5e4c57ab8d0bfd0a8428c6c129741f4a47faa8fc/test/webtest-autocomplete.ts#L150))
- Registered completion fixture: sorts by sortText when given ([line 152](https://code.haverbeke.berlin/codemirror/autocomplete/src/commit/5e4c57ab8d0bfd0a8428c6c129741f4a47faa8fc/test/webtest-autocomplete.ts#L152))
- Registered completion fixture: removes duplicate options ([line 155](https://code.haverbeke.berlin/codemirror/autocomplete/src/commit/5e4c57ab8d0bfd0a8428c6c129741f4a47faa8fc/test/webtest-autocomplete.ts#L155))
- Registered completion fixture: handles all-uppercase words ([line 157](https://code.haverbeke.berlin/codemirror/autocomplete/src/commit/5e4c57ab8d0bfd0a8428c6c129741f4a47faa8fc/test/webtest-autocomplete.ts#L157))
- Registered completion fixture: penalizes by-word matches with gaps ([line 159](https://code.haverbeke.berlin/codemirror/autocomplete/src/commit/5e4c57ab8d0bfd0a8428c6c129741f4a47faa8fc/test/webtest-autocomplete.ts#L159))
- Registered completion fixture: prefers shorter options ([line 161](https://code.haverbeke.berlin/codemirror/autocomplete/src/commit/5e4c57ab8d0bfd0a8428c6c129741f4a47faa8fc/test/webtest-autocomplete.ts#L161))
- Registered completion fixture: will eagerly populate the result list when a source is slow ([line 165](https://code.haverbeke.berlin/codemirror/autocomplete/src/commit/5e4c57ab8d0bfd0a8428c6c129741f4a47faa8fc/test/webtest-autocomplete.ts#L165))
- Registered completion fixture: starts completion on input ([line 174](https://code.haverbeke.berlin/codemirror/autocomplete/src/commit/5e4c57ab8d0bfd0a8428c6c129741f4a47faa8fc/test/webtest-autocomplete.ts#L174))
- Registered completion fixture: further narrows completions on input ([line 179](https://code.haverbeke.berlin/codemirror/autocomplete/src/commit/5e4c57ab8d0bfd0a8428c6c129741f4a47faa8fc/test/webtest-autocomplete.ts#L179))
- Registered completion fixture: doesn't abort on backspace ([line 190](https://code.haverbeke.berlin/codemirror/autocomplete/src/commit/5e4c57ab8d0bfd0a8428c6c129741f4a47faa8fc/test/webtest-autocomplete.ts#L190))
- Registered completion fixture: can backspace out entire word when explicit ([line 199](https://code.haverbeke.berlin/codemirror/autocomplete/src/commit/5e4c57ab8d0bfd0a8428c6c129741f4a47faa8fc/test/webtest-autocomplete.ts#L199))
- Registered completion fixture: stops explicit completion on non-spanning input ([line 208](https://code.haverbeke.berlin/codemirror/autocomplete/src/commit/5e4c57ab8d0bfd0a8428c6c129741f4a47faa8fc/test/webtest-autocomplete.ts#L208))
- Registered completion fixture: stops explicit completion when backspacing past start ([line 219](https://code.haverbeke.berlin/codemirror/autocomplete/src/commit/5e4c57ab8d0bfd0a8428c6c129741f4a47faa8fc/test/webtest-autocomplete.ts#L219))
- Registered completion fixture: stops explicit completions for non-matching input ([line 231](https://code.haverbeke.berlin/codemirror/autocomplete/src/commit/5e4c57ab8d0bfd0a8428c6c129741f4a47faa8fc/test/webtest-autocomplete.ts#L231))
- Registered completion fixture: resets selection after refinement ([line 240](https://code.haverbeke.berlin/codemirror/autocomplete/src/commit/5e4c57ab8d0bfd0a8428c6c129741f4a47faa8fc/test/webtest-autocomplete.ts#L240))
- Registered completion fixture: calls sources again when necessary ([line 250](https://code.haverbeke.berlin/codemirror/autocomplete/src/commit/5e4c57ab8d0bfd0a8428c6c129741f4a47faa8fc/test/webtest-autocomplete.ts#L250))
- Registered completion fixture: always calls span-less sources ([line 257](https://code.haverbeke.berlin/codemirror/autocomplete/src/commit/5e4c57ab8d0bfd0a8428c6c129741f4a47faa8fc/test/webtest-autocomplete.ts#L257))
- Registered completion fixture: adjust completions when changes happen during query ([line 268](https://code.haverbeke.berlin/codemirror/autocomplete/src/commit/5e4c57ab8d0bfd0a8428c6c129741f4a47faa8fc/test/webtest-autocomplete.ts#L268))
- Registered completion fixture: doesn't cancel completions when deleting before they finish ([line 277](https://code.haverbeke.berlin/codemirror/autocomplete/src/commit/5e4c57ab8d0bfd0a8428c6c129741f4a47faa8fc/test/webtest-autocomplete.ts#L277))
- Registered completion fixture: preserves the dialog on irrelevant changes ([line 286](https://code.haverbeke.berlin/codemirror/autocomplete/src/commit/5e4c57ab8d0bfd0a8428c6c129741f4a47faa8fc/test/webtest-autocomplete.ts#L286))
- Registered completion fixture: replaces entire selected ranges ([line 298](https://code.haverbeke.berlin/codemirror/autocomplete/src/commit/5e4c57ab8d0bfd0a8428c6c129741f4a47faa8fc/test/webtest-autocomplete.ts#L298))
- Registered completion fixture: replaces inverted ranges ([line 309](https://code.haverbeke.berlin/codemirror/autocomplete/src/commit/5e4c57ab8d0bfd0a8428c6c129741f4a47faa8fc/test/webtest-autocomplete.ts#L309))
- Registered completion fixture: can cover range beyond cursor ([line 320](https://code.haverbeke.berlin/codemirror/autocomplete/src/commit/5e4c57ab8d0bfd0a8428c6c129741f4a47faa8fc/test/webtest-autocomplete.ts#L320))
- Registered completion fixture: complete from list ([line 330](https://code.haverbeke.berlin/codemirror/autocomplete/src/commit/5e4c57ab8d0bfd0a8428c6c129741f4a47faa8fc/test/webtest-autocomplete.ts#L330))
- Registered completion fixture: complete from nonalphabetic list ([line 341](https://code.haverbeke.berlin/codemirror/autocomplete/src/commit/5e4c57ab8d0bfd0a8428c6c129741f4a47faa8fc/test/webtest-autocomplete.ts#L341))
- Registered completion fixture: calls abort handlers ([line 353](https://code.haverbeke.berlin/codemirror/autocomplete/src/commit/5e4c57ab8d0bfd0a8428c6c129741f4a47faa8fc/test/webtest-autocomplete.ts#L353))
- Registered completion fixture: supports unfitered completions ([line 370](https://code.haverbeke.berlin/codemirror/autocomplete/src/commit/5e4c57ab8d0bfd0a8428c6c129741f4a47faa8fc/test/webtest-autocomplete.ts#L370))
- Registered completion fixture: will complete for multiple cursors ([line 378](https://code.haverbeke.berlin/codemirror/autocomplete/src/commit/5e4c57ab8d0bfd0a8428c6c129741f4a47faa8fc/test/webtest-autocomplete.ts#L378))
- Registered completion fixture: will not complete for multiple cursors if prefix doesn't match ([line 390](https://code.haverbeke.berlin/codemirror/autocomplete/src/commit/5e4c57ab8d0bfd0a8428c6c129741f4a47faa8fc/test/webtest-autocomplete.ts#L390))
- Registered completion fixture: can synchronously update results ([line 401](https://code.haverbeke.berlin/codemirror/autocomplete/src/commit/5e4c57ab8d0bfd0a8428c6c129741f4a47faa8fc/test/webtest-autocomplete.ts#L401))
- Registered completion fixture: preserves completion position when changes happen ([line 412](https://code.haverbeke.berlin/codemirror/autocomplete/src/commit/5e4c57ab8d0bfd0a8428c6c129741f4a47faa8fc/test/webtest-autocomplete.ts#L412))
- Registered completion fixture: selects the first snippet field and makes ${0} the final stop ([line 423](https://code.haverbeke.berlin/codemirror/autocomplete/src/commit/5e4c57ab8d0bfd0a8428c6c129741f4a47faa8fc/test/webtest-autocomplete.ts#L423))

### [search/test/test-cursor.ts](https://code.haverbeke.berlin/codemirror/search/src/commit/d1153bef3f36e9576108f928f0bc3251ff7ba4c9/test/test-cursor.ts)

- finds all matches in a simple string ([line 12](https://code.haverbeke.berlin/codemirror/search/src/commit/d1153bef3f36e9576108f928f0bc3251ff7ba4c9/test/test-cursor.ts#L12))
- finds only matches in the given region ([line 17](https://code.haverbeke.berlin/codemirror/search/src/commit/d1153bef3f36e9576108f928f0bc3251ff7ba4c9/test/test-cursor.ts#L17))
- can cross lines ([line 22](https://code.haverbeke.berlin/codemirror/search/src/commit/d1153bef3f36e9576108f928f0bc3251ff7ba4c9/test/test-cursor.ts#L22))
- can normalize case ([line 27](https://code.haverbeke.berlin/codemirror/search/src/commit/d1153bef3f36e9576108f928f0bc3251ff7ba4c9/test/test-cursor.ts#L27))
- doesn't get confused by expanding transforms ([line 32](https://code.haverbeke.berlin/codemirror/search/src/commit/d1153bef3f36e9576108f928f0bc3251ff7ba4c9/test/test-cursor.ts#L32))
- normalizes composed chars ([line 37](https://code.haverbeke.berlin/codemirror/search/src/commit/d1153bef3f36e9576108f928f0bc3251ff7ba4c9/test/test-cursor.ts#L37))
- can match across lines ([line 44](https://code.haverbeke.berlin/codemirror/search/src/commit/d1153bef3f36e9576108f928f0bc3251ff7ba4c9/test/test-cursor.ts#L44))
- can search an empty document ([line 49](https://code.haverbeke.berlin/codemirror/search/src/commit/d1153bef3f36e9576108f928f0bc3251ff7ba4c9/test/test-cursor.ts#L49))
- doesn't include overlapping results ([line 53](https://code.haverbeke.berlin/codemirror/search/src/commit/d1153bef3f36e9576108f928f0bc3251ff7ba4c9/test/test-cursor.ts#L53))
- includes overlapping results with nextOverlapping ([line 57](https://code.haverbeke.berlin/codemirror/search/src/commit/d1153bef3f36e9576108f928f0bc3251ff7ba4c9/test/test-cursor.ts#L57))
- will mark matched partial normalized content as imprecise ([line 64](https://code.haverbeke.berlin/codemirror/search/src/commit/d1153bef3f36e9576108f928f0bc3251ff7ba4c9/test/test-cursor.ts#L64))
- produces the correct range for astral chars that get normalized to non-astral ([line 68](https://code.haverbeke.berlin/codemirror/search/src/commit/d1153bef3f36e9576108f928f0bc3251ff7ba4c9/test/test-cursor.ts#L68))
- can handle normalizers that remove text ([line 72](https://code.haverbeke.berlin/codemirror/search/src/commit/d1153bef3f36e9576108f928f0bc3251ff7ba4c9/test/test-cursor.ts#L72))
- matches full compatibility-character expansions ([line 76](https://code.haverbeke.berlin/codemirror/search/src/commit/d1153bef3f36e9576108f928f0bc3251ff7ba4c9/test/test-cursor.ts#L76))
- matches prefixes inside compatibility-character expansions ([line 81](https://code.haverbeke.berlin/codemirror/search/src/commit/d1153bef3f36e9576108f928f0bc3251ff7ba4c9/test/test-cursor.ts#L81))
- matches suffixes inside compatibility-character expansions ([line 86](https://code.haverbeke.berlin/codemirror/search/src/commit/d1153bef3f36e9576108f928f0bc3251ff7ba4c9/test/test-cursor.ts#L86))
- matches characters completely inside compatibility-character expansions ([line 91](https://code.haverbeke.berlin/codemirror/search/src/commit/d1153bef3f36e9576108f928f0bc3251ff7ba4c9/test/test-cursor.ts#L91))
- matches across compatibility-character expansion boundaries ([line 95](https://code.haverbeke.berlin/codemirror/search/src/commit/d1153bef3f36e9576108f928f0bc3251ff7ba4c9/test/test-cursor.ts#L95))
- finds all matches in a simple string ([line 102](https://code.haverbeke.berlin/codemirror/search/src/commit/d1153bef3f36e9576108f928f0bc3251ff7ba4c9/test/test-cursor.ts#L102))
- matches by-line ([line 107](https://code.haverbeke.berlin/codemirror/search/src/commit/d1153bef3f36e9576108f928f0bc3251ff7ba4c9/test/test-cursor.ts#L107))
- handles empty lines ([line 112](https://code.haverbeke.berlin/codemirror/search/src/commit/d1153bef3f36e9576108f928f0bc3251ff7ba4c9/test/test-cursor.ts#L112))
- handles empty documents ([line 117](https://code.haverbeke.berlin/codemirror/search/src/commit/d1153bef3f36e9576108f928f0bc3251ff7ba4c9/test/test-cursor.ts#L117))
- properly cuts off long matches ([line 122](https://code.haverbeke.berlin/codemirror/search/src/commit/d1153bef3f36e9576108f928f0bc3251ff7ba4c9/test/test-cursor.ts#L122))
- can match case-insensitively ([line 126](https://code.haverbeke.berlin/codemirror/search/src/commit/d1153bef3f36e9576108f928f0bc3251ff7ba4c9/test/test-cursor.ts#L126))
- matches across lines ([line 130](https://code.haverbeke.berlin/codemirror/search/src/commit/d1153bef3f36e9576108f928f0bc3251ff7ba4c9/test/test-cursor.ts#L130))
- detects multi-line regexps ([line 134](https://code.haverbeke.berlin/codemirror/search/src/commit/d1153bef3f36e9576108f928f0bc3251ff7ba4c9/test/test-cursor.ts#L134))
- can match a large document ([line 141](https://code.haverbeke.berlin/codemirror/search/src/commit/d1153bef3f36e9576108f928f0bc3251ff7ba4c9/test/test-cursor.ts#L141))
- will match line starts properly in multiline mode ([line 151](https://code.haverbeke.berlin/codemirror/search/src/commit/d1153bef3f36e9576108f928f0bc3251ff7ba4c9/test/test-cursor.ts#L151))
- will match line ends properly in multiline mode ([line 155](https://code.haverbeke.berlin/codemirror/search/src/commit/d1153bef3f36e9576108f928f0bc3251ff7ba4c9/test/test-cursor.ts#L155))

### [search/test/test-query.ts](https://code.haverbeke.berlin/codemirror/search/src/commit/d1153bef3f36e9576108f928f0bc3251ff7ba4c9/test/test-query.ts)

- can match plain strings ([line 18](https://code.haverbeke.berlin/codemirror/search/src/commit/d1153bef3f36e9576108f928f0bc3251ff7ba4c9/test/test-query.ts#L18))
- skips overlapping matches ([line 22](https://code.haverbeke.berlin/codemirror/search/src/commit/d1153bef3f36e9576108f928f0bc3251ff7ba4c9/test/test-query.ts#L22))
- can match case-insensitive strings ([line 26](https://code.haverbeke.berlin/codemirror/search/src/commit/d1153bef3f36e9576108f928f0bc3251ff7ba4c9/test/test-query.ts#L26))
- can match across lines ([line 30](https://code.haverbeke.berlin/codemirror/search/src/commit/d1153bef3f36e9576108f928f0bc3251ff7ba4c9/test/test-query.ts#L30))
- can match across multiple lines ([line 34](https://code.haverbeke.berlin/codemirror/search/src/commit/d1153bef3f36e9576108f928f0bc3251ff7ba4c9/test/test-query.ts#L34))
- can match literally ([line 38](https://code.haverbeke.berlin/codemirror/search/src/commit/d1153bef3f36e9576108f928f0bc3251ff7ba4c9/test/test-query.ts#L38))
- can match by word ([line 42](https://code.haverbeke.berlin/codemirror/search/src/commit/d1153bef3f36e9576108f928f0bc3251ff7ba4c9/test/test-query.ts#L42))
- doesn't match non-words by word ([line 46](https://code.haverbeke.berlin/codemirror/search/src/commit/d1153bef3f36e9576108f928f0bc3251ff7ba4c9/test/test-query.ts#L46))
- properly applies by-word rules at the end of the search range ([line 50](https://code.haverbeke.berlin/codemirror/search/src/commit/d1153bef3f36e9576108f928f0bc3251ff7ba4c9/test/test-query.ts#L50))
- can match regular expressions ([line 54](https://code.haverbeke.berlin/codemirror/search/src/commit/d1153bef3f36e9576108f928f0bc3251ff7ba4c9/test/test-query.ts#L54))
- can match case-insensitive regular expressions ([line 58](https://code.haverbeke.berlin/codemirror/search/src/commit/d1153bef3f36e9576108f928f0bc3251ff7ba4c9/test/test-query.ts#L58))
- can match regular expressions by word ([line 62](https://code.haverbeke.berlin/codemirror/search/src/commit/d1153bef3f36e9576108f928f0bc3251ff7ba4c9/test/test-query.ts#L62))
- can filter string matches with a test function ([line 66](https://code.haverbeke.berlin/codemirror/search/src/commit/d1153bef3f36e9576108f928f0bc3251ff7ba4c9/test/test-query.ts#L66))
- combines whole-word matches with a test function ([line 76](https://code.haverbeke.berlin/codemirror/search/src/commit/d1153bef3f36e9576108f928f0bc3251ff7ba4c9/test/test-query.ts#L76))
- can continue after whole-word regexp mismatches ([line 87](https://code.haverbeke.berlin/codemirror/search/src/commit/d1153bef3f36e9576108f928f0bc3251ff7ba4c9/test/test-query.ts#L87))
- can filter regexp matches with a test function ([line 91](https://code.haverbeke.berlin/codemirror/search/src/commit/d1153bef3f36e9576108f928f0bc3251ff7ba4c9/test/test-query.ts#L91))

### [search/test/test-selection-match.ts](https://code.haverbeke.berlin/codemirror/search/src/commit/d1153bef3f36e9576108f928f0bc3251ff7ba4c9/test/test-selection-match.ts)

- expands to the surrounding word ([line 38](https://code.haverbeke.berlin/codemirror/search/src/commit/d1153bef3f36e9576108f928f0bc3251ff7ba4c9/test/test-selection-match.ts#L38))
- selects the next occurrence ([line 45](https://code.haverbeke.berlin/codemirror/search/src/commit/d1153bef3f36e9576108f928f0bc3251ff7ba4c9/test/test-selection-match.ts#L45))
- matches full words ([line 54](https://code.haverbeke.berlin/codemirror/search/src/commit/d1153bef3f36e9576108f928f0bc3251ff7ba4c9/test/test-selection-match.ts#L54))
- matches subwords if a subword is selected ([line 58](https://code.haverbeke.berlin/codemirror/search/src/commit/d1153bef3f36e9576108f928f0bc3251ff7ba4c9/test/test-selection-match.ts#L58))

[view_commit]: https://code.haverbeke.berlin/codemirror/view/commit/8a90c7f7cd110aab365568221c37a3faa12794b8
[cmd_commit]: https://code.haverbeke.berlin/codemirror/commands/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25
[state_commit]: https://code.haverbeke.berlin/codemirror/state/commit/651084c8a322b3a19b2bb3e00eee7d4a61d641af
[dev_commit]: https://code.haverbeke.berlin/codemirror/dev/commit/fcab058c5b4713a6d3965278589d8ec9960bca70
[setup_commit]: https://code.haverbeke.berlin/codemirror/basic-setup/commit/62c0e6c5249f90cd4261624a2423bcf68ccb6b91
[search_commit]: https://code.haverbeke.berlin/codemirror/search/commit/d1153bef3f36e9576108f928f0bc3251ff7ba4c9
[ac_commit]: https://code.haverbeke.berlin/codemirror/autocomplete/commit/5e4c57ab8d0bfd0a8428c6c129741f4a47faa8fc
[v_input_route]: https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/src/input.ts#L99-L142
[v_input_key]: https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/src/input.ts#L143-L300
[v_gesture]: https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/src/input.ts#L302-L497
[v_paste]: https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/src/input.ts#L489-L558
[v_mouse]: https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/src/input.ts#L561-L672
[v_drag]: https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/src/input.ts#L673-L749
[v_copy]: https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/src/input.ts#L750-L831
[v_comp]: https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/src/input.ts#L834-L917
[v_beforeinput]: https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/src/input.ts#L919-L989
[v_widget]: https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/src/decoration.ts#L135-L190
[v_hooks]: https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/src/editorview.ts#L989-L1074
[v_hooks2]: https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/src/editorview.ts#L1109-L1179
[v_tab]: https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/src/editorview.ts#L899-L972
[v_focus]: https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/src/editorview.ts#L866-L894
[v_composing]: https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/src/editorview.ts#L109-L120
[v_update]: https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/src/editorview.ts#L269-L351
[v_measure]: https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/src/editorview.ts#L480-L516
[v_key_compile]: https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/src/keymap.ts#L76-L213
[v_key_run]: https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/src/keymap.ts#L215-L275
[v_browser]: https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/src/browser.ts#L1-L31
[v_cursor]: https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/src/cursor.ts#L15-L271
[v_atomic]: https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/src/cursor.ts#L140-L185
[v_rectangle]: https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/src/rectangular-selection.ts
[v_draw_sel]: https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/src/draw-selection.ts
[v_theme_handle]: https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/src/theme.ts#L138-L165
[v_drop_cursor]: https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/src/dropcursor.ts
[v_obs_start]: https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/src/domobserver.ts#L15-L166
[v_sel_read]: https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/src/domobserver.ts#L174-L236
[v_obs_flush]: https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/src/domobserver.ts#L263-L432
[v_obs_lifecycle]: https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/src/domobserver.ts#L434-L488
[v_shadow]: https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/src/domobserver.ts#L500-L536
[v_edit_context]: https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/src/domobserver.ts#L538-L765
[v_domchange]: https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/src/domchange.ts#L11-L177
[v_domchange_inner]: https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/src/domchange.ts#L179-L316
[v_domreader]: https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/src/domreader.ts
[v_sel_write]: https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/src/docview.ts#L162-L271
[v_dv_update]: https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/src/docview.ts#L67-L113
[v_dv_comp]: https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/src/docview.ts#L582-L674
[v_dv_scroll]: https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/src/docview.ts#L526-L569
[v_dom_util]: https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/src/dom.ts#L6-L83
[v_scroll_dom]: https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/src/dom.ts#L103-L260
[v_focus_dom]: https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/src/dom.ts#L291-L330
[v_viewport]: https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/src/viewstate.ts#L221-L422
[view_manifest]: https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/package.json
[cmd_keys]: https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/src/commands.ts#L987-L1138
[cmd_history]: https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/src/history.ts#L23-L169
[cmd_history_group]: https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/src/history.ts#L233-L368
[cmd_history_pop]: https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/src/history.ts#L370-L414
[s_ranges]: https://code.haverbeke.berlin/codemirror/state/src/commit/651084c8a322b3a19b2bb3e00eee7d4a61d641af/src/state.ts#L123-L188
[s_facets]: https://code.haverbeke.berlin/codemirror/state/src/commit/651084c8a322b3a19b2bb3e00eee7d4a61d641af/src/state.ts#L254-L303
[setup_src]: https://code.haverbeke.berlin/codemirror/basic-setup/src/commit/62c0e6c5249f90cd4261624a2423bcf68ccb6b91/src/codemirror.ts#L50-L96
[dev_runner]: https://code.haverbeke.berlin/codemirror/dev/src/commit/fcab058c5b4713a6d3965278589d8ec9960bca70/bin/cm.js#L352-L365
[search_scope]: https://code.haverbeke.berlin/codemirror/search/src/commit/d1153bef3f36e9576108f928f0bc3251ff7ba4c9/src/search.ts#L726-L738
[search_tests]: https://code.haverbeke.berlin/codemirror/search/src/commit/d1153bef3f36e9576108f928f0bc3251ff7ba4c9/test
[ac_brackets]: https://code.haverbeke.berlin/codemirror/autocomplete/src/commit/5e4c57ab8d0bfd0a8428c6c129741f4a47faa8fc/src/closebrackets.ts#L61-L113
[ac_keys]: https://code.haverbeke.berlin/codemirror/autocomplete/src/commit/5e4c57ab8d0bfd0a8428c6c129741f4a47faa8fc/src/index.ts#L39-L55
[tv_events]: https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-events.ts
[tv_composition]: https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-composition.ts
[tv_domchange]: https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-domchange.ts
[tv_motion]: https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-motion.ts
[tv_coords]: https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-coords.ts
[tv_direction]: https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-direction.ts
[tv_bidi]: https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-bidi.ts
[tv_draw]: https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-draw.ts
[tv_decor]: https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-draw-decoration.ts
[tv_height]: https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/test-heightmap.ts
[tv_extension]: https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-extension.ts
[tv_hover]: https://code.haverbeke.berlin/codemirror/view/src/commit/8a90c7f7cd110aab365568221c37a3faa12794b8/test/webtest-hover.ts
[tc_commands]: https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/test-commands.ts
[tc_comment]: https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/test-comment.ts
[tc_web]: https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/webtest-commands.ts
[tc_history]: https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/test/test-history.ts
[ts_sel]: https://code.haverbeke.berlin/codemirror/state/src/commit/651084c8a322b3a19b2bb3e00eee7d4a61d641af/test/test-selection.ts
[ts_change]: https://code.haverbeke.berlin/codemirror/state/src/commit/651084c8a322b3a19b2bb3e00eee7d4a61d641af/test/test-change.ts
[ts_state]: https://code.haverbeke.berlin/codemirror/state/src/commit/651084c8a322b3a19b2bb3e00eee7d4a61d641af/test/test-state.ts
[ts_text]: https://code.haverbeke.berlin/codemirror/state/src/commit/651084c8a322b3a19b2bb3e00eee7d4a61d641af/test/test-text.ts
[ts_category]: https://code.haverbeke.berlin/codemirror/state/src/commit/651084c8a322b3a19b2bb3e00eee7d4a61d641af/test/test-charcategory.ts
[ts_facet]: https://code.haverbeke.berlin/codemirror/state/src/commit/651084c8a322b3a19b2bb3e00eee7d4a61d641af/test/test-facet.ts
[ts_range]: https://code.haverbeke.berlin/codemirror/state/src/commit/651084c8a322b3a19b2bb3e00eee7d4a61d641af/test/test-rangeset.ts
[ta_web]: https://code.haverbeke.berlin/codemirror/autocomplete/src/commit/5e4c57ab8d0bfd0a8428c6c129741f4a47faa8fc/test/webtest-autocomplete.ts
[view_release]: https://code.haverbeke.berlin/codemirror/view/commit/139478818ccfd18b2625d3b6a7e5449087065225
[view_compare]: https://code.haverbeke.berlin/codemirror/view/compare/139478818ccfd18b2625d3b6a7e5449087065225...8a90c7f7cd110aab365568221c37a3faa12794b8
[keys_commit]: https://github.com/marijnh/w3c-keyname/commit/5ea93b04bb62230c7de4165e3a9b5c840f05cd44
[keys_source]: https://github.com/marijnh/w3c-keyname/blob/5ea93b04bb62230c7de4165e3a9b5c840f05cd44/index.js
