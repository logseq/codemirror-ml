(** TiddlyWiki stream parser from CodeMirror Legacy Modes. *)

type state

val tiddly_wiki : state Mode.t
(** Tokenizes TiddlyWiki markup with the runtime name [tiddlywiki]. *)
