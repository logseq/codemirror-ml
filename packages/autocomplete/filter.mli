(** Completion label matching at CodeMirror autocomplete 6.20.4. Inputs are
    arrays of UTF-16 code units (0 to 65535), including lone surrogates. *)

type span = int * int
(** A half-open range of UTF-16 code units in the candidate label. *)

type matched = { score : int; spans : span list }
(** Higher scores are better. The returned score and spans are independent of
    subsequent calls. *)

type unicode = {
  lowercase : int array -> int array;
  uppercase : int array -> int array;
}
(** Non-mutating, locale-independent JavaScript string casing over UTF-16.
    Casing may expand the input, may depend on context, and preserves lone
    surrogates. Strict matching passes a whole pattern or candidate prefix.
    Fuzzy matching passes one code point at a time. *)

type t
(** A matcher for a fixed pattern. A fuzzy matcher retains word-start scratch
    state between candidates, which can affect later scores. Create a fresh
    matcher per source result and visit its labels serially in source order. *)

val strict : unicode:unicode -> int array -> t
(** Match a literal or lowercase-folded prefix. *)

val fuzzy : unicode:unicode -> int array -> t
(** Match a prefix, substring, word-start sequence, or subsequence, following
    CodeMirror's matching priority and penalties. *)

val run : t -> int array -> matched option
(** Match a candidate label and return its score and highlight spans. *)
