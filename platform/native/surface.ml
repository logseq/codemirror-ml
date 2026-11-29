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
  root : 'node slot -> 'node;
  create : 'custom content -> 'node;
  update : 'node -> 'custom content -> unit;
  set_attributes : 'node -> attributes -> unit;
  insert : parent:'node -> before:'node option -> 'node -> unit;
  detach : 'node -> unit;
  release : 'node -> unit;
  place : 'node -> Geometry.rect option -> unit;
  rect : 'node -> Geometry.rect option;
  parent : 'node -> 'node option;
  same : 'node -> 'node -> bool;
}
