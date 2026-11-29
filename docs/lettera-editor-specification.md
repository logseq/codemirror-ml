# Lettera-like Markdown editor specification

This document defines the first release of the writing app built with LUI and
`codemirror-ml`. The [port specification](specification.md) remains the contract
for CodeMirror compatibility. Product commands and presentation belong to the
app and use the port's extension points.

## 1. Product scope

Ship a focused Markdown editor on Web, macOS, Windows, Linux, iOS/iPadOS and
Android. A writer can open a file, start a draft, write with inline Markdown
styling, inspect exact source, find a passage, and leave with a portable
`.md` file. Core actions work offline. On desktop, a writer can also open an
ordinary local folder and directly edit its Markdown files. All targets have
one private local library for drafts, imported Markdown and recovery.

Lettera's direct-file flow, quiet chrome, single live editing surface and
caret-local syntax reveal set the product reference. Bear's documented
formatting affordances and device-specific input patterns inform touch and
hardware keyboard behavior. Use original product name, copy, icons, colors,
typography and layouts. Reference captures are research evidence only.
[Lettera][lettera] · [Bear editor guide][bear-editor]

The first release excludes Obsidian-style vault semantics, graph views,
backlinks, wiki-link resolution, tags, plugins, daily notes and graph-based
navigation. It also excludes sign-in, cloud sync, collaboration, custom CSS,
tabs, multiple editable views of a file in one process, persistent folding,
typewriter mode, rich clipboard formats, document statistics and PDF/HTML/ePub
export. Rich table editing, attachment management, math and remote embeds
are later features. Managed and desktop-linked documents share one edit
experience.

## 2. Navigation and interaction

Give the editor the main visual and keyboard focus. Put secondary tools in
menus, a transient panel or the sidebar. Use platform file dialogs, text
selection, keyboard conventions and Back behavior.

| Entry or action | Required behavior |
| --- | --- |
| Launch | Restore the last accessible document or show New Document, Open File or Import, and recent items when available. Recover durable drafts before restoring the original selection. |
| New Document | Create a managed untitled document immediately. Start editing with a desktop keyboard, or focus the text predictably when New is an explicit touch action. |
| Open a file | Show the editor with the sidebar hidden. On desktop, picker and OS association accept Markdown. On mobile, support the system picker and file-opening/share route where the OS exposes it. Imported files clearly identify their library destination. |
| Open a folder | Desktop offers an expandable file sidebar rooted at the selected folder. Supported Web/mobile folder import copies Markdown and retains relative paths. If directory selection is unavailable, offer multi-file import. |
| Move between documents | A wide window can show a resizable file sidebar and a single editor. A compact window uses Library → Document with native Back or browser history. Start at an 820-logical-unit breakpoint and collapse earlier if scaled UI cannot fit. Preserve list query, selection and scroll on Back. |
| Edit and format | One obvious Format control opens a short palette and preserves selection. Return focus and selection to the editor after a command or keyboard dismissal. Touch opening an existing file leaves the IME closed until the writer taps the editor. |
| Find and Quick Open | Find searches literal text in the current document, with next, previous and match count. Quick Open matches document names and paths in the current workspace, works by keyboard and touch, and shows the parent path for duplicate names. |
| Outline | A dismissible heading list jumps to the heading in the same editor. Use the existing parse snapshot. No heading folding or persisted outline state at launch. |
| File actions | New, rename and delete managed Markdown documents, with a confirmation before delete. Desktop-linked documents can be opened, edited and exported. Creating, renaming and deleting files in linked folders remain OS operations in v1. |
| Status and settings | Keep chrome quiet during normal editing. Expose save state and actionable failure, reconnect or recovery. Theme, editor text size, and Live/Source mode are discoverable. |

Keep an in-memory selection and scroll anchor when moving between documents.
Persist the last document and enough view state to restore a safe anchor
after relaunch. Persist view metadata separately from document revisions.
Keep one vertical scroll owner for the editor and independent sidebar scroll.
Move focus to Search, Format or Outline only when the user invokes it.

## 3. Live Markdown and exact source

