module Data = Codemirror_ml_language_data

let support : Data.request -> _ = function
  | Css -> Some (Codemirror_ml_lang_css.css ())
  | Java -> Some (Codemirror_ml_lang_java.java ())
  | Json -> Some (Codemirror_ml_lang_json.json ())
  | Rust -> Some (Codemirror_ml_lang_rust.rust ())
  | Wast -> Some (Codemirror_ml_lang_wast.wast ())
  | Angular | Cpp | Go | Html | Javascript _ | Jinja | Less | Liquid
  | Markdown | Php | Python | Sass _ | Sql _ | Vue | Xml | Yaml
  | Legacy _ | Legacy_asn1 -> None

module Make (Async : Codemirror_ml_language.Language_description.Async) = struct
  module Catalog = Data.Make (Async)

  let languages
      ?(fallback = fun request -> Async.return (Error (Data.Unavailable request)))
      () =
    let load request =
      match support request with
      | Some language -> Async.return (Ok language)
      | None -> fallback request
    in
    Catalog.languages ~load ()
end
