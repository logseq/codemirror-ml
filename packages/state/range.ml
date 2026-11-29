(* Adapted from CodeMirror State 6.7.6 (src/rangeset.ts), MIT licensed.
   Copyright (C) 2018-2021 by Marijn Haverbeke and others. *)

type 'a t = { from : int; to_ : int; value : 'a Range_value.t }

let create ?to_ ~from value =
  { from; to_ = Option.value ~default:from to_; value }
