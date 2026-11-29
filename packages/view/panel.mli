(** Panel constructor identity, ordering and viewport occlusion. *)

type placement = Top | Bottom
type ('context, 'panel) constructor

val define : ('context -> 'panel) -> ('context, 'panel) constructor

type ('context, 'panel) t

val empty : ('context, 'panel) t

val find :
  ('context, 'panel) t -> ('context, 'panel) constructor -> 'panel option

type 'panel membership = {
  top : 'panel list;
  bottom : 'panel list;
  added : 'panel list;
  retained : 'panel list;
  removed_top : 'panel list;
  removed_bottom : 'panel list;
}

val reconcile :
  context:'context ->
  placement:('panel -> placement) ->
  ?update:('panel -> unit) ->
  ('context, 'panel) t ->
  ('context, 'panel) constructor option list ->
  ('context, 'panel) t * 'panel membership
(** Ignore absent constructors, preserve facet order within each group, and
    retain panels by constructor identity. Call [update] before reading a
    retained panel's placement. The host can then remove departed panels, sync
    both groups, and mount additions. *)

type 'container config = {
  top_container : 'container option;
  bottom_container : 'container option;
}

val combine_config : 'container config list -> 'container config
(** Select the first supplied override per group. *)

type 'owner surface = Editor of 'owner * Scroll_layout.rect | External

val covered_margins :
  top:'owner surface option ->
  bottom:'owner surface option ->
  'owner Scroll_layout.covered option
(** Only panel groups inside the editor occlude its scrollable viewport. *)
