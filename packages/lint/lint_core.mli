(** Backend-neutral lint diagnostics and content markers. Positions are UTF-16
    code-unit offsets into the editor's logical document. *)

type severity = Hint | Info | Warning | Error

val severity_weight : severity -> int
val severity_name : severity -> string

type range = { from : int; to_ : int }
type id

val equal_id : id -> id -> bool
val id_key : id -> string
(** Stable unique key for a diagnostic's lifetime. *)

type 'view action = {
  name : string;
  button_class : string option;
  apply : 'view -> range -> unit;
}
(** [button_class] is upstream's action [markClass]. The callback receives
    the latest resolved range and the adapter's typed view context. *)

type ('view, 'node) diagnostic = private {
  id : id;
  original : range;
  severity : severity;
  message : string;
  mark_class : string option;
  source : string option;
  render_message : ('view -> 'node) option;
  actions : 'view action list;
}

type create_error = Invalid_range

val create :
  ?mark_class:string ->
  ?source:string ->
  ?render_message:('view -> 'node) ->
  ?actions:'view action list ->
  severity:severity ->
  message:string ->
  range ->
  (('view, 'node) diagnostic, create_error) result
(** Creates a fresh identity. Reuse the returned value to publish the same
    diagnostic again. Reported ranges must have nonnegative, ordered endpoints.
    Bounds relative to a particular document are handled at publication. *)

val create_reported_point :
  severity:severity -> message:string -> int -> ('view, 'node) diagnostic
(** Creates a point diagnostic at an upstream-reported offset, preserving
    negative offsets when the reporting protocol uses them. *)

type document = {
  length : int;
  is_line_break : int -> bool;
}
(** A view of the logical document. [is_line_break] is queried only at valid
    code-unit offsets, and is true for CodeMirror Text's line separators.
    The projection can represent arbitrary code units, including lone surrogates. *)

type marker_kind =
  | Point
  | Mark of { inclusive_end : bool; classes : string list }

type ('view, 'node) marker = {
  span : range;
  kind : marker_kind;
  strength : severity;
  members : ('view, 'node) diagnostic list;
}

type ('view, 'node) resolved = {
  diagnostic : ('view, 'node) diagnostic;
  current : range;
}

type ('view, 'node) t

val empty : ('view, 'node) t

val replace :
  ?marker_filter:(('view, 'node) diagnostic list -> ('view, 'node) diagnostic list) ->
  document:document ->
  ('view, 'node) diagnostic list ->
  ('view, 'node) t
(** Publishes diagnostics for the supplied document, retaining original ranges.
    The content marker filter runs before the stable sort and segmentation. *)

val markers : ('view, 'node) t -> ('view, 'node) marker list
(** Materializes all markers in document order. At the same start, points
    precede marks. *)

val between :
  ('view, 'node) t -> from:int -> to_:int ->
  (('view, 'node) marker -> bool) -> unit
(** Visits intersecting markers in layer order, pruning untouched subtrees.
    Returning [false] stops the traversal. *)

val diagnostic_count : ('view, 'node) t -> int
(** Counts markers, matching CodeMirror's decoration-set size. *)

type association = Before | After
type range_touch = Untouched | Touched | Covered

type position_map = {
  map_pos : association -> int -> int;
  track_deleted : association -> int -> int option;
  touches_range : range -> range_touch;
}
(** Projections of the same change description with CodeMirror's [Simple] and
    [TrackDel] modes. [Before] and [After] mean association [-1] and [+1]
    respectively. [TrackDel] returns [None] only for positions strictly inside
    a deleted or replaced range. [touches_range] includes edits at both
    boundaries. [Untouched] means the entire range shifts by a constant offset
    and [Covered] means a single change strictly covers both endpoints. *)

val map : position_map -> ('view, 'node) t -> ('view, 'node) t
(** Maps the existing markers. Mark starts associate after edits, while mark
    ends follow [inclusive_end]. Point widgets associate before edits with
    deletion tracking. The mapped markers keep their original memberships.
    Untouched subtrees are shared, with a single offset for any displacement. *)

val iter : ('view, 'node) t -> (('view, 'node) resolved -> unit) -> unit
(** Reports each diagnostic when it leaves the consecutive marker memberships.
    Its current range is projected from those markers, so a newline-only
    diagnostic rendered as a single point has an empty current range. *)

val find : ?id:id -> ?after:int -> ('view, 'node) t -> ('view, 'node) resolved option
(** CodeMirror's diagnostic lookup. Starts at any marker ending at or after
    [after] (default [0]). Without [id], it follows the first member until
    encountering an eligible marker without that member. With [id], it skips
    eligible markers that lack the requested diagnostic. *)

val resolve_action :
  ('view, 'node) t -> id -> index:int -> ('view action * range) option
(** Resolves a zero-based action index against the current markers. The caller
    can run the returned callback with its view and this current range. *)

val next : selection:range -> ('view, 'node) t -> ('view, 'node) resolved option
(** Finds the next diagnostic, wrapping unless the first range is selected. *)

val previous : selection:range -> ('view, 'node) t -> range option
(** Finds the previous marker, matching the upstream command's segment-based
    lookup and wrap behavior. *)
