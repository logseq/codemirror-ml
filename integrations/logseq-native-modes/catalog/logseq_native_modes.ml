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

let entries = Mode_data.entries provider
let names () = List.map (fun entry -> entry.name) entries

let find lang =
  let lang = String.trim lang in
  let name = String.lowercase_ascii lang in
  let basename = Filename.basename lang in
  let extension =
    match String.rindex_opt basename '.' with
    | Some pos -> String.sub basename (pos + 1) (String.length basename - pos - 1)
    | None -> basename
  in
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
            let extension = String.lowercase_ascii extension in
            List.find_opt (fun entry ->
              List.exists (fun value -> extension = String.lowercase_ascii value)
                entry.extensions) entries
  in
  Option.map (fun entry -> Lazy.force entry.language) entry
