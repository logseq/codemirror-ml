(** Contract for the CodeMirror regexp cursor's host-dependent execution. *)
type capture = { text : Search_text.t; span : Search_text.span option }
(** The absolute range is present when the backend can report it. *)

type t = {
  span : Search_text.span;
  matched : Search_text.t;
  captures : capture option array;
  named_captures : (Search_text.t * capture option) list;
  input : Search_text.t;
  input_offset : int;
}
(** [matched] is group zero. [captures.(0)] is group one. An unmatched group is
    [None], distinct from a participating group with empty text. [span] and
    [input_offset] are absolute UTF-16 document coordinates. [input] is the
    subject string supplied to the engine for this match. *)

type cursor = unit -> t option

type 'error backend = {
  valid_pattern : Search_text.t -> bool;
  open_cursor :
    pattern:Search_text.t ->
    ignore_case:bool ->
    test:(t -> bool) ->
    from:int ->
    to_:int ->
    Search_text.t ->
    (cursor, 'error) result;
}
(** The backend owns JavaScript regexp syntax, search flags, range and line
    handling, and progression after zero-length or rejected matches. It must
    evaluate [test] before it commits a candidate as a yielded match. *)
