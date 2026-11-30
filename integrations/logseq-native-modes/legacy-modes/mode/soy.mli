(** Native Closure Templates (Soy) tokenizer adapted from CodeMirror 5.65.18. *)

type state

val soy : state Mode.t
(** Recognizes Soy tags and expressions in HTML and dispatches template body
    kinds to their native tokenizers. Offsets count UTF-16 code units. *)
