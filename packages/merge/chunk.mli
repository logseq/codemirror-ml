(** Line-oriented chunks over UTF-16 documents. *)

type t = {
  changes : Diff.change list;
      (** Character changes relative to [from_a] and [from_b]. *)
  from_a : int;
  to_a : int;
  from_b : int;
  to_b : int;
  precise : bool;
}
(** Each side is either empty ([from = to]) or extends from the first changed
    line's start to one unit past the last changed line's end. The raw [to_a]
    and [to_b] can therefore be one unit past the respective document end.
    [precise] is false for chunks built from an imprecise diff. *)

val end_a : t -> int
(** The last changed line's end, or [from_a] for an empty side. *)

val end_b : t -> int
(** The last changed line's end, or [from_b] for an empty side. *)

val build :
  ?config:Diff.config ->
  Codemirror_ml_state.Text.t ->
  Codemirror_ml_state.Text.t ->
  t list
(** Build chunks from the two State documents in document order. *)

val update_a :
  ?config:Diff.config ->
  t list ->
  a:Codemirror_ml_state.Text.t ->
  b:Codemirror_ml_state.Text.t ->
  changes:Codemirror_ml_state.Change_desc.t ->
  t list
(** Update chunks for edits to A. Pass chunks for the pre-edit documents, the
    new A, the unchanged B, and the description of the edits to A. *)

val update_b :
  ?config:Diff.config ->
  t list ->
  a:Codemirror_ml_state.Text.t ->
  b:Codemirror_ml_state.Text.t ->
  changes:Codemirror_ml_state.Change_desc.t ->
  t list
(** Update chunks for edits to B. Pass chunks for the pre-edit documents, the
    unchanged A, the new B, and the description of the edits to B. *)

type changed_range = {
  from_old : int;
  to_old : int;
  from_new : int;
  to_new : int;
}
(** A half-open change range in the old and new versions of one document. *)

type change_desc

val change_desc :
  old_length:int ->
  iter_changed_ranges:((changed_range -> unit) -> unit) ->
  change_desc
(** Adapt a change descriptor. The iterator calls the callback synchronously in
    document order with disjoint changed ranges. Adjacent edits may be reported
    as a single changed range, as in CodeMirror's default [iterChangedRanges].
    All coordinates and the original length are in UTF-16 code units. *)

module type Text = sig
  type t

  val length : t -> int
  (** The document length in UTF-16 code units. *)

  val line_at : t -> int -> int * int
  (** The start and exclusive text end of the line at a valid position. A
      position at the separator belongs to the preceding line. The last line may
      be empty. *)

  val slice : t -> from:int -> to_:int -> Utf16.t
  (** The half-open slice of the document with LF line separators. Both bounds
      are valid document positions. *)
end

module Make (Text : Text) : sig
  val build : ?config:Diff.config -> Text.t -> Text.t -> t list
  (** Build chunks from the two documents in document order. *)

  val update_a :
    ?config:Diff.config ->
    t list ->
    a:Text.t ->
    b:Text.t ->
    changes:change_desc ->
    t list
  (** Update previous chunks after applying [changes] to A. Pass the new A and
      the unchanged B. *)

  val update_b :
    ?config:Diff.config ->
    t list ->
    a:Text.t ->
    b:Text.t ->
    changes:change_desc ->
    t list
  (** Update previous chunks after applying [changes] to B. Pass the unchanged A
      and the new B. *)
end
