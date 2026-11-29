(** Typed panel extensions mounted above or below the editor's scroller. *)

module View = Codemirror_ml_view
module State = Codemirror_ml_state

type t

val create : editor:Dom.element -> t

type panel = {
  dom : Dom.element;
  top : bool;
  mount : unit -> unit;
  update : View.Editor_view.update -> unit;
  destroy : unit -> unit;
}

type constructor = (View.Editor_view.t, panel) View.Panel.constructor

val define : (View.Editor_view.t -> panel) -> constructor
val show_panel : (constructor option, constructor option list) State.Facet.t

val panels :
  (Dom.element View.Panel.config, Dom.element View.Panel.config) State.Facet.t

val extension : t -> State.Extension.t
(** Include once in the editor's extensions alongside its panel facet inputs. *)

val get_panel : View.Editor_view.t -> constructor -> panel option

val covered : t -> Dom.node View.Scroll_layout.covered list
(** Pass [fun () -> covered t] to [Editor_host.bind_retained] to apply internal
    panel bounds when revealing a selection. External containers are excluded.
*)
