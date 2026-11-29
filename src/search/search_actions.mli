type span = { from : int; to_ : int }
(** A zero-based, half-open UTF-16 range in an editor document. *)

type selection = { anchor : int; head : int }

type 'a matched = { span : span; precise : bool; content : 'a }
type 'text regex_match = { full_match : 'text; captures : 'text option array }
(** [captures.(0)] represents capture group 1. [None] is an unmatched group. *)

type 'text edit = { span : span; insert : 'text }
type 'text replace_next_plan =
  | Declined
  | Planned of { edit : 'text edit option; next : span option }
(** All positions in a plan are relative to the original document, including
    [next]. Map that selection through the edit when dispatching. [Planned]
    can have neither edit nor selection, and still handles the command. *)

val replace_next :
  read_only:bool ->
  selected:span ->
  next_match:(span -> 'a matched option) ->
  replacement:('a -> 'text) ->
  'text replace_next_plan
(** Call after validating the query and once the search command can run.
    [next_match] has the same wrap and equality rules as the query strategy.
    Pass a point at the selection start on the first lookup, and the entire
    previous match on subsequent lookups. *)

val replace_all :
  read_only:bool ->
  matches:'a matched Seq.t ->
  replacement:('a -> 'text) ->
  'text edit list
(** [matches] must be the query's nonoverlapping matches in document order,
    using the original document. Empty output means the command declines. *)

module type Text = sig
  type t

  val length : t -> int
  val get : t -> int -> int
  val slice : t -> from:int -> to_:int -> t
  val concat : t list -> t
  val of_ascii : string -> t
end
(** All positions and units passed to [Text] are UTF-16. Implementations must
    preserve isolated surrogates, including when a slice cuts a pair. *)

module Replacement (Text : Text) : sig
  val expand_regex : unquoted:Text.t -> Text.t regex_match -> Text.t
  (** Expand dollar escapes on an already unquoted template. The same query
      unquote operation is used for both regex and string replacements. *)
end

type occurrence =
  | No_occurrence
  | Expand_words of selection list
  | Append_secondary of span
(** The adapter preserves the main index on [Expand_words] and normalizes
    the selection after either action. [Append_secondary] scrolls to its end. *)

val next_occurrence :
  document_length:int ->
  selections:selection list ->
  main:selection ->
  slice:(span -> 'text) ->
  equal:('text -> 'text -> bool) ->
  word_at:(int -> span option) ->
  matches:('text -> span -> span Seq.t) ->
  occurrence
(** [selections] is the editor's nonempty normalized list in document order.
    [matches] searches given bounds in nonoverlapping order with the string
    cursor's case-sensitive normalization. [word_at] uses language data. *)

val select_selection_matches :
  document_length:int ->
  selections:selection list ->
  slice:(span -> 'text) ->
  matches:('text -> span -> span Seq.t) ->
  (span list * int) option
(** Find all nonoverlapping values for a single nonempty selection and return
    the original occurrence's resulting main index. Upstream allows up to
    1,001 results here. *)
