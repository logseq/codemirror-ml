(** The DOM primitives used by the Melange view host. Handles preserve browser
    identity. Creation and mutations follow DOM exception semantics. *)

type document
type window
type node
type element
type text
type shadow_root
type event_target
type node_list

type root = Document of document | Shadow_root of shadow_root
type point = { node : node; offset : int }
type dom_range = { start : point; end_ : point }

val global_document : unit -> document option
val window : document -> window option
val body : document -> element option
val document_of_root : root -> document
val query_selector : root -> string -> element option
val owner_document : node -> document option
val root : node -> root option
(** Follow assigned slots before parents, as in upstream [getRoot]. *)

val node_of_document : document -> node
val node_of_element : element -> node
val node_of_text : text -> node
val node_of_shadow_root : shadow_root -> node
val target_of_node : node -> event_target
val target_of_window : window -> event_target
val node_of_target : event_target -> node option

val as_element : node -> element option
val as_text : node -> text option
val parent : node -> node option

val composed_parent : node -> node option
(** Follow assigned slots, DOM parents, and shadow hosts. *)

val first_child : node -> node option
val next_sibling : node -> node option
val previous_sibling : node -> node option
val child_at : node -> int -> node option
val child_count : node -> int
val node_list_length : node_list -> int
val node_list_get : node_list -> int -> node option
val same_node : node -> node -> bool
val contains : node -> node -> bool
val node_name : node -> string
val max_offset : node -> int
(** The native UTF-16 length for text nodes, and the child count otherwise. *)

val create_element : document -> string -> element
val create_text : document -> Utf16.t -> text
val text : text -> Utf16.t
val set_text : text -> Utf16.t -> unit
val append_child : node -> node -> unit
val insert_before : node -> node -> before:node option -> unit
val remove_child : node -> node -> unit
val set_attribute : element -> string -> Js.String.t -> unit
val remove_attribute : element -> string -> unit

val active_element : root -> element option
val has_focus : document -> bool
val focus : ?prevent_scroll:bool -> element -> unit
val blur : element -> unit
val scroll_left : element -> float
val scroll_top : element -> float
val set_scroll_left : element -> float -> unit
val set_scroll_top : element -> float -> unit
