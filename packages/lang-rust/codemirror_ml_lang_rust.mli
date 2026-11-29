(** Rust language support, based on [@codemirror/lang-rust] 6.0.2. *)

val rust_language : unit Codemirror_ml_language.Language.Lr_language.t
(** The Rust grammar with editor language data, indentation, and folding. *)

val rust : unit -> Codemirror_ml_language.Language.Support.t
(** Install Rust language support in an editor state. *)
