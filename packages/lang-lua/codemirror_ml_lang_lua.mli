(** Lua 5.4 syntax highlighting using the portable Lezer runtime. *)

val lua_language : unit Codemirror_ml_language.Language.Lr_language.t
(** The Lua parser with highlight tags and language metadata. *)

val lua : unit -> Codemirror_ml_language.Language.Support.t
(** Install Lua as the editor language. *)
