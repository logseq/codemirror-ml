module Tip = Codemirror_ml_view.View_host.Tooltip_surface
(** Native realization of the shared tooltip surface. *)

type ('custom, 'node) keys

val keys : unit -> ('custom, 'node) keys
val content : ('custom, 'node) keys -> 'custom -> Tip.content
val parent : ('custom, 'node) keys -> 'node -> Tip.payload
val contains : ('custom, 'node) Surface.t -> 'node -> 'node -> bool

val make :
  ('custom, 'node) keys ->
  ('custom, 'node) Host.t ->
  Tip.t * ('node -> Tip.node)
