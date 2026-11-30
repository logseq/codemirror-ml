(** CodeMirror 5 Smarty 2 and 3 highlighting. *)

type version = V2 | V3
type 'base state

val smarty : unit state Mode.t
(** The default Smarty 2 mode with brace delimiters and a plain-text base. *)

val make :
  ?version:version ->
  ?left_delimiter:string ->
  ?right_delimiter:string ->
  unit ->
  unit state Mode.t
(** Configure the version and UTF-8 delimiters. Empty delimiters select
    the defaults. *)

val with_base :
  ?version:version ->
  ?left_delimiter:string ->
  ?right_delimiter:string ->
  'base Mode.t ->
  'base state Mode.t
(** Delegate text outside Smarty regions to a typed base tokenizer. *)
