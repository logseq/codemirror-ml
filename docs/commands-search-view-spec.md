# Commands and Search EditorView integration

The pinned releases are Commands 6.11.2 at
`2d2511920a7201ba65e3a9d86e5bd941aef8dc25` and Search 6.7.3 at
`d1153bef3f36e9576108f928f0bc3251ff7ba4c9`. Use the State integration
defined in [the State specification](commands-search-state-spec.md).

## Commands and input

Run logical commands against the live State and submit their transactions
through EditorView. Use visual cursor and geometry queries for visual commands,
including wrapping, bidirectional text, goal columns, page motion, and atomic
ranges. Honor range direction, cursor association, scroll behavior, read-only
state, and no-op return values. Resolve the default and platform keymaps in
binding order, including scoped panel handlers, platform shortcuts and event
cancellation. Map browser history input into the existing History field and
commands through a typed View event. Keep browser event decoding in Melange
and use equivalent intent events for native hosts.

## Search and goto-line

Search query and panel visibility are part of State. Navigation and
replacement dispatch the same transactions as their State counterparts,
including selection mapping, user events and scroll targets. Use visible
ranges for decorations, preserve upstream overlap and whole-word behavior,
and update when the document, query, selection, or visible ranges change.
Keep match selection, panel-local keyboard shortcuts, focus and query commit
behavior consistent with the pinned Search implementation.

Share Search and goto-line panel control across hosts. The host renders input
controls, reports edits and keyboard events, and applies focus requests.
Retain mounted controls while a panel remains open so transactions preserve
input focus and selection. Goto-line accepts absolute lines, relative lines,
percentages and UTF-16 columns, and uses a centered scroll target on success.

## Verification

Associate cases with pinned upstream registrations. Native and Melange
fake-host tests exercise deterministic motion and transaction behavior.
Record direct browser coverage only for cases that run in Chromium with the
required DOM and geometry. Keep parser-dependent, unported and host-dependent
cases explicit in the parity matrix and coverage ledger.
