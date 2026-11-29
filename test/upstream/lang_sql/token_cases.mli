val token_cases : (string * (unit -> unit)) list

val check_tree :
  string -> (string * int * int) list -> Lezer_common.Tree.t -> unit
