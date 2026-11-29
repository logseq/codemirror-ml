(** Discover languages and share asynchronous loads independently of editor
    state. *)
module Description : sig
  module type Text = sig
    type t
    (** Immutable text with JavaScript string semantics. Positions and lengths
        count UTF-16 code units and may split a surrogate pair. *)

    val equal : t -> t -> bool

    val lowercase : t -> t
    (** ECMAScript's locale-independent lowercase conversion. *)

    val length : t -> int
    val code_unit_at : t -> int -> int

    val sub : t -> int -> int -> t
    (** [sub text start length] takes a slice with the specified code-unit
        length. *)

    val index_of : t -> needle:t -> int option
    (** The first code-unit index of [needle], including zero for an empty
        needle. *)

    val last_index_of_code_unit : t -> int -> int option
    (** The last index of a UTF-16 code unit. *)
  end

  module type Async = sig
    type 'a t

    val return : 'a -> 'a t

    val map : ('a -> 'b) -> 'a t -> 'b t
    (** Apply the function exactly once when the operation completes. It may run
        immediately for an already-completed operation. *)
  end

  module Make (Text : Text) (Async : Async) : sig
    type ('support, 'error) t

    type filename_matcher = Text.t -> bool
    (** Receives the original filename. A host can capture a compiled regular
        expression and preserve its flags and mutable match state. *)

    type ('support, 'error) source =
      | Ready of 'support
      | Load of {
          load : unit -> ('support, 'error) result Async.t;
          support : 'support option;
        }
          (** The loader runs on the first [load] even when initial support is
              present. The host reports recoverable load failures as [Error]. *)

    val create :
      name:Text.t ->
      ?aliases:Text.t list ->
      ?extensions:Text.t list ->
      ?filename:filename_matcher ->
      ('support, 'error) source ->
      ('support, 'error) t

    val name : ('support, 'error) t -> Text.t

    val aliases : ('support, 'error) t -> Text.t list
    (** Lowercased aliases in declaration order, followed by the lowercased
        name. *)

    val extensions : ('support, 'error) t -> Text.t list
    val filename : ('support, 'error) t -> filename_matcher option
    val support : ('support, 'error) t -> 'support option

    val set_support : ('support, 'error) t -> 'support option -> unit
    (** Update the visible support independently of the cached load operation.
    *)

    val load : ('support, 'error) t -> ('support, 'error) result Async.t
    (** Share the in-flight operation across callers. A successful load updates
        [support] and keeps returning that operation. An [Error] leaves support
        unchanged and allows another attempt. Hosts serialize access and
        completion callbacks for each description on the same event loop. *)

    val match_filename :
      ('support, 'error) t list -> Text.t -> ('support, 'error) t option
    (** Try filename predicates in order. If none match, try the literal,
        case-sensitive suffix after the final dot in declaration order. *)

    val match_language_name :
      ?fuzzy:bool ->
      ('support, 'error) t list ->
      Text.t ->
      ('support, 'error) t option
    (** Try exact lowercased names and aliases in declaration order first. Fuzzy
        matching defaults to true and checks the first occurrence of each alias.
        Aliases of at most two code units require a non-word character on both
        sides. *)
  end
end

(** Heterogeneous language metadata with typed keys and ordered contributions.
*)
module Data : sig
  type 'a key

  type t
  (** One contribution, with at most one value per key. *)

  type contributions

  val key : unit -> 'a key
  (** Allocate a distinct key. Reuse the same key to write and read a property.
  *)

  val empty : t

  val set : 'a key -> 'a -> t -> t
  (** Return a contribution with the supplied value for the key. The update
      takes logarithmic time in the size of the contribution and shares
      unchanged map nodes. *)

  val get : 'a key -> t -> 'a option

  val combine : ?base:t -> t list -> contributions
  (** Keep contributions in their supplied precedence order, with optional
      default data after the last contribution. Shares the supplied list. *)

  val get_all : 'a key -> contributions -> 'a list
  (** Read every supplied value for a key, in contribution order. *)
end
