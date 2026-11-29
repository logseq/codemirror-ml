(* Port of CodeMirror lang-html src/html.ts at de1fbd825c6f5b2a3d4c7a6bceba328b8e4ad036.
   Copyright (C) 2018-2021 by Marijn Haverbeke and others. MIT. *)

module Css = Codemirror_ml_lang_css
module Javascript = Codemirror_ml_lang_javascript
module Lr_language = Codemirror_ml_language.Language.Lr_language

let attr attrs name =
  Option.value (Lezer_html.Attributes.find_opt name attrs) ~default:""

let remove_prefix prefix text =
  if String.starts_with ~prefix text then
    String.sub text (String.length prefix)
      (String.length text - String.length prefix)
  else text

let json_type attrs =
  let value = String.lowercase_ascii (attr attrs "type") in
  match value with
  | "importmap" | "speculationrules" | "application/json" -> true
  | _ ->
      let prefix = "application/" and suffix = "+json" in
      let first = String.length prefix in
      let length = String.length value - first - String.length suffix in
      String.starts_with ~prefix value
      && String.ends_with ~suffix value
      && length > 0
      &&
      let subtype = String.sub value first length in
      (* The upstream non-dotAll regexp excludes the four JS line breaks. *)
      let rec has_line_break i =
        i < length
        &&
        match subtype.[i] with
        | '\n' | '\r' -> true
        | '\xe2'
          when i + 2 < length
               && subtype.[i + 1] = '\x80'
               && (subtype.[i + 2] = '\xa8' || subtype.[i + 2] = '\xa9') ->
            true
        | _ -> has_line_break (i + 1)
      in
      not (has_line_break 0)

let javascript_type attrs =
  let value = String.lowercase_ascii (attr attrs "type") in
  match value with
  | "" | "module" -> true
  | _ -> (
      let mime =
        if String.starts_with ~prefix:"text/" value then
          remove_prefix "text/" value
        else remove_prefix "application/" value
      in
      (not (String.equal mime value))
      &&
      match remove_prefix "x-" mime with
      | "javascript" | "ecmascript" -> true
      | _ -> false)

let css_type attrs =
  let lang = attr attrs "lang" in
  (lang = "" || lang = "css")
  &&
  match String.lowercase_ascii (attr attrs "type") with
  | "" -> true
  | value -> (
      match value |> remove_prefix "text/" |> remove_prefix "x-" with
      | "stylesheet" | "css" -> true
      | _ -> false)

let javascript = Lr_language.parser Javascript.javascript_language
let css = Lr_language.parser Css.css_language

let default_languages =
  let script attrs parser : Lezer_html.tag =
    {
      tag = "script";
      attrs = Some attrs;
      parser = Lezer_lr.Parse.as_parser parser;
    }
  in
  [
    script
      (fun attrs ->
        attr attrs "type" = "text/typescript" || attr attrs "lang" = "ts")
      (Lr_language.parser Javascript.typescript_language);
    script
      (fun attrs ->
        match attr attrs "type" with
        | "text/babel" | "text/jsx" -> true
        | _ -> false)
      (Lr_language.parser Javascript.jsx_language);
    script
      (fun attrs -> attr attrs "type" = "text/typescript-jsx")
      (Lr_language.parser Javascript.tsx_language);
    script json_type
      (Lezer_lr.Parse.configure ~top:"SingleExpression" javascript);
    script javascript_type javascript;
    {
      tag = "style";
      attrs = Some css_type;
      parser = Lezer_lr.Parse.as_parser css;
    };
  ]

let default_attributes =
  let css_styles = Lezer_lr.Parse.configure ~top:"Styles" css in
  let javascript = Lezer_lr.Parse.as_parser javascript in
  let attr name parser : Lezer_html.attribute =
    { name; tag_name = None; parser }
  in
  attr "style" (Lezer_lr.Parse.as_parser css_styles)
  :: List.map (fun name -> attr name javascript) Schema_data.event_attributes

let wrap ?(languages = []) ?(attributes = []) () =
  Lezer_html.configure_nesting
    ~tags:(languages @ default_languages)
    ~attributes:(attributes @ default_attributes)
    ()
