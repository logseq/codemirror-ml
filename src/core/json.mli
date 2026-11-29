(** Backend-neutral JSON data. String values retain every UTF-16 code unit. *)

type t =
  | Null
  | Bool of bool
  | Int of int
  | Float of float
  | String of Utf16.t
  | Array of t list
  | Object of (string * t) list
