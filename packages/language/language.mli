(** Document languages, syntax state, language data, and parse scheduling. *)

(** Discover languages and share asynchronous loads. *)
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
  type 'a key = 'a Codemirror_ml_state.Editor_state.Language_data.key

  type t
  (** One contribution, with at most one value per key. *)

  type block_comment = Codemirror_ml_state.Editor_state.Language_data.block_comment = {
    opening : Codemirror_ml_state.Utf16.t;
    closing : Codemirror_ml_state.Utf16.t;
  }

  type comment_tokens = Codemirror_ml_state.Editor_state.Language_data.comment_tokens = {
    line : Codemirror_ml_state.Utf16.t option;
    block : block_comment option;
  }

  type close_brackets = {
    brackets : Codemirror_ml_state.Utf16.t list option;
    before : Codemirror_ml_state.Utf16.t option;
    string_prefixes : Codemirror_ml_state.Utf16.t list option;
  }

  val key : unit -> 'a key
  (** Allocate a distinct key. Reuse the same key to write and read a property.
  *)

  val word_chars : Codemirror_ml_state.Utf16.t key

  val comment_tokens : comment_tokens key
  (** The language's configured line and block comment delimiters. *)

  val close_brackets : close_brackets key
  (** Characters used by bracket completion. [None] leaves the default
      completion policy for following characters in effect. *)

  val bracket_matching_structural_only : bool key
  (** In the active language, match explicit syntax delimiters and disable
      raw-text bracket matching, including while the syntax tree is incomplete. *)

  val empty : t

  val set : 'a key -> 'a -> t -> t
  (** Return a contribution with the supplied value for the key. *)

  val get : 'a key -> t -> 'a option

  val of_values : Codemirror_ml_state.Editor_state.Language_data.value list -> t
  (** Use an existing typed property list. Queries take the first value for
      each key. *)

  val combine : ?base:t -> t list -> t list
  (** Keep contributions in their supplied precedence order, with optional
      default data after the last contribution. *)

  val get_all : 'a key -> t list -> 'a list
  (** Read every supplied value for a key, in contribution order. *)
end

type data_facet = (Data.t, Data.t list) Codemirror_ml_state.Facet.t

val define_language_facet : ?base:Data.t -> unit -> data_facet
(** The optional base contribution follows all configured inputs. *)

val language_data_prop :
  (Lezer_common.Node_prop.type_scope, data_facet) Lezer_common.Node_prop.t
(** Attach the data facet to the language's top node type. *)

type sublanguage_kind = Extend | Replace

type sublanguage = {
  kind : sublanguage_kind;
  test :
    Lezer_common.Tree.Syntax_node.t ->
    Codemirror_ml_state.Editor_state.t ->
    bool;
  facet : data_facet;
}

val sublanguage_prop :
  (Lezer_common.Node_prop.type_scope, sublanguage list) Lezer_common.Node_prop.t
(** The first matching rule for a language's top node supplies sublanguage data.
*)

type t

val create :
  ?name:string ->
  ?extra_extensions:Codemirror_ml_state.Extension.t list ->
  ?allows_nesting:bool ->
  data_facet ->
  Lezer_common.Parser.t ->
  t
(** Use a Common parser whose top node types carry the data facet. Nesting
    defaults to true. *)

val data : t -> data_facet
val parser : t -> Lezer_common.Parser.t
val name : t -> string
val extension : t -> Codemirror_ml_state.Extension.t
val allows_nesting : t -> bool

val language : (t, t option) Codemirror_ml_state.Facet.t
(** The first language in precedence order determines the active parser. *)

val parse_clock : (unit -> float, unit -> float) Codemirror_ml_state.Facet.t

val parse_apply_budget : (float, float) Codemirror_ml_state.Facet.t
(** Milliseconds of parsing allowed while applying a document transaction.
    Editors with incremental viewport scheduling can lower this to protect
    input latency; the default matches upstream CodeMirror. *)
(** Optional host clock in milliseconds for synchronous parse budgets. The
    default follows the wall clock on native and JavaScript. *)

val is_active_at :
  ?side:Codemirror_ml_state.Editor_state.Language_data.side ->
  t ->
  Codemirror_ml_state.Editor_state.t ->
  int ->
  bool
(** Check data facet identity at a UTF-16 position. The side defaults to
    [Before]. *)

val find_regions :
  t -> Codemirror_ml_state.Editor_state.t -> Lezer_common.Range.t list

val syntax_tree : Codemirror_ml_state.Editor_state.t -> Lezer_common.Tree.t
(** The immutable tree snapshot published by this editor state. Returns the
    empty tree when no language is installed. *)

val bracket_matching_handle :
  (Lezer_common.Node_prop.type_scope,
   Lezer_common.Tree.Syntax_node.t -> Lezer_common.Tree.Syntax_node.t option)
  Lezer_common.Node_prop.t
(** Select the part of a syntax node that acts as a bracket token. *)

val parse_context : Codemirror_ml_state.Editor_state.t -> Parse_context.t option
(** The mutable parse context for parser or editor-host integration. *)

val ensure_syntax_tree :
  ?timeout_ms:float ->
  Codemirror_ml_state.Editor_state.t ->
  int ->
  Lezer_common.Tree.t option
(** Work through a UTF-16 position using a default budget of 50 ms. A
    transaction is needed to publish advanced syntax in the editor state. *)

val syntax_tree_available :
  ?upto:int -> Codemirror_ml_state.Editor_state.t -> bool

val force_parsing :
  ?timeout_ms:float ->
  dispatch:(Codemirror_ml_state.Transaction.spec -> unit) ->
  Codemirror_ml_state.Editor_state.t ->
  int ->
  bool
(** Attempt to advance through a position using a default budget of 100 ms, and
    dispatch a transaction when the result differs from the published tree. *)

module Support : sig
  type language = t
  type t

  val create : ?support:Codemirror_ml_state.Extension.t -> language -> t
  val language : t -> language
  val support : t -> Codemirror_ml_state.Extension.t
  val extension : t -> Codemirror_ml_state.Extension.t
end

module Lr_language : sig
  type language = t
  type 'context t

  val define :
    ?name:string ->
    ?language_data:Data.t ->
    'context Lezer_lr.Parse.t ->
    'context t

  val configure :
    ?name:string ->
    ?props:Lezer_common.Node_type.prop_source list ->
    ?top:string ->
    ?tokenizers:
      ('context Lezer_lr.Stack.t Lezer_lr.Token.t
      * 'context Lezer_lr.Stack.t Lezer_lr.Token.t)
      list ->
    ?specializers:
      ('context Lezer_lr.Parse.specialize * 'context Lezer_lr.Parse.specialize)
      list ->
    ?context_tracker:'context Lezer_lr.Stack.tracker ->
    ?dialect:string ->
    ?strict:bool ->
    ?wrap:Lezer_common.Parser.parse_wrapper ->
    ?buffer_length:int ->
    'context t ->
    'context t
  (** Configure the underlying LR parser while keeping the language's data
      facet. By default, the language name is carried over. *)

  val language : 'context t -> language
  val parser : 'context t -> 'context Lezer_lr.Parse.t
end

module Parse_worker : sig
  type t
  type idle_deadline = { time_remaining_ms : unit -> float }

  type host = {
    state : unit -> Codemirror_ml_state.Editor_state.t;
    viewport : unit -> Lezer_common.Range.t;
    has_focus : unit -> bool;
    now_ms : unit -> float;
    input_pending : (unit -> bool) option;
    schedule_idle :
      min_pause_ms:float ->
      max_pause_ms:float ->
      (idle_deadline option -> unit) ->
      unit ->
      unit;
    dispatch : Codemirror_ml_state.Transaction.spec -> unit;
    report_error : exn -> unit;
  }
  (** A serialized editor event loop. [schedule_idle] invokes its callback
      asynchronously at most once unless cancelled first. A host without an idle
      callback can use a timer at [max_pause_ms] and pass [None]. [dispatch]
      applies a transaction to the current editor state synchronously. *)

  val create : host -> t
  val update : t -> doc_changed:bool -> selection_set:bool -> unit
  val focus : t -> unit
  val destroy : t -> unit
  val is_running : t -> bool
end