Markdown text is authoritative. Both views use the same editor buffer,
undo history, selection mapping and revision. Live is the default. Source is
a literal plain-text reading and editing mode. It shows every source
character, including delimiters, indentation, fences, links and raw HTML,
with no hiding, glyph substitution or inline widgets. Switching view,
appearance or font size creates no document transaction and keeps a
meaningful visual anchor.

| Construct | Live behavior |
| --- | --- |
| Headings, quotes, lists | Style heading levels, draw quote and list cues, and minimize syntax chrome away from selection. Reveal the corresponding line prefix when the selection enters that block's marker or content line. |
| Emphasis, strong emphasis, inline code, links | Style the semantic span. When a caret or selection enters a token, show both delimiters of the smallest enclosing token. Preserve other rendered constructs on the same line. |
| Fenced code | Give the block a subdued background and monospaced text. Reveal fence markers and info string when its block is active. Wrap text within the editor by default, including code on narrow screens. |
| Task list | Render a check control in Live. Toggle only the Markdown task marker with one undoable edit. Expose checked state and an accessible label. |
| Tables, images, unknown extensions and raw HTML | Keep their source visible and editable, with optional syntax color. The first release renders no HTML, images or embedded web content and issues no document-triggered network fetch. |

- Treat a caret at either edge of a decorated inline token as touching it.
  Reveal relevant matched delimiter pairs for each selected range. With
  nested syntax, show the innermost token first and reveal an outer pair
  when the range crosses that pair's content boundary or intersects its
  markers. This applies to pointer, keyboard and accessibility selection.
- Render valid CommonMark plus GFM task markers. Keep other syntax verbatim.
  Incomplete constructs remain editable; a parser result for an older
  revision cannot hide source on the current revision.
- During IME composition keep the active layout and relevant marker
  visibility stable. Recompute after final commit. A Source toggle queued
  during composition applies afterward. Markers stay selectable, and
  movement across a replaced or hidden marker never traps the caret.
- Clicking the label normally edits within the link. Open a link through
  a platform modifier-click or the accessible Open Link action. Relative
  Markdown links resolve inside the current workspace. Offer ordinary
  external HTTP(S) or mail link hand-off. Missing destinations and paths
  outside the workspace stay editable text. Opening an out-of-scope file
  requires a new user grant through Open File.
- Default Copy copies the exact selected Markdown substring as standard
  plain clipboard text. Provide Copy Plain Text for the visible textual
  selection with parsed styling markers removed. Cut copies exact source;
  paste takes plain text. Clipboard formatting never changes the saved
  document except through the resulting text transaction.

## 4. Typography and editing commands

Use platform system sans for shell controls and a legible original body
face, with Source Sans 3 as the first candidate and a system fallback.
Use IBM Plex Mono or the platform monospace face for code with script-aware
fallbacks. Bundle licensed fonts locally with notices. Target 17 logical
units of base prose size, 1.55 leading and a centered measure near 68
characters at normal size. Use comfortable insets and full available width
on narrow layouts. Expose smaller, larger and reset text size. Respect
Dynamic Type, Android font scale and browser zoom. Derive shell and editor
colors from semantic System/Light/Dark tokens, with contrast for selection,
focus, muted markers and error text.

| Command group | First-release behavior |
| --- | --- |
| Formatting | Bold, italic, heading levels 1–6, link, quote, bulleted list, numbered list, task list, inline code and fenced code. A selection wraps or changes in one transaction. With a caret, inline commands insert paired delimiters and place the caret inside. Link editing preserves the selection and edits label and URL together. |
| Typing | Enter continues list, task and quote structure and exits an empty continuation. A continued task starts unchecked. Preserve ordered-list continuity. Backspace at the empty continuation removes its prefix. Provide a literal newline command. |
| Keyboard | Route common formatting, Find, Quick Open, Save, Source, Undo and Redo through semantic command IDs. Use Command on Apple and Control elsewhere, with platform overrides where the browser or OS owns a shortcut. Bold, italic, link and Find have the conventional primary-modifier B, I, K and F where available. Menus and mobile hardware keyboard help show the effective binding. |
| History | One logical undo per formatting command, task toggle, paste or composition commit. Native undo delegates to codemirror-ml. File deletion, conflict resolution, external reload and UI display choices stay outside text undo. |

