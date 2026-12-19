# Commands, history, and search State integration

This slice targets Commands 6.11.2 (`2d2511920a72`) and Search 6.7.3
(`d1153bef3f36`) against the production State package. The pinned
[inventory](research/commands-search-port-inventory.md) defines the existing
pure planners and the upstream cases.

## Commands

State-only commands consume `Editor_state.t` and produce real transactions
through `Editor_state.command`. Use `change_by_range` for per-range edits so
each replacement and resulting cursor are rebased consistently. Preserve
selection direction, association, and main range as the upstream command does.
Preserve each command's upstream read-only guard, along with its no-op,
user-event, selection, and scroll-request behavior. Language-dependent plans
can receive an indentation service. Visual movement, key handling, and custom
view atomic ranges belong to their view integration.

## History

Install history through a State extension. Store persistent history in a
typed State field, combine configuration and effect inverters through facets,
and carry isolation and replay through typed annotations. Use production
change sets and descriptions for inversion, composition, and rebasing. Use the
transaction that State resolves, including its annotations and selection
filter result, as the update source. Match upstream edit and selection undo
commands, filtering, read-only behavior, depth queries, and field JSON shape.
Persist only upstream's serialized fields. Reuse State codecs for changes,
mappings, and selections.

## Search

Use production UTF-16 documents as a search source. Keep logical line bounds
separate from line content for regex cursor progression. Provide an editor
environment using shared NFKD, lowercase, grapheme boundaries, and State
character classification. Preserve custom query predicate inputs and
positions. Provide typed search query effects and State transactions for
match navigation, match selection, and replacements. A replacement inserts
text according to the active State line separator and maps the following
match from original document positions. Preserve upstream match ordering,
wraparound, no-op and read-only behavior. The existing typed regexp engine
boundary remains usable by both runtimes. Panels, announcements, view
highlighting, and viewport scrolling require their view integration.

## Verification

Port runnable cases to production State on both backends, including actual
history replay, effects, and State JSON round trips. Exercise overlapping
multi-selection edits, selection mapping, and UTF-16 offsets with surrogate
splits. Document coverage per upstream suite and remaining dependencies in
the parity matrix. Measure representative long-document search and grouped
editor operations. Local changes must share unchanged document structure,
and cursor scans must avoid flattening a document just to read a bounded
range. Run `dune build @all`, `dune runtest`, and
`dune build @melange-tests` with the pinned OCaml 5.5.2 toolchain.
