module Language = Codemirror_ml_language.Language
module Mode = Codemirror_ml_legacy_modes.Mode

type factory = Language.t * Codemirror_ml_state.Extension.t

type provider = {
  name : string;
  aliases : string list;
  mimes : string list;
  extensions : string list;
  filename : Codemirror_regexp.t option;
  factory : factory Lazy.t;
}

let provider name aliases mimes extensions file make =
  let filename =
    Option.map (fun (flags, pattern) -> Mode.regexp ~flags pattern) file
  in
  { name; aliases; mimes; extensions; filename; factory = lazy (make ()) }

let named_entry entries lang =
  let name = String.lowercase_ascii lang in
  let eq value = name = String.lowercase_ascii value in
  List.find_opt
    (fun entry -> eq entry.name || List.exists eq entry.aliases
                  || List.exists eq entry.mimes) entries

let rec code_languages info =
  (* Fence info strings identify modes by name or MIME, not by filename. *)
  let lang = Codemirror_ml_state.Utf16.to_utf8 info in
  Option.map
    (fun entry ->
      Codemirror_ml_lang_markdown.Language (fst (Lazy.force entry.factory)))
    (named_entry (Lazy.force entries) lang)

and entries = lazy (Mode_data.entries ~code_languages provider)

let names () = List.map (fun entry -> entry.name) (Lazy.force entries)

let find_entry entries lang =
  let lang = String.trim lang in
  let basename = Filename.basename lang in
  match named_entry entries lang with
  | Some _ as found -> found
  | None -> (
      match
        List.find_opt
          (fun entry ->
            Option.exists
              (fun file -> Mode.test file (Mode.text basename))
              entry.filename)
          entries
      with
      | Some _ as found -> found
      | None ->
          let basename = String.lowercase_ascii basename in
          List.find_opt
            (fun entry ->
              List.exists
                (fun extension ->
                  let extension = String.lowercase_ascii extension in
                  basename = extension
                  || String.ends_with ~suffix:("." ^ extension) basename)
                entry.extensions)
            entries)

let find lang =
  match find_entry (Lazy.force entries) lang with
  | Some entry -> Some (fst (Lazy.force entry.factory))
  | None -> None

let find_extension lang =
  match find_entry (Lazy.force entries) lang with
  | Some entry -> Some (snd (Lazy.force entry.factory))
  | None -> None
