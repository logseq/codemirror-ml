(** Reconcile a logical CodeMirror document with an editable host tree. *)

type 'node host = {
  key : 'node -> int;
  create_node : Tile.content -> 'node;
  update_node : 'node -> Tile.content -> unit;
  set_children : 'node -> 'node list -> unit;
  mount_widget : block:bool -> Decoration.Widget.t -> 'node;
  update_widget :
    'node -> previous:Decoration.Widget.t -> Decoration.Widget.t -> bool;
  destroy_widget : 'node -> Decoration.Widget.t -> unit;
}
(** Keys must be stable and unique among live handles, including the root. The
    host owns ordinary node resources and synchronizes them through
    [set_children]. A widget update may retain a node only when it returns
    [true]; destruction then receives the latest widget description. *)

type 'node t

type 'node composition = {
  from : int;
  to_ : int;
  text : 'node;
  line : 'node;
  marks : (Decoration.t * 'node) list;
}
(** A nonempty single-line span in the new document, with the live text and line
    handles and mark ancestry from innermost to outermost. *)

val create : 'node host -> root:'node -> 'node t

val update :
  'node t ->
  ?changes:Codemirror_ml_state.Change_desc.t ->
  ?block_wrappers:Tile.Block_wrapper.set list ->
  ?allow_block:(int -> bool) ->
  ?composition:'node composition ->
  doc:Codemirror_ml_state.Text.t ->
  ranges:(int * int) list ->
  decorations:Decoration.set list ->
  unit ->
  unit
(** Replace the document and render windows. [changes] relates the last document
    to [doc] and is used to retain handles over moved content. The first update
    can omit it. Decorations and wrappers use new-document offsets;
    [allow_block] is a predicate on nonempty decoration source ranks. The host
    handles in [composition] are adopted at the specified span, with current
    decorations rendered on either side. Unchanged subtrees can remain
    physically shared in windows with stable starts at their original offsets.
    Within a window, the renderer splices only at line breaks outside a wrapper.
    Reentrant calls and updates after destruction raise [Invalid_argument]. *)

val tiles : 'node t -> 'node Tile.t list

val first_block : 'node t -> skip:('node Tile.t -> bool) -> 'node Tile.t option
(** Binary-search the rendered leaf blocks, including virtual gaps. [skip] must
    be true for a prefix of those blocks in document order. *)

type 'node target = { tile : 'node Tile.t; offset : int }

val resolve_block : 'node t -> pos:int -> side:int -> 'node target option

val resolve : 'node t -> pos:int -> side:int -> 'node target option
(** Return the display tile and its local offset. Negative affinity favors
    preceding content, positive affinity favors following content. Values
    outside [-1, 1] can look outward past point widgets. Unrendered gaps return
    [None] for positions strictly within them. *)

val resolve_coordinates :
  'node t ->
  on_same_line:('node Tile.t -> 'node Tile.t -> bool) ->
  pos:int ->
  side:int ->
  'node target option
(** Resolve the geometry anchor, preferring visible tiles to widget buffers and
    other hidden leaves when the two share a visual row. *)

val find_handle : 'node t -> 'node -> 'node Tile.t option
(** Look up a direct tile handle. Host ancestry, when available, belongs to the
    adapter. *)

val destroy : 'node t -> unit
(** Idempotently clear children and destroy mounted widgets. *)