## 5. Workspace, storage and import/export

Use a single app-managed library per installation or browser origin and an
optional active linked workspace on desktop. A desktop single linked file can
be opened without a workspace. The managed library owns its committed
document and relative path. A linked document refers to a user-approved
local file and has a separately durable recovery checkpoint.

| Kind | Canonical bytes | Ownership and identity |
| --- | --- | --- |
| Managed | SQLite on native or IndexedDB on Web | Stable `Document_id` plus validated logical relative path. Rename keeps identity. The store enforces path uniqueness and provides compare-and-set revisions. |
| Desktop-linked | User-selected file on a supported local filesystem | Opaque scoped grant and verified source fingerprint. Keep platform path identity inside the adapter. Check identity as well as version so a replacement or rename cannot redirect writes silently. |
| Imported | Same managed store after copying | The source remains independent. Import identifies the destination as Local Library. A valid but colliding relative path gets a deterministic unique suffix and retains the imported bytes. |

Accept UTF-8 Markdown, with optional UTF-8 BOM and either LF or CRLF. Preserve
the BOM setting and line endings on untouched export. Use LF in the editor
with a checked byte/UTF-16 mapping. Uniform line endings retain their style
on edit. Retain the original mixed line endings for untouched export and
ask before normalizing an edited mixed-ending file to LF at its original
path. Reject individual files with invalid UTF-8, invalid paths or
unsupported sizes before committing them. In a folder import, validate each
logical path, skip symlinks and entries outside the selected root, and report
copied files and skipped entries individually.

Export Markdown for the current document through the platform's Save a
Copy, share/export or Download flow, with suggested filename and encoding
preserved. Refuse silent overwrite or use the native overwrite confirmation.
Take the latest finalized editor snapshot for Export, including an
unsaved buffer when the destination store is unavailable. Defer bulk
archive export. Linux/Windows native storage survives WebView origin or
port changes. The Web shell and locally available fonts and parser run
offline after the first successful cache installation. Browser persistence
is requested where supported. Show actionable quota failures.
[Browser storage][web-storage] · [Android file access][android-files]

### Save and conflict invariants

1. Every finalized text change, including undo or redo, advances
   `Edit_sequence`. Selection, decorations and IME provisional text do
   not. Start a session from a versioned committed snapshot and identify
   completions by document ID, editor instance, save operation, and edit
   sequence. Keep one save in flight per document, with an ordered writer
   gate per linked source.
2. Schedule the first durable checkpoint about 500 ms after the latest
   finalized edit, and start an available write within two seconds of
   sustained foreground changes. Time blocked behind an existing operation
   is measured separately. Save Now, document switch and graceful close
   flush pending edits. Backgrounding requests a best-effort flush. An
   app-controlled close waits for the outcome or offers Keep Editing,
   Export Copy or explicit Discard. Forced termination can lose edits
   newer than the last acknowledged checkpoint.
3. A managed commit compares the base revision and writes the confirmed
   snapshot and new revision atomically. A repeated identical save against
   that base is a no-op. A desktop-linked save records the dirty checkpoint
   first, revalidates the expected source fingerprint at write time and
   uses a same-directory atomic replacement on supported local filesystems.
   Use coordinated replacement where available and verify the resulting
   file. A fingerprint check plus rename is not an atomic compare-and-set
   against arbitrary OS writers. On detectable race, unverifiable result
   or unsupported coordination/backend, retain the checkpoint and offer
   Save a Copy. Reject in-place edits on unwritable or currently unsupported
   filesystems.
4. A save acknowledgment updates only its matching instance and revision.
   Newer dirty edits remain dirty and schedule against the newly
   acknowledged base. Write failure retains the latest local session and
   its durable checkpoint, if available. Expose Saving, Saved,
   Draft Saved Locally, or a specific error when these differ in meaning.
   Show Saved for a linked document only after its source write is confirmed.
