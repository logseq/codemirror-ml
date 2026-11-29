(* Adapted from CodeMirror State 6.7.6 (src/rangeset.ts), MIT licensed.
   Copyright (C) 2018-2021 by Marijn Haverbeke and others. *)

(* A reference gives every kind a fresh identity, even if two kinds use
   the same comparison function. *)
type 'a kind = ('a -> 'a -> bool) ref

type 'a t = {
  identity : unit ref;
  kind : 'a kind option;
  payload : 'a;
  start_side : int;
  end_side : int;
  map_mode : Change_desc.map_mode;
  point : bool;
}

let create_kind ~equal = ref equal

let create ?kind ?(start_side = 0) ?(end_side = 0)
    ?(map_mode = Change_desc.Track_del) ?(point = false) payload =
  { identity = ref (); kind; payload; start_side; end_side; map_mode; point }

let payload t = t.payload
let start_side t = t.start_side
let end_side t = t.end_side
let map_mode t = t.map_mode
let point t = t.point

let equal a b =
  a.identity == b.identity
  ||
  match (a.kind, b.kind) with
  | Some left, Some right when left == right -> !left a.payload b.payload
  | _ -> false
