(** Language discovery catalog from @codemirror/language-data 6.5.2. *)

module Text : Codemirror_ml_language.Language_description.Text
  with type t = Codemirror_unicode.Utf16.t

type javascript = Js | Jsx | Ts | Tsx
type sass = Indented | Scss

type sql_dialect =
  | Cassandra
  | Maria_sql
  | Ms_sql
  | My_sql
  | Plsql
  | Postgre_sql
  | Standard_sql
  | Sqlite

type legacy_mode = private {
  module_name : string;
  export : string;
}
(** The submodule of [@codemirror/legacy-modes/mode/] and its named
    stream parser export. Convert the parser with
    [Codemirror_ml_language.Stream_parser.define] and wrap it with
    [Codemirror_ml_language.Language.Support.create]. *)

type request =
  | Angular
  | Cpp
  | Css
  | Go
  | Html
  | Java
  | Javascript of javascript
  | Jinja
  | Json
  | Less
  | Liquid
  | Markdown
  | Php
  | Python
  | Rust
  | Sass of sass
  | Sql of sql_dialect
  | Vue
  | Wast
  | Xml
  | Yaml
  | Legacy of legacy_mode
  | Legacy_asn1
      (** Invoke the ASN.1 legacy stream parser factory with its defaults. *)

type 'error load_error =
  | Unavailable of request
      (** The host has no provider for this language. *)
  | Failed of { request : request; cause : 'error }
      (** A provider exists and reported a recoverable failure. *)

module Make (Async : Codemirror_ml_language.Language_description.Async) : sig
  module Description :
    module type of struct
      include Codemirror_ml_language.Language_description.Make (Text) (Async)
    end

  type 'error description =
    (Codemirror_ml_language.Language.Support.t, 'error load_error) Description.t

  type 'error loader =
    request ->
    (Codemirror_ml_language.Language.Support.t, 'error load_error) result Async.t
  (** Resolve the requested factory or stream mode using host-selected async
      operations. Serialize access and completion callbacks per description as
      specified by [Description.load]. *)

  val languages : ?load:'error loader -> unit -> 'error description list
  (** Create an independent ordered catalog with empty support caches. The
      loader is called only when a description is loaded. The default returns
      [Error (Unavailable request)]. Reuse the returned list for subsequent
      lookups and loads. *)
end