5. Notifications are advisory. Revalidate source or store revision on
   focus/resume and before save. If a clean open document changes, reload
   with a safe cursor and a fresh undo history. If it is deleted, show
   that state and return to the list on dismissal. If a dirty document
   changes, disappears, or cannot safely be written, preserve its original
   and save the latest local text as a uniquely named managed recovered
   document. Use a stable recovery ID for retries. Open the recovered copy
   after commit, transfer edits which arrived during recovery, and explain
   its destination. If recovery fails, keep the editing buffer and
   offer Export Copy. A lost grant can be reselected explicitly.

Use one editable instance per document within a process. A second open
routes to that instance. Independently opened browser tabs or processes
still use revision checks. Build Quick Open from bounded filename/path
metadata, with incremental enumeration for large folders, stable ranking
and path disambiguation. Keep full-workspace content search and persistent
full-text indexing outside this release. Find and Outline consume the
current buffer.

## 6. Platform delivery matrix

| Platform | Shell and edit surface | File and qualification requirements |
| --- | --- | --- |
| Web | LUI Web/Melange and the port's DOM adapter | IndexedDB library, picker or drop import, Markdown download, cached offline startup after the first visit. Qualify Chromium, Safari and Firefox with keyboard, permission denial and cross-tab recovery. |
| macOS | LUI SwiftUI with an AppKit text surface hosted through a stable extension | Native panels, eligible local files or folders, Finder open and granted sandbox access. Qualify VoiceOver, hardware keys, IME, window resize and installed offline relaunch. |
| Windows | Melange in LUI's distributed WebView2 desktop host | Native document service and file dialogs, OS association and managed recovery in stable app data. Qualify the installed app on Windows with the supported WebView2 runtime, NVDA, input and file locking. |
| Linux | Melange in LUI's distributed WebKitGTK desktop host | Portal or native dialogs, packaged MIME association and stable app data. Qualify the installed app on Ubuntu LTS with WebKitGTK, Wayland and X11, Orca and a supported IME. |
| iOS/iPadOS | LUI SwiftUI with a UIKit text surface and compact navigation or iPad split | Files picker and share import into the library, Files/share export, sandbox recovery. Qualify VoiceOver, touch selection, keyboard insets, iPad multitasking and suspend/resume. |
| Android | LUI Compose with a platform text surface integrated into the Compose extension | Storage Access Framework copy import and document export, app-private recovery. Qualify TalkBack, Gboard CJK composition, activity recreation, hardware keyboard, and system Back with IME present. |

Use the LUI system WebView path for Windows/Linux once the installed app
passes the gates. If it cannot pass a required release scenario, qualify an
Electron container hosting the same LUI/Melange UI and explicit native
storage bridge on that OS. Browser evidence alone cannot qualify a desktop
package. Apple and Android release builds use native input and native
OCaml. The experimental self-drawn LUI backend is outside v1.
[LUI backends][lui-backends] · [LUI desktop host][lui-desktop]

## 7. LUI and codemirror-ml integration

Put the app in a separate downstream project. It owns window and navigation
state, theme, document routes, file grants, persistence, menus and
formatting UX. The port owns the buffer, UTF-16 offsets, change sets,
transactions, selection, history, parsing
interfaces, editor viewport, commands and input ordering. The platform
adapter owns native text-service interaction, measurements, IME provisional
state and accessibility exposure. Declare public OCaml signatures with
abstract IDs, revision and scoped-grant types, exhaustive variants and
`Result.t` for recoverable I/O. Use typed request/response descriptors for
FFI/IPC where they constrain callers. Validate encoded messages at ingress.

Mount one app-owned, versioned LUI extension leaf for the active editor.
Key by editor instance and keep the mount across theme, resize and
presentation changes. Carry only lifecycle, read-only/configuration and
focus state through LUI props. Pass document changes as incremental
transactions over a colocated editor service or a bounded dedicated bridge,
with origin, base edit sequence and mount epoch. Rebase through a verified
mapping or reject stale edits and resynchronize deliberately. LUI uses
typed layout, a shared palette, `reactive` props and keyed rows.

The integration baseline exposes [portable editor state][port-state],
[portable view][port-view], a typed native [host][native-host] with
[input][native-input] and [retained surface][native-surface] contracts, and
[Melange browser primitives][melange]. Build the product adapter on those
contracts and verify actual parser and view support in the
[parity matrix](parity-matrix.md). The port contracts alone do not qualify
the product's LUI mount, Markdown decoration policy or native geometry.

