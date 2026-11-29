(** Read browser-owned mutations against the retained editable rendering.
    Coordinates use UTF-16 code units. The caller owns focus and transaction
    policy. *)

type t
type positions = { anchor : int; head : int }

type window = {
  from : int;
  to_ : int;
  new_text : Codemirror_ml_state.Utf16.t;
  selection : positions option;
  type_over : bool;
  composition_span_after : Codemirror_ml_view.Input.bounds option;
}
(** [from, to_] refer to the state before the edit. [new_text] represents
    structural line breaks as
    [Codemirror_ml_view.Domchange.line_break_placeholder]. Selection and the
    focused text-node span refer to the document after this replacement. *)

type observation = No_change | Changed of window | Redraw

val create :
  root:Dom.element ->
  render:Editor_render.t ->
  on_pending:(unit -> unit) ->
  t option
(** Create a disconnected observer. [on_pending] runs when the browser delivers
    records. The callback may call [flush] synchronously. *)

val start : t -> unit

val stop : t -> unit
(** Disconnect and discard pending records. *)

val ignore : t -> (unit -> 'a) -> 'a
(** Suspend native observation around renderer writes, preserving records
    already pending. Flush pending user edits before writes that change the
    mapping. *)

val has_pending : t -> bool
(** Inspect queued and not-yet-delivered native records without consuming them.
*)

val flush :
  t ->
  state:Codemirror_ml_state.Editor_state.t ->
  ?selection:Selection.snapshot ->
  unit ->
  observation
(** Drain the records. [Redraw] requests DOM repair without a document edit. Use
    [Editor_render.restore_dom] when declining or unable to commit a mutation. A
    subsequent [Editor_render.update] also repairs dirty nodes. *)

val read_selection : Editor_render.t -> Selection.snapshot -> positions option
(** Read an unchanged DOM selection. Both endpoints must belong to the editor.
*)

val composition_text :
  Editor_render.t ->
  focus:Dom.point ->
  last_after_cursor:bool ->
  (Dom.node * int * int * bool) option
(** Find the live text by the caret. Returns its node, caret offset, UTF-16
    width, and whether it was found on the caret's forward side. *)
