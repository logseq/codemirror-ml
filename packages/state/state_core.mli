(** Shared types for the mutually dependent state, extension and transaction API.
    Applications can use the corresponding public modules directly. *)
type editor_state
type transaction
type transaction_spec
type extension
type dependency
type 'a annotation_type
type annotation
type 'a effect_type
type state_effect
type 'a reader
type ('input, 'output) facet
type 'a field
type compartment

module Annotation : sig
  type 'a key = 'a annotation_type
  type t = annotation

  val define : unit -> 'a key
  val of_ : 'a key -> 'a -> t
  val get : 'a key -> t -> 'a option
  val is : 'a key -> t -> bool
end

module State_effect : sig
  type 'a key = 'a effect_type
  type t = state_effect

  val define : ?map:('a -> Change_desc.t -> 'a option) -> unit -> 'a key
  val of_ : 'a key -> 'a -> t
  val get : 'a key -> t -> 'a option
  val is : 'a key -> t -> bool
  val map : t -> Change_desc.t -> t option
  val map_effects : t list -> Change_desc.t -> t list

  (** Replace the configuration's root extensions. *)
  val reconfigure : extension key

  (** Append to the configuration's root extensions. *)
  val append_config : extension key
end

module Extension : sig
  type t = extension

  val empty : t
  val group : t list -> t

  (** Extension identity, used to deduplicate repeated providers. *)
  val equal : t -> t -> bool
end

module Precedence : sig
  val highest : extension -> extension
  val high : extension -> extension
  val default : extension -> extension
  val low : extension -> extension
  val lowest : extension -> extension
end

module Facet : sig
  type ('input, 'output) t = ('input, 'output) facet
  type nonrec 'output reader = 'output reader
  type dep = dependency

  (** The combiner is called at definition time with the empty list.
      Comparison defaults to physical equality. Supply value comparators
      for inputs or outputs whose OCaml representation is boxed. *)
  val define :
    combine:('i list -> 'o) ->
    ?compare_input:('i -> 'i -> bool) -> ?compare:('o -> 'o -> bool) ->
    ?static:bool -> ?enables:(('i, 'o) t -> extension) -> unit -> ('i, 'o) t

  (** The default output contains each input, in precedence order.
      By default, output equality compares each element by identity. *)
  val define_list :
    ?compare_input:('i -> 'i -> bool) -> ?compare:('i list -> 'i list -> bool) ->
    ?static:bool -> ?enables:(('i, 'i list) t -> extension) -> unit -> ('i, 'i list) t

  val reader : ('i, 'o) t -> 'o reader
  val dependency : ('i, 'o) t -> dep
  val reader_dependency : 'o reader -> dep
  val doc : dep
  val selection : dep
  val of_ : ('i, 'o) t -> 'i -> extension
  val compute : ('i, 'o) t -> dep list -> (editor_state -> 'i) -> extension
  val compute_n : ('i, 'o) t -> dep list -> (editor_state -> 'i list) -> extension
  val from : ('i, 'o) t -> 'i field -> extension
  val from_map : ('i, 'o) t -> 'a field -> ('a -> 'i) -> extension
end

module State_field : sig
  type 'a t = 'a field
  type packed = Field : 'a t -> packed

  val define :
    create:(editor_state -> 'a) -> update:('a -> transaction -> 'a) ->
    ?compare:('a -> 'a -> bool) -> ?provide:('a t -> extension) ->
    ?to_json:('a -> editor_state -> Json.t) ->
    ?from_json:(Json.t -> editor_state -> 'a) -> unit -> 'a t
  val extension : 'a t -> extension
  val init : 'a t -> (editor_state -> 'a) -> extension
  val dependency : 'a t -> dependency
end

module Compartment : sig
  type t = compartment

  val create : unit -> t
  val of_ : t -> extension -> extension
  val reconfigure : t -> extension -> state_effect
  val get : t -> editor_state -> extension option
end

module Transaction : sig
  type t = transaction
  type spec = transaction_spec

  val spec :
    ?changes:Change_set.spec -> ?selection:Editor_selection.t ->
    ?effects:state_effect list -> ?annotations:annotation list -> ?user_event:string ->
    ?scroll_into_view:bool -> ?filter:bool -> ?sequential:bool -> unit -> spec

  (** Reuse a transaction's changes, explicit selection, annotations and effects
      as one spec in a filter. *)
  val as_spec : t -> spec
  val start_state : t -> editor_state
  val changes : t -> Change_set.t
  val selection : t -> Editor_selection.t option
  val effects : t -> state_effect list
  val annotations : t -> annotation list
  val scroll_into_view : t -> bool
  val new_doc : t -> Text.t
  val new_selection : t -> Editor_selection.t

  (** Compute the resulting state on first access. In a field update, this
      returns the state currently being computed so other slots can be read. *)
  val state : t -> editor_state
  val annotation : t -> 'a annotation_type -> 'a option
  val doc_changed : t -> bool
  val reconfigured : t -> bool
  val is_user_event : t -> string -> bool

  (** Milliseconds from the editor's clock unless supplied explicitly. *)
  val time : float annotation_type
  val user_event : string annotation_type
  val add_to_history : bool annotation_type
  val remote : bool annotation_type
end

module Editor_state : sig
  type t = editor_state

  type range_change = {
    range : Selection_range.t;
    changes : Change_set.spec option;
    effects : state_effect list;
  }

  type change_filter_result = Allow | Cancel | Protect of (int * int) list
  type transaction_filter_result = Transaction of transaction | Specs of transaction_spec list
  type transaction_extension = {
    added_effects : state_effect list;
    added_annotations : annotation list;
  }

  module Language_data : sig
    type 'a key = 'a Typed_key.t
    type value = Value : 'a key * 'a -> value
    type side = Before | At | After
    type provider = t -> int -> side -> value list list
    type block_comment = { opening : Utf16.t; closing : Utf16.t }
    type comment_tokens = { line : Utf16.t option; block : block_comment option }

    val word_chars : Utf16.t key
    val indent_on_input : (Utf16.t -> bool) key
    val comment_tokens : comment_tokens key
  end

  (** Without a host-supplied clock, timestamps default to [0.]. The clock is
      inherited by derived states. *)
  val create :
    ?doc:Change_set.insert -> ?selection:Editor_selection.t ->
    ?extensions:extension -> ?clock:(unit -> float) -> unit -> t

  val doc : t -> Text.t
  val selection : t -> Editor_selection.t
  val field : t -> 'a field -> 'a
  val field_opt : t -> 'a field -> 'a option
  val facet : t -> ('i, 'o) facet -> 'o
  val read_facet : t -> 'o reader -> 'o
  val update : t -> transaction_spec list -> transaction
  val changes : t -> Change_set.spec -> Change_set.t
  val change_by_range : t -> (Selection_range.t -> range_change) -> transaction_spec
  val replace_selection : t -> Change_set.insert -> transaction_spec
  val to_text : t -> Utf16.t -> Text.t
  val slice_doc : t -> ?from:int -> ?to_:int -> unit -> Utf16.t
  val to_json : ?fields:(string * State_field.packed) list -> t -> Json.t
  val from_json :
    ?extensions:extension -> ?clock:(unit -> float) ->
    ?fields:(string * State_field.packed) list -> Json.t -> t
  val allow_multiple_selections : (bool, bool) facet
  val tab_size_facet : (int, int) facet
  val tab_size : t -> int
  val line_separator : (Utf16.t, Utf16.t option) facet
  val line_break : t -> Utf16.t
  val read_only_facet : (bool, bool) facet
  val read_only : t -> bool
  val phrases : ((string * string) list, (string * string) list list) facet
  val phrase : t -> ?insert:string list -> string -> string
  val language_data : (Language_data.provider, Language_data.provider list) facet
  val language_data_at : t -> ?side:Language_data.side -> 'a Language_data.key -> int -> 'a list
  val char_categorizer : t -> int -> Utf16.t -> Char_category.t
  val word_at : t -> int -> Selection_range.t option
  val change_filter :
    (transaction -> change_filter_result, (transaction -> change_filter_result) list) facet
  val transaction_filter :
    (transaction -> transaction_filter_result, (transaction -> transaction_filter_result) list) facet
  val transaction_extender :
    (transaction -> transaction_extension option, (transaction -> transaction_extension option) list) facet

  type command = state:t -> dispatch:(transaction -> unit) -> bool
end