Use LUI Web's extension adapter to mount the Melange editor after attachment
and clean up observers on disposal. Use AppKit `NSTextView`, UIKit
`UITextView` and a Compose-hosted native Android text surface as input and
geometry adapters, with the port as the authoritative editing engine.
Keep provisional marked text in the OS surface. Keep layout and platform
calls on the UI thread, orders and commits on one core scheduler, and
storage and enumeration off the input path. Defer callbacks emitted
during native patch application. On Windows/Linux, route document I/O
through typed commands to a durable native service. The current 1 MiB
bridge message limit and changing loopback origin require bounded transfer
with operation IDs and a native app-data directory.
[LUI Web extension][lui-extension] · [Mobile native dispatch][mobile-dispatch]

### Missing LUI capabilities and proposed upstream PRs

Start with app-level adapters and small integration fixtures. Submit a
generic LUI PR for each confirmed framework gap, with compatibility notes
and platform regression evidence. Product-specific Markdown, picker
workflow and editor business logic remain in the app.

| Candidate upstream PR | Gap and acceptance |
| --- | --- |
| Extension mount lifecycle | Add attach/size/detach notifications only where a retained leaf cannot currently mount reliably. Prove a native editor keeps one stable host through resize and theme change and releases subscriptions, focus and handles on removal. |
| Focus for native extensions | Generalize editor-slot focus request, actual-focus acknowledgment and cancellation across Apple and Android if built-in-only focus blocks the adapter. A stale acknowledgment cannot focus a replaced view. |
| Insets and input geometry | Normalize effective viewport/IME inset observation where needed. A composing caret stays visible across keyboard appearance and dismissal without double-insetting or unwanted scroll. |
| Async desktop dialogs | Add a generic native open/save/folder dialog capability if the desktop host lacks safe main-thread access for product commands. Exercise cancellation and keep app storage grants in the application service. |

Coordinate shared API changes in small independent PRs after reproducing the
gap. Product development can proceed against an app-local adapter while the
generic change is qualified.
[Apple focus contract][lui-focus] · [LUI navigation behavior][lui-navigation]

## 8. Accessibility and text input

- Preserve OS selection handles, native editing menus, dictation,
  autocorrection, key repeat, clipboard and hardware keyboard navigation.
  Give native text services first refusal on composing keystrokes. Queue a
  dependent save, navigation or reconfigure behind the final composition
  result. Composition cancel leaves the committed text intact.
- Validate UTF-16 offsets and surrogate boundaries at host and persistence
  boundaries. Make user-visible movement grapheme-aware. Verify emoji ZWJ,
  combining sequences, CJK marked text, bidi runs, CRLF import and selected
  text around hidden markers.
- Expose an actual editable control to assistive technology. Styling
  markers, task controls, selection, editable source and focus must be
  reachable with the appropriate host semantics. Announce errors and
  final recovery politely. Provide keyboard access to every action and
  visible focus through dialogs, Back and outline jumps.
- Respect high contrast, reduced motion and OS text scale. For touch,
  keep control hit areas at least 44 pt on Apple or 48 dp on Android.
  Keep the caret visible above safe-area and keyboard obstructions.
  Provide predictable selection after returning from a format action.

## 9. Performance and memory budgets

These are release targets, pending measurement. Reuse the port's
[benchmark conventions](benchmark-conventions.md) for core and allocation
counters. Measure app processes and renderer helpers separately as well as
in aggregate. Use a release build, offline fixture, 60 Hz validation and
stock default themes. Pin OS, runtime and physical hardware in the evidence.
Run on a midrange reference class including iPhone 13, Pixel 6a, baseline
M1 Mac, and a four-core/8 GiB Windows/Linux system. Browser measurements
use an isolated profile and subtract the empty-page baseline for memory.
Use the same generated fixture on all targets, with paragraphs, headings,
links, fenced blocks, task lists and Unicode at fixed positions. Record
fixture hashes along with results.

