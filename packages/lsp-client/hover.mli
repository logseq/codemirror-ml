(** LSP hover tooltips driven by the editor host's pointer hit testing. *)

type pointer =
  | Document of int
  | Tooltip
  | Outside
      (** [Document] carries a UTF-16 offset. [Tooltip] keeps an open tooltip
          visible while the pointer is over it. [Outside] ends the hover. *)

val pointer_event : pointer Codemirror_ml_view.View_event.key
(** Deliver through [Editor_view.handle_event] when the pointer moves or leaves.
    The host determines the hit and accounts for tooltip bounds. *)

val hover_tooltips :
  ?hover_time_ms:int -> unit -> Codemirror_ml_state.Extension.t
(** Query the server after the pointer settles (300 ms by default). Hide the
    tooltip when the document changes. *)
