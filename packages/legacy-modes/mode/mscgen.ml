(* Ported from @codemirror/legacy-modes at cee55a6909d5497a48960d19ed7d53ce8e5d59a7.
   Copyright (C) 2018-2021 by Marijn Haverbeke and others. See LICENSE. *)

module Stream = Mode.Stream
module Text = Mode.Text

type state = { mutable in_comment : bool; mutable in_string : bool }

let ascii_lower unit = if unit >= 65 && unit <= 90 then unit + 32 else unit

let ascii_word unit =
  (unit >= 97 && unit <= 122)
  || (unit >= 65 && unit <= 90)
  || (unit >= 48 && unit <= 57)
  || unit = 95

let at line index = if index < Text.length line then Text.get line index else -1

let rec skip_while line index keep =
  let unit = at line index in
  if unit >= 0 && keep unit then skip_while line (index + 1) keep else index

let literal_matches line start literal =
  let length = String.length literal in
  let rec loop offset =
    offset = length
    || ascii_lower (Text.get line (start + offset)) = Char.code literal.[offset]
       && loop (offset + 1)
  in
  length <= Text.length line - start && loop 0

let compile_literals ~boundary literals =
  let buckets = Array.make 128 [] in
  List.iter
    (fun literal ->
      let key = Char.code literal.[0] in
      buckets.(key) <- literal :: buckets.(key))
    (List.rev literals);
  let rec take stream line start = function
    | [] -> false
    | literal :: rest ->
        let stop = start + String.length literal in
        if
          literal_matches line start literal
          && ((not boundary) || not (ascii_word (at line stop)))
        then (
          Stream.set_pos stream stop;
          true)
        else take stream line start rest
  in
  fun stream line start ->
    let unit = ascii_lower (at line start) in
    unit >= 0
    && unit < Array.length buckets
    && take stream line start buckets.(unit)

let arcs =
  compile_literals ~boundary:false
    [
      "|||";
      "...";
      "---";
      "--";
      "<->";
      "==";
      "<<=>>";
      "<=>";
      "..";
      "<<>>";
      "::";
      "<:>";
      "->";
      "=>>";
      "=>";
      ">>";
      ":>";
      "<-";
      "<<=";
      "<=";
      "<<";
      "<:";
      "x-";
      "-x";
    ]

let common_keywords =
  [
    "hscale";
    "width";
    "arcgradient";
    "wordwraparcs";
    "note";
    "abox";
    "rbox";
    "box";
  ]

let extended_keywords =
  [
    "wordwrapentities";
    "watermark";
    "alt";
    "else";
    "opt";
    "break";
    "par";
    "seq";
    "strict";
    "neg";
    "critical";
    "ignore";
    "consider";
    "assert";
    "loop";
    "ref";
    "exc";
  ]
  @ common_keywords

let common_attributes =
  [
    "label";
    "idurl";
    "id";
    "url";
    "linecolor";
    "linecolour";
    "textcolor";
    "textcolour";
    "textbgcolor";
    "textbgcolour";
    "arclinecolor";
    "arclinecolour";
    "arctextcolor";
    "arctextcolour";
    "arctextbgcolor";
    "arctextbgcolour";
    "arcskip";
  ]

let common_constants = [ "true"; "false"; "on"; "off" ]

let skip_comment_text line start =
  skip_while line start (fun unit -> unit <> 42 && unit <> 47)

let rec skip_open_string line index =
  match at line index with
  | -1 | 34 -> index
  | 92 when at line (index + 1) = 34 -> skip_open_string line (index + 2)
  | _ -> skip_open_string line (index + 1)

let make ~keywords ~constants ?attributes () =
  let keywords = compile_literals ~boundary:true keywords in
  let constants = compile_literals ~boundary:false constants in
  (* The pin puts this flag on the dialect configuration. Fresh and copied
     states of a dialect share it, while other dialects remain independent. *)
  let in_attribute_list = ref false in
  let attributes = Option.map (compile_literals ~boundary:true) attributes in
  let token stream state =
    let line = Stream.string stream in
    let start = Stream.pos stream in
    let first = at line start in
    let advance stop = Stream.set_pos stream stop in
    if first = 123 || first = 125 then (
      advance (start + 1);
      Some "bracket")
    else if (not state.in_comment) && first = 47 && at line (start + 1) = 42
    then (
      advance (skip_comment_text line (start + 2));
      state.in_comment <- true;
      Some "comment")
    else if
      (not state.in_comment)
      && (first = 35 || (first = 47 && at line (start + 1) = 47))
    then (
      Stream.skip_to_end stream;
      Some "comment")
    else if state.in_comment then (
      let stop = skip_comment_text line start in
      if at line stop = 42 && at line (stop + 1) = 47 then (
        advance (stop + 2);
        state.in_comment <- false)
      else Stream.skip_to_end stream;
      Some "comment")
    else if (not state.in_string) && first = 34 then (
      advance (skip_open_string line (start + 1));
      state.in_string <- true;
      Some "string")
    else if state.in_string then (
      let stop = skip_while line start (fun unit -> unit <> 34) in
      if stop < Text.length line then (
        advance (stop + 1);
        state.in_string <- false)
      else Stream.skip_to_end stream;
      Some "string")
    else if keywords stream line start || arcs stream line start then
      Some "keyword"
    else if first = 61 then (
      advance (start + 1);
      Some "operator")
    else if constants stream line start then Some "variable"
    else
      match attributes with
      | Some _ when (not !in_attribute_list) && first = 91 ->
          in_attribute_list := true;
          advance (start + 1);
          Some "bracket"
      | Some matches when !in_attribute_list && matches stream line start ->
          Some "attribute"
      | Some _ when !in_attribute_list && first = 93 ->
          in_attribute_list := false;
          advance (start + 1);
          Some "bracket"
      | _ ->
          if first >= 0 then advance (start + 1);
          None
  in
  Mode.Parser.create ~name:"mscgen"
    ~language_data:(Mode.data ~line:"#" ~block:("/*", "*/") [])
    ~start_state:(fun _ -> { in_comment = false; in_string = false })
    ~copy_state:(fun { in_comment; in_string } -> { in_comment; in_string })
    token

let mscgen =
  make ~keywords:("msc" :: common_keywords) ~constants:common_constants
    ~attributes:common_attributes ()

let msgenny =
  make ~keywords:extended_keywords ~constants:("auto" :: common_constants) ()

let xu =
  make
    ~keywords:("msc" :: "xu" :: extended_keywords)
    ~constants:("auto" :: common_constants)
    ~attributes:
      (common_attributes @ [ "title"; "deactivate"; "activate"; "activation" ])
    ()
