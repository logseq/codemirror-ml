(** XQuery 3.1 and direct XML constructor tokenizer from CodeMirror legacy
    modes. *)

type state

val x_query : state Mode.t
(** The [xQuery] export. It supplies block-comment tokens [(:] and [:)] and uses
    the default stream-language indentation and token merging behavior. *)
