# Editor view core and rendering specification

The behavioral reference for this slice is the CodeMirror View 6.44.2
release at [139478818ccfd18b2625d3b6a7e5449087065225](https://code.haverbeke.berlin/codemirror/view/commit/139478818ccfd18b2625d3b6a7e5449087065225).
The shared OCaml library runs on native and Melange. The platform libraries
translate their existing typed surface, geometry, scheduling and input
interfaces into the shared view's callbacks.

## Host interaction

- Run browser input preparation and composition routing before delivering
  content events to view plugins. Run built-in editing behavior only for
  events that remain uncanceled. Use one scoped keymap dispatcher for content
  shortcuts, panel controls, and synthetic browser editing keys. Browser
  undo and redo events expose typed history payloads on the same cancelable
  event delivered to input plugins.
- Paste exposes the host's plain text and URI list through
  `View_event.paste` on that same cancelable event. The payload precedes
  editor clipboard filters and default insertion.
- Retain panel controls, completion and lint overlays, and document widgets
  by typed identity. Route browser overlay actions alongside document input
  and preserve selection and composition during unrelated presentation
  updates. Native overlay and widget patches use the existing retained
  surface lifecycle, including cleanup on configuration changes and disposal.
- While the browser owns a composition, validate its text against the
  post-edit UTF-16 document and retain the active text node, line and inline
  ancestor elements. Include inline wrappers introduced by the browser.
  Reconcile decorations on either side and keep the logical marks up to date
  outside the composing span. Application edits overlapping that span or
  explicit selection changes release its DOM protection. When composition
  ends, reconcile the affected span against current decorations.

## Editor lifecycle

- A view owns one current immutable `Editor_state.t`. A construction state
  takes precedence over a state configuration. Dispatch accepts transaction
  specs or a sequential batch of transactions. Every transaction must start
  from the preceding state instance. Validate the chain before publishing any
  state or side effects. A dispatch override receives the view and resolved
  transaction batch and can call the default update explicitly.
- A view update exposes the start and final state, original transactions,
  composed change set, and flags for explicit selection, document, focus,
  height, geometry and viewport changes. During callbacks, reading the view
  returns the new state. A viewport that only moved through change mapping
  sets viewport-changed without setting viewport-moved.
- Resolve plugins in facet order by generative identity. The first argument
  for each plugin wins. Reconfiguration retains existing instances by
  identity, destroys removed instances, and creates added instances. Looking
  up an uninitialized or pending plugin brings it up to date before returning
  its typed value. Guard construction against recursive lookup and clear
  pending updates before calling client code. Isolate throwing plugins and
  report through the exception sink.
- Run plugin updates before document reconciliation, document-view
  callbacks after it, and update listeners after the view returns to idle.
  Reject direct nested state updates during the read and write phases.
  State replacement reinitializes the view's document and plugins so
  instances cannot retain references to the old configuration. Destruction
  is idempotent and cancels queued measurement and releases owned resources.
- A measurement request retains its private result type between read and
  write. Run all reads before any writes. A request with the same key
  replaces the earlier request in its original queue position. Requests
  queued during callbacks are processed in a later pass. A synchronous
  geometry query may flush pending measurements while the view is idle.

## Layout and retained document

- `View_state` owns state decoration, sparse height-map state and measurement
  feedback. Use static decorations for vertical layout and map the previous
  viewport through document edits before applying the viewport margin policy.
  Visible ranges omit large replaced and virtualized content. Keep the
  primary selection endpoints materialized in separate render windows when
  necessary. Geometry reads identify their coordinate space and distinguish
  precise from estimated results.
- `Doc_view`, `Build_tile` and `Tile` represent line, text, marks, widgets,
  replacement and gap fragments with UTF-16 offsets and retained handles.
  Build only rendered intervals. Preserve widgets and unaffected tiles
  across edits when their render descriptions match. Try widget update for
  compatible changes, and destroy a mounted widget exactly once when it
  leaves the tree. Extract text as UTF-16 slices so a lone surrogate survives
  both materialization and mapping.
- Keep layer order, panel and gutter ordering, scroll targets, selection
  geometry and widget data typed. Layout-independent scroll policies consume
  client-space rectangles and can request host scrolling. Font shaping,
  clipping, DOM ranges, focus, IME and platform event behavior remain bound
  to the corresponding host APIs.
- Retain the persistent text and height map across updates. Avoid flattening
  the document or scanning all decorations for a small visible window.
  Local edits should do work proportional to changed and visible content,
  plus tree traversal. Comparison and reconciliation must avoid all-pairs
  matching in the render and plugin hot paths.

## Verification

Share deterministic OCaml tests across native and Melange. Preserve the
assertions of each upstream case that is exercised without a real browser.
Track partial assertions, supplemental regressions and browser coverage
separately in the parity matrix. Prove retained identity, lifecycle order,
measure phase isolation and work bounded by rendered content with
deterministic host observations.

## Browser and rendering follow-up

- Tooltip sources contribute EditorView state or delayed hover results at a
  UTF-16 range. Preserve source order, range mapping, cancellation on leave or
  disposal, and identity of unchanged tooltip views. Measure anchor and
  tooltip bounds before writing placement. Scope DOM handlers, timers and
  positioning to the owning editor and use equivalent typed Native events
  and measurements.
- Validate browser coordinate and direction queries against actual text,
  wrapping, widget boundaries, and CSS direction. Browser attachment,
  shadow-root styling, and selection geometry use the existing DOM host.
  Composition, clipboard and command or search panels are separate slices.
- Compile editor themes once when creating their extensions. Scope each
  theme to its own class and base theme rules to the editor's default or
  light/dark classes. Apply styles in extension precedence order within
  the editor's DOM root. Reconfiguration changes the wrapper classes and
  mounts newly applicable styles without touching other editors' wrappers.
  An external tooltip container receives the owning editor's theme classes
  at creation and when the theme changes.
- Reuse unaffected retained render intervals across document and decoration
  changes. Rebuilding one interval must preserve the positions, mappings and
  widget lifetimes of the others. Reuse requires equivalent rendering inputs,
  including precedence, crossing marks and wrappers, and line boundaries.
- Track every newly executable upstream registration by its pinned ID,
  actual target, and assertion scope. Compare retained rendering with a full
  rebuild and measure allocations on the same edit workload.
