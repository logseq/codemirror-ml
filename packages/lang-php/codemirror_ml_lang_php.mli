(** PHP language support, based on [@codemirror/lang-php] 6.0.2. *)

val php_language : unit Codemirror_ml_language.Language.Lr_language.t
(** The PHP grammar with editor indentation, folding, and language metadata. The
    default top rule is [Template]. *)

val php :
  ?plain:bool ->
  ?base_language:Codemirror_ml_language.Language.t option ->
  unit ->
  Codemirror_ml_language.Language.Support.t
(** Parse PHP blocks and use HTML with permissive closing tags for the text
    between them by default. Pass [~base_language:None] to leave that text
    unparsed or [~base_language:(Some language)] to parse it with [language].
    Set [~plain:true] to parse PHP from the beginning of the document. *)

val php_with_base :
  ?plain:bool ->
  base_language:Codemirror_ml_language.Language.t option ->
  unit ->
  Codemirror_ml_language.Language.Support.t
(** Build PHP language support with an explicit base language choice.
    [Some language] parses the text outside PHP blocks with that language.
    [None] disables parsing of that text. [plain] defaults to [false]; set it to
    [true] to parse PHP starting immediately at the beginning. *)
