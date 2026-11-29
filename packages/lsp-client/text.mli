(** LSP documentation and lossless editor string conversion. *)

type markup_kind = Plaintext | Markdown
type markup = String of string | Markup of markup_kind * string

type markdown =
  highlight:(language:string -> string -> string option) -> string -> string

val encode : Codemirror_ml_state.Utf16.t -> string

val decode : string -> (Codemirror_ml_state.Utf16.t, string) result
(** LSP JSON values carry UTF-8 bytes with WTF-8 for lone UTF-16 surrogates. *)

val escape_html : string -> string
val decode_markup : Json_rpc.json -> (markup, string) result

val doc_to_html :
  ?markdown:markdown ->
  highlight:(language:string -> string -> string option) ->
  default_kind:markup_kind ->
  markup ->
  string
(** Without a Markdown renderer, Markdown is displayed as escaped text. *)
