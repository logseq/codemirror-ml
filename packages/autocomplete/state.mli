(** Editor-neutral completion result state, ranking, and application. *)

open Completion

type ('state, 'view, 'node, 'changes) active_result

val receive :
  activation:activation ->
  query_pos:int ->
  ('state, 'view, 'node, 'changes) source_result ->
  ('state, 'view, 'node, 'changes) active_result

val active_range : ('state, 'view, 'node, 'changes) active_result -> int * int
val active_result :
  ('state, 'view, 'node, 'changes) active_result ->
  ('state, 'view, 'node, 'changes) source_result

type ('state, 'view, 'node, 'changes) active =
  | Inactive
  | Pending of activation
  | Ready of ('state, 'view, 'node, 'changes) active_result

type interaction = Typing of { activate : bool } | Backspace | Reset of { activate : bool } | Other
type association = Default_association | After
(** [Default_association] uses CodeMirror's default position bias (-1).
    [After] follows replacement text at insertion points (+1). *)

type ('state, 'changes) transaction =
  { state_after : 'state
  ; cursor_before : int
  ; cursor_after : int
  ; changes : 'changes
  ; doc_changed : bool
  ; interaction : interaction
  ; slice : 'state -> from:int -> to_:int -> text
  ; map_pos : association -> int -> int
  ; touches : from:int -> to_:int -> bool
  }
(** [touches] and [map_pos] interpret their arguments in the coordinate space
    of the start document. [slice] reads the post-transaction document.
    Both cursor positions are the ordered starts of the main selection. *)

val update_active :
  ('state, 'changes) transaction ->
  ('state, 'view, 'node, 'changes) active ->
  ('state, 'view, 'node, 'changes) active
(** Per-source update before explicit start, close or publication effects.
    A ready result can be replayed through this function on query completion.
    The host classifies picked-completion activation as [Reset {activate=true}]. *)

val clear_unmatched :
  has_dialog:bool ->
  ('state, 'view, 'node, 'changes) active list ->
  ('state, 'view, 'node, 'changes) active list
(** Once the dialog is closed and all queries have settled, discard the
    remaining ready results. Pending sources leave the list alone. *)

val needs_rerank :
  selection_set:bool ->
  published:bool ->
  touches:(from:int -> to_:int -> bool) ->
  previous:('state, 'view, 'node, 'changes) active list ->
  current:('state, 'view, 'node, 'changes) active list ->
  bool
(** The state field rebuilds its dialog on explicit selection, publication,
    a change touching a current result span, or a change in the ordered
    identities of ready results. A range shifted by an unrelated edit can
    reuse the previous ranking. *)

type ('source, 'state, 'view, 'node, 'changes) input =
  { source : 'source; result : ('state, 'view, 'node, 'changes) source_result; pattern : text }

type ('source, 'view, 'node) ranked =
  { completion : ('view, 'node) t
  ; source : 'source
  ; highlights : Filter.span list
  ; score : float
  }

val rank :
  unicode:Filter.unicode ->
  strict:bool ->
  compare_completions:(('view, 'node) t -> ('view, 'node) t -> int) ->
  ('source, 'state, 'view, 'node, 'changes) input list ->
  ('source, 'view, 'node) ranked list
(** Use a host locale comparator over [sort_label] for the upstream default.
    Options and custom apply callbacks retain identity. Like upstream, ranking
    raises when comparing two dynamic sections without any filtered dynamic
    score. *)

val apply_to_range :
  view:'view ->
  insert:(text -> from:int -> to_:int -> picked:('view, 'node) t -> unit) ->
  ('view, 'node) t ->
  from:int ->
  to_:int ->
  unit
(** String apply uses [insert] with the picked completion. Custom apply
    owns dispatch and is responsible for the picked annotation. *)

type editor_active =
  ( Codemirror_ml_state.Editor_state.t,
    Codemirror_ml_view.Editor_view.t,
    Codemirror_ml_view.Overlay.node,
    Codemirror_ml_state.Change_desc.t )
  active

type active_source = private { source : editor_source; value : editor_active }
type editor_state

type dialog = private {
  id : string;
  anchor : int;
  above : bool;
  options :
    ( int,
      Codemirror_ml_view.Editor_view.t,
      Codemirror_ml_view.Overlay.node )
    ranked
    array;
  completions : editor_completion list;
  selected : int option;
  disabled : bool;
  opened_at : float;
}
(** Treat [options] as immutable. Its identity survives selection changes and
    edits that only move the anchor. [id] is stable for the field's lifetime. *)

val field : editor_state Codemirror_ml_state.State_field.t
val get : Codemirror_ml_state.Editor_state.t -> editor_state option
val dialog : Codemirror_ml_state.Editor_state.t -> dialog option
val active_sources : editor_state -> active_source list
val find_source : editor_state -> int -> active_source option
val has_active : editor_state -> bool

type editor_update

val interaction : Config.t -> Codemirror_ml_state.Transaction.t -> interaction

val editor_update :
  Config.t -> Codemirror_ml_state.Transaction.t -> editor_update

val update_editor_active :
  editor_update -> id:int -> editor_active -> editor_active

val publish :
  ?compare_text:(int array -> int array -> int) ->
  time:float -> (int * editor_active) list -> Codemirror_ml_state.State_effect.t

val completion_status :
  Codemirror_ml_state.Editor_state.t -> [ `Active | `Pending ] option

val current_completions :
  Codemirror_ml_state.Editor_state.t -> editor_completion list

val selected_completion :
  Codemirror_ml_state.Editor_state.t -> editor_completion option

val selected_completion_index : Codemirror_ml_state.Editor_state.t -> int option
val set_selected_completion : int -> Codemirror_ml_state.State_effect.t
