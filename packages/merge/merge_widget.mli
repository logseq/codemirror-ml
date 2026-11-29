(** A portable widget description that retained hosts can mount and update. *)

module State = Codemirror_ml_state
module View = Codemirror_ml_view

type action = View.Editor_view.t -> pos:int -> bool
(** Use the widget's current document position. Return true to prevent the
    event's default action. *)

type node =
  | Text of State.Utf16.t
  | Element of {
      tag : string;
      attributes : (string * string) list;
      children : node list;
      on_mouse_down : action option;
      on_click : action option;
    }
  | Reveal of { placeholder : node; content : unit -> node list }
      (** Replace a placeholder with the lazily built children on activation. *)

val element :
  ?attributes:(string * string) list ->
  ?on_mouse_down:action ->
  ?on_click:action ->
  string ->
  node list ->
  node

val widget :
  ?estimated_height:float ->
  ?gutter_class:string ->
  node ->
  View.Decoration.Widget.t

val describe : View.Decoration.Widget.t -> (node * string option) option
(** Recover the contents and optional marker class for the widget's gutter row.
*)
