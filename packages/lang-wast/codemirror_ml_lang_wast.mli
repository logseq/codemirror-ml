(** WebAssembly Text Format language support. *)

val wast_language : unit Codemirror_ml_language.Language.Lr_language.t
(** The WAST LR parser with syntax highlighting, indentation, folding, and
    language data. *)

val wast : unit -> Codemirror_ml_language.Language.Support.t
(** Install [wast_language] as the editor language. *)
