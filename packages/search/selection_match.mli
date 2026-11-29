type span = Search_text.span = { from : int; to_ : int }
(** A zero-based, half-open UTF-16 range in an editor document. *)

type selection = { anchor : int; head : int }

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
