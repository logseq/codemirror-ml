(** YAML and YAML frontmatter support based on [@codemirror/lang-yaml] 6.1.3. *)

val yaml_language :
  Lezer_yaml.context Codemirror_ml_language.Language.Lr_language.t
(** The YAML parser with editor indentation, folding, and language data. *)

val yaml : unit -> Codemirror_ml_language.Language.Support.t
(** Install YAML language support in an editor state. *)

type frontmatter_content =
  | Language of Codemirror_ml_language.Language.t
  | Support of Codemirror_ml_language.Language.Support.t

val yaml_frontmatter :
  content:frontmatter_content -> Codemirror_ml_language.Language.Support.t
(** Parse the optional YAML frontmatter and mount the content parser in the
    body. Forward the support extensions when given [Support]. *)
