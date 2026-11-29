(** CodeMirror Legacy Modes 6.5.5 Groovy tokenizer. *)

type state

val groovy : state Mode.t
(** The raw copy callback shares existing interpolation depth and context
    alignment with the original state, as in upstream StreamLanguage. *)