| Workload | Release budget |
| --- | --- |
| Cold launch to editable blank document, offline | p95 ≤ 1.5 s desktop/Web and ≤ 2.0 s mobile. Web measurement uses a previously installed cache. |
| Open a local 1 MiB UTF-8 Markdown file in Live | p95 ≤ 750 ms desktop/Web and ≤ 1.25 s mobile to first edit from an already running shell. Parsing beyond the viewport may continue asynchronously. |
| Typing and scrolling with the 1 MiB document | Input-to-paint p95 ≤ 33 ms, p99 ≤ 50 ms over 1,000 representative edits. During steady scroll p95 frame interval ≤ 33 ms. No single save, parser or search task blocks the UI thread for more than 50 ms. |
| Quick Open after enumerating 10,000 paths | p95 ≤ 150 ms query-to-first-results. Render at most 150 sidebar or results rows at once, including overscan. |
| Recovery checkpoint for a 1 MiB buffer | p95 ≤ 500 ms from write start to durable local acknowledgment on reference storage, excluding the debounce. |
| Memory with one 1 MiB document | Additional resident memory after settling ≤ 24 MiB above an empty editor. Target total ≤ 180 MiB for native shells and ≤ 300 MiB for desktop WebView shells including their helpers. For Web, app/tab incremental memory above an empty page ≤ 100 MiB. |
| Repeated open/edit/close | After 30 switches and a 30-second idle period, retained resident growth ≤ 10 MiB over the initial quiescent one-document case. Release closed surfaces and their observers, parse caches and stale snapshots. |

Report percentiles for at least 30 open/query trials and at least 1,000
typing events per target, with representative Unicode and IME runs
reported separately. Capture heap/retention data at steady state as well as
peak memory. Maintain one active retained editor per window. Bound cached
inactive histories to five recent documents and 16 MiB total, evicting
oldest inactive histories. Cap each history at 500 groups or an 8 MiB
estimated retained edit payload, evicting the oldest groups when necessary.
Keep selection/scroll bookmarks lightweight. Parse and decorate visible
regions first, coalesce selection updates, avoid full-buffer UI patches and
defer unrelated work. Files above 1 MiB through 5 MiB open in Source by
default with an explicit Live option after qualification. Files over 5 MiB
get a clear size error at launch. These limits keep resource use explicit
while preserving the user's original file.

## 10. Implementation and release evidence

1. **Editor contract and fixtures.** Pin the port and LUI revisions.
   Establish shared native/Melange Markdown transactions, selection,
   reveal, source round-trip, undo and UTF-16 fixtures. Build a Web leaf
   and one native leaf early to validate assumptions around the port.
2. **Offline writing slice.** Implement New, type, Find, Save, reopen,
   recover, and export in a shared reducer. Integrate SQLite/IndexedDB and
   bring up the slice on all six target platforms before expanding scope.
3. **Complete launch interactions.** Add scoped desktop file/folder
   opening, import defaults, sidebar, Quick Open, Outline, formatting
   controls, and native-lifecycle polish. Once shared contracts are fixed,
   run independent workstreams for Markdown presentation, shell/navigation,
   storage, browser and DOM, Apple, Android, and Windows/Linux
   qualification. The platform workstreams have separate integration
   surfaces and share the conformance fixtures.
4. **Qualify real hosts.** Run the app gates plus port checks. Resolve
   platform regressions and budget misses before promotion. Record installed
   product version, source revision, host and packaging details.

| Scenario | Required result |
| --- | --- |
| First edit and authoring | Create a document offline. Type and format, continue and exit a list, toggle a task and Undo. Exported bytes contain the expected Markdown. Test untouched LF/CRLF and BOM round-trips. |
| Reveal and exact source | Walk across adjacent and nested styled tokens using arrows, taps and accessibility navigation. Toggle Source with a nonempty selection. Check current ranges, history and bytes. |
| Keyboard and input | Compose Japanese and Chinese with a real IME across a wrap and style boundary. Test cancellation, undo, paste, emoji/combining text, RTL movement, dictation where available, and screen-reader selection with the keyboard visible. |
| Navigation and appearance | Open a nested workspace or supported folder import, Quick Open duplicate names, Find, Outline jump and Back. Confirm sidebar/list restoration and active document identity during a resize, rotation, theme switch and large text. |
| Save and recovery | Force quit after durability acknowledgment, retry a quota or disk error, simulate a competing writer and deletion, and deliver a stale acknowledgment after switching documents. Verify recovery is durable, original data survives the tested conflict, and status matches the committed revision. |
| Provider and packaging | Test import cancel, permissions denied, revoked grant, source under an unsupported filesystem, and offline relaunch. Verify desktop-installed file association and dialogs, iOS Files/share, Android SAF and browser download. |
| Scale | Supply raw timing and memory results for the budgets, plus native and Melange trace fixtures. Repeated-open sessions must release detached surfaces. |

