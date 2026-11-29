(* Port of ViewUpdate from CodeMirror View's extension.ts, MIT. *)

module State = Codemirror_ml_state

type flags = {
  focus : bool;
  height : bool;
  viewport : bool;
  viewport_moved : bool;
  geometry : bool;
}

let no_flags =
  {
    focus = false;
    height = false;
    viewport = false;
    viewport_moved = false;
    geometry = false;
  }

let union a b =
  {
    focus = a.focus || b.focus;
    height = a.height || b.height;
    viewport = a.viewport || b.viewport;
    viewport_moved = a.viewport_moved || b.viewport_moved;
    geometry = a.geometry || b.geometry;
  }

type 'view t = {
  view : 'view;
  start_state : State.Editor_state.t;
  state : State.Editor_state.t;
  transactions : State.Transaction.t list;
  changes : State.Change_set.t;
  flags : flags;
}

let create ~view ~start_state ~state ~transactions ~changes ~flags =
  { view; start_state; state; transactions; changes; flags }

let view t = t.view
let start_state t = t.start_state
let state t = t.state
let transactions t = t.transactions
let changes t = t.changes
let doc_changed t = not (State.Change_set.is_empty t.changes)

let selection_set t =
  List.exists
    (fun tr -> Option.is_some (State.Transaction.selection tr))
    t.transactions

let focus_changed t = t.flags.focus
let height_changed t = t.flags.height
let viewport_changed t = t.flags.viewport
let viewport_moved t = t.flags.viewport_moved
let geometry_changed t = doc_changed t || t.flags.geometry || t.flags.height
let is_empty t = t.transactions = [] && t.flags = no_flags
