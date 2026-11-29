# Native Merge host specification

The companion library `codemirror-ml.native-merge` binds the portable
`@codemirror/merge` 6.13.0 port to `Host`, `Editor_host`, and `Surface`.
Shared Merge code owns chunks, editor synchronization, commands, spacer
calculation, and the policy for visible split revert controls.

## Unified and split mounting

- Unified mounting accepts an already configured state and installs the
  retained renderer without rebuilding or replacing the initial state.
- Split mounting accepts one native host per logical side, possibly with
  different toolkit types. The outer host supplies frame scheduling,
  document/scroller geometry, pane orientation, and control reconciliation.
  Reordering panes preserves their logical identity. The outer host places
  and activates the supplied controls and owns the containing layout.
- Hosts provide normal measured content geometry, vertical scrolling,
  and invalidation events through the existing native interfaces. The
  outer split layout supplies the shared vertical scroll container and
  includes it among each pane's scroll targets. Both panes report their
  own content origin and measured block rectangles to the View host.
- Destroying a unified editor or split merge drops retained nodes, input
  subscriptions, and action access. Split teardown also releases the
  containing layout through its supplied callback.

## Retained surfaces

- A Merge widget becomes one typed custom native node. The application
  renderer receives the portable tree with UTF-16 text, tags, attributes,
  event callbacks, and lazy reveal content. It maps these into its toolkit,
  displays reveal content on activation, and uses each callback's boolean
  result as its handled status.
- The action resolves the widget position from its retained tile at
  activation. Equal widgets may retain a surface node as their positions
  move. Changed widget descriptions get fresh nodes. Actions from detached
  widgets and destroyed editors return false.
- A separate lane in the before-gutter surface publishes changed-line
  markers and widget marker classes, including removed blocks. Its rows
  use the view's viewport and measured block geometry. The lane is in
  document coordinates and the toolkit scrolls it with the content.
  The toolkit reserves four local units for the lane, including the
  one-unit leading inset, and realizes the supplied marker classes.
  Disabled Merge gutters remove the lane. Reconciliation reuses rows and
  skips unchanged surface writes. Processing is bounded by the rendered
  viewport and leaves the shared diff and chunk update path intact.

Toolkit integration provides visuals, themes, native button and
keyboard/accessibility behavior, and geometry derived from real layout.
Reference-host verification covers surface lifecycle and actions with
typed geometry. Browser CSS, DOM events/focus, and SDL rendering and event
routing require their own host verification.
