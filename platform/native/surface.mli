(** Retained editor, panel, gutter, layer, tooltip and widget surfaces.
    See upstream [tile.ts], [panel.ts], [gutter.ts], [layer.ts],
    [tooltip.ts], and [decoration.ts]. *)

type 'node slot =
  | Content
  | Panel of [ `Top | `Bottom ]
  | Gutter of [ `Before | `After ]
  | Layer of [ `Above | `Below ]
  | Tooltip
  | External of 'node

type 'custom content = Element | Text of Codemirror_unicode.Utf16.t | Custom of 'custom
type attributes = (string * string) list

type ('custom, 'node) t = {
  (** An external root is a toolkit-provided mount target. Other roots have
      stable identity for the lifetime of the view. *)
  root : 'node slot -> 'node;
  create : 'custom content -> 'node;
  (** Update the contents of an existing node without replacing its handle. *)
  update : 'node -> 'custom content -> unit;
  set_attributes : 'node -> attributes -> unit;
  (** Append or insert immediately before a child of [parent]. An already
      attached node moves. Inserting a child immediately before itself is a
      no-op. Cycles and foreign or released handles are invalid. *)
  insert : parent:'node -> before:'node option -> 'node -> unit;
  (** Detach a node and its subtree for reuse. *)
  detach : 'node -> unit;
  (** Release a detached childless node. Only the owner can release it. *)
  release : 'node -> unit;
  (** Lay out a node in its parent's local coordinate space. [None] returns
      it to the parent layout flow. *)
  place : 'node -> Geometry.rect option -> unit;
  (** Actual measured client rectangle including any toolkit transform. *)
  rect : 'node -> Geometry.rect option;
  parent : 'node -> 'node option;
  same : 'node -> 'node -> bool;
}
