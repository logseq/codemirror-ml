# Commands State history adapter

The upstream baseline is `@codemirror/commands` 6.11.2 at
[`2d2511920a7201ba65e3a9d86e5bd941aef8dc25`](https://code.haverbeke.berlin/codemirror/commands/src/commit/2d2511920a7201ba65e3a9d86e5bd941aef8dc25/src/history.ts).

`Codemirror_ml_commands.History` owns the typed history field.
`Codemirror_ml_commands.State_history` shares its field, configuration,
isolation annotation, and effect-inversion facet. Multiple calls combine
their configuration using `History.combine_config`. The field reads the
resulting state's configuration and the starting state's ordered effect
inverters, as upstream does. Each inverter receives the actual transaction and supplies effects
in the starting document's coordinates.

The field consumes State's timestamp, user event, and add-to-history
annotations, as well as the adapter's `isolate_history` annotation. State owns
the clock, which defaults to zero. Hosts should provide millisecond timestamps
through the State clock or the explicit transaction time annotation. The
existing grouping and isolation rules use the timestamps directly.

Transactions with `add_to_history = false` map the existing history through
the transaction's changes. The production algebra uses State's change,
selection, and effect maps with upstream association and ordering. This
preserves local history and remaps both branches across remote edits.

`State_history.undo` and `State_history.redo` return the transaction produced
by the corresponding `History` command, when available.
They are unavailable without a recorded event or in read-only state. A replay
transaction carries the undo or redo user event, requests scrolling, and
bypasses change and transaction filters. The field consumes its private typed
replay annotation using the actual transaction so replay results are available
to other State extensions, including collaboration. `History` also provides
selection undo and redo, depth queries, and the State field JSON codec.

Acceptance includes the existing Commands history traces, plus direct State
integration assertions for grouping and isolation, mapped undo/redo through
remote edits, effect replay, and the returned transaction's dispatch contract.
Run the shared tests on native OCaml and Melange. View event handling belongs
to the host adapter.
