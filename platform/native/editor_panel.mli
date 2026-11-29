(** Panel lifecycles backed by the native host's retained surface slots. *)

module View = Codemirror_ml_view
module State = Codemirror_ml_state

module Make (Node : sig
  type t
end) : sig
  type node = Node.t
  type t

  val create : ('custom, node) Surface.t -> t

  type panel = {
    dom : node;
    top : bool;
    mount : unit -> unit;
    update : View.Editor_view.update -> unit;
    destroy : unit -> unit;
  }
  (** Panel creators own their node handles. The manager attaches and detaches
      them, and calls [destroy] before detachment. *)

  type constructor = (View.Editor_view.t, panel) View.Panel.constructor

  val define : (View.Editor_view.t -> panel) -> constructor
  val show_panel : (constructor option, constructor option list) State.Facet.t
  val panels : (node View.Panel.config, node View.Panel.config) State.Facet.t

  val extension : t -> State.Extension.t
  (** Include once in the editor's extensions alongside its panel facet inputs.
  *)

  val get_panel : View.Editor_view.t -> constructor -> panel option

  val covered : t -> node View.Scroll_layout.covered list
  (** Pass [fun () -> covered t] to the native editor host to apply internal
      panel bounds when revealing a selection. External containers are excluded.
  *)
end
