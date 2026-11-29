(** Unicode 17.0 lookups used by normalization and casing. *)

type case_context = Other | Cased | Ignorable

val combining_class : int -> int
val decompose : int -> (int -> unit) -> bool
val lowercase : int -> (int -> unit) -> bool
val uppercase : int -> (int -> unit) -> bool
val case_context : int -> case_context
val simple_fold : int -> int
