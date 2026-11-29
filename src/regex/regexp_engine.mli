type t
type input

val compile : int array -> string -> (t, string) result
val prepare : int array -> input

val exec :
  t ->
  input ->
  int ->
  ( ((int * int) option array * (int array * (int * int) option) list option)
    option,
    string )
  result