Each target's evidence includes light and dark screenshots of the writing
surface in Live and Source, narrow/expanded layouts where supported, and a
visible recovery or conflict state. Include one annotated recording per
target of open, format, edit with real IME, navigate, save,
force-close/recover and export.
For UI changes affecting iOS and Android, attach separate recordings in the
eventual PR description. Use separate screen-reader notes or evidence and
actual packaged Windows/Linux builds. Use original Markdown fixtures and
capture only the app under development for release artifacts.

Run the port's `dune build @all`, `dune runtest` and
`dune build @melange-tests` checks for changes to this repository.

## 11. Research and decisions

The shell study established the six backend routes and the focus, extension,
and persistence boundaries. The workspace study advocated a managed
offline library and durable conflict copies. Desktop in-place editing is
included because directly opening a file is central to the Lettera
workflow. Managed copy import is the first-release decision on mobile
and Web, even when a host can expose durable writable grants.

The macOS Lettera beta 1.0.0 (4925) research observed local marker reveal,
in-place formatting, list continuation, native text menus, an outline
and the same Markdown on disk. Those observations are macOS-specific.
Bear's published documentation informed touch formatting and typography.
Use names/paths for Quick Open plus current-document Find, and Markdown
as the sole export. Keep rich tables, wiki links, tabs, sync and in-place
mobile/Web editing out of v1. Cosmetic behaviors are subject to
input fidelity, durability and accessibility gates on every host.
[Lettera introduction][lettera-launch] · [Bear typography][bear-type]

[lettera]: https://lettera.md/
[lettera-launch]: https://blog.bear.app/2026/06/introducing-lettera-a-native-markdown-editor-for-mac-now-in-beta/
[bear-editor]: https://bear.app/faq/how-to-use-bears-editor/
[bear-type]: https://bear.app/faq/typography-options/
[web-storage]: https://developer.mozilla.org/en-US/docs/Web/API/StorageManager
[android-files]: https://developer.android.com/training/data-storage/shared/documents-files
[lui-backends]: https://github.com/logseq/lui/blob/7eaa9bf6b9b36ce41407d4369d33f2fc7d07392c/README.md
[lui-desktop]: https://github.com/logseq/lui/blob/7eaa9bf6b9b36ce41407d4369d33f2fc7d07392c/platform/desktop/README.md
[lui-extension]: https://github.com/logseq/lui/blob/7eaa9bf6b9b36ce41407d4369d33f2fc7d07392c/platform/web/melange/core/lui_web_types.ml#L5-L16
[lui-focus]: https://github.com/logseq/lui/blob/7eaa9bf6b9b36ce41407d4369d33f2fc7d07392c/platform/apple/Sources/LUIAppleBackend/LUIHostFocus.swift#L26-L87
[lui-navigation]: https://github.com/logseq/lui/blob/7eaa9bf6b9b36ce41407d4369d33f2fc7d07392c/src/lui_navigation.mli
[mobile-dispatch]: https://github.com/logseq/mobile/blob/f60b6e192c2f89acaa33781dde557865be9bba0f/android/app/src/main/kotlin/com/logseq/logseq/runtime/LogseqRuntime.kt#L388-L405
[port-state]: ../packages/state/codemirror_ml_state.mli
[port-view]: ../packages/view/codemirror_ml_view.mli
[native-host]: ../platform/native/host.mli
[native-input]: ../platform/native/input.mli
[native-surface]: ../platform/native/surface.mli
[melange]: ../platform/melange/codemirror_ml_melange.mli
