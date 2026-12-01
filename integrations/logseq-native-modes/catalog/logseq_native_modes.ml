module Language = Codemirror_ml_language.Language
module Mode = Codemirror_ml_legacy_modes.Mode

type provider = {
  name : string;
  aliases : string list;
  mimes : string list;
  extensions : string list;
  filename : Codemirror_regexp.t option;
  language : Language.t Lazy.t;
}

let provider name aliases mimes extensions file make =
  let filename =
    Option.map (fun (flags, pattern) -> Mode.regexp ~flags pattern) file
  in
  { name; aliases; mimes; extensions; filename; language = lazy (make ()) }

let rec find lang =
  let entries = Lazy.force entries in
  let lang = String.trim lang in
  let name = String.lowercase_ascii lang in
  let basename = Filename.basename lang in
  let eq value = name = String.lowercase_ascii value in
  let entry =
    match List.find_opt
      (fun entry -> eq entry.name || List.exists eq entry.aliases
                    || List.exists eq entry.mimes) entries with
    | Some _ as found -> found
    | None ->
        match List.find_opt (fun entry ->
          Option.exists (fun file -> Mode.test file (Mode.text basename))
            entry.filename) entries with
        | Some _ as found -> found
        | None ->
            let basename = String.lowercase_ascii basename in
            List.find_opt (fun entry ->
              List.exists (fun extension ->
                let extension = String.lowercase_ascii extension in
                basename = extension
                || String.ends_with ~suffix:("." ^ extension) basename)
                entry.extensions) entries
  in
  Option.map (fun entry -> Lazy.force entry.language) entry

and entries = lazy (
  let code_languages info =
    Option.map
      (fun language -> Codemirror_ml_lang_markdown.Language language)
      (find (Codemirror_ml_state.Utf16.to_utf8 info))
  in
  Mode_data.entries ~code_languages provider)

let names () = List.map (fun entry -> entry.name) (Lazy.force entries)
