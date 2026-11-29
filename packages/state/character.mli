(** Grapheme and code point helpers from CodeMirror State's [char.ts]. *)

val find_cluster_break : Utf16.t -> ?forward:bool -> ?include_extending:bool -> int -> int
val code_point_at : Utf16.t -> int -> int option
val from_code_point : int -> Utf16.t
val code_point_size : int -> int
