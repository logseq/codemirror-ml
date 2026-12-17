(** Native providers for modes used by Logseq's CodeMirror 5 editor. *)

val names : unit -> string list
(** Picker names for the supported modes. *)

val find : string -> Codemirror_ml_language.Language.t option
(** Resolve a mode name, alias, MIME type, extension or filename. Lookup for
    names and MIME types is ASCII case-insensitive. *)

val find_extension : string -> Codemirror_ml_state.Extension.t option
(** Resolve like [find], preserving the full language-support extension for
    modern languages. Legacy stream modes resolve to their language extension. *)
