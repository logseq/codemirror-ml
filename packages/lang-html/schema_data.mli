type tag = {
  attrs : (string * string list option) list;
  children : string list option;
}

val tags : (string * tag) list
val global_attrs : (string * string list option) list
val event_attributes : string list
