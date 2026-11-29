(** Internal section algebra. A pair [(old_length, inserted_length)] describes a
    changed section, or an unchanged one when [inserted_length = -1]. *)

type layout = (int * int) list
type t

val of_layout : layout -> t
val with_layout : layout -> (int -> Text.t option) -> t
val layout : t -> layout
val has_payloads : t -> bool
val payload : t -> int -> Text.t option
val to_set_json : t -> Json.t
val concat_texts_rev : Text.t list -> Text.t

type part = { old_length : int; inserted_length : int; text : Text.t option }

val with_payloads : part list -> t

type builder

val builder : unit -> builder
val is_empty : builder -> bool
val add : builder -> ?join:bool -> int -> int -> Text.t option -> unit
val finish : with_text:bool -> builder -> t

val iter_changes :
  t ->
  individual:bool ->
  (int -> int -> int -> int -> Text.t option -> unit) ->
  unit

val map : before:bool -> t -> t -> t
val compose : t -> t -> t
val filter : t -> (int * int) list -> t * layout
val json_int : Json.t -> int option
