(* Ported from @codemirror/lang-markdown src/markdown.ts at
   7c1d1986d689b603d4e65e2b578a008321e764b4.
   Copyright (C) 2018-2021 by Marijn Haverbeke and others. See LICENSE. *)

open Codemirror_ml_state
open Codemirror_ml_language
open Lezer_common
module Node = Syntax_node

let data =
  let block : Language.Data.block_comment =
    { opening = Utf16.of_utf8 "<!--"; closing = Utf16.of_utf8 "-->" }
  in
  Language.define_language_facet
    ~base:
      (Language.Data.set Language.Data.comment_tokens
         { line = None; block = Some block }
         Language.Data.empty)
    ()

let heading_prop = Node_prop.create ()

let heading_level type_ =
  let name = Node_type.name type_ in
  let len = String.length name in
  if
    (len = 11 && String.starts_with ~prefix:"ATXHeading" name)
    || (len = 14 && String.starts_with ~prefix:"SetextHeading" name)
  then
    match name.[len - 1] with
    | '0' .. '9' as digit -> Some (Stdlib.Char.code digit - Stdlib.Char.code '0')
    | _ -> None
  else None

let fold_after_first_line node state =
  let line = Text.line_bounds_at (Editor_state.doc state) (Node.from node) in
  Some { Fold.from = line.to_; to_ = Node.to_ node }

let commonmark_props =
  let fold type_ =
    if
      (not (Node_type.matches type_ (Name "Block")))
      || Option.is_some (heading_level type_)
      || List.mem (Node_type.name type_)
           [ "Document"; "BulletList"; "OrderedList" ]
    then None
    else Some fold_after_first_line
  in
  [
    Node_prop.add Fold.fold_node_prop fold;
    Node_prop.add heading_prop heading_level;
    Node_prop.add Indent.indent_node_prop
      (Node_type.match_ [ ("Document", fun _ -> None) ]);
    Node_prop.add Language.language_data_prop
      (Node_type.match_ [ ("Document", data) ]);
  ]

let extended_props =
  [
    Node_prop.add Fold.fold_node_prop
      (Node_type.match_ [ ("Table", fold_after_first_line) ]);
  ]

let section_end node level =
  let rec last node =
    match Node.next_sibling node with
    | Some next -> (
        match heading_level (Node.node_type next) with
        | Some next_level when next_level <= level -> Node.to_ node
        | _ -> last next)
    | None -> Node.to_ node
  in
  last node

let header_indent =
  let fold state start stop =
    let rec search = function
      | Some node when Node.from node >= start -> (
          match Node.prop node heading_prop with
          | Some level ->
              let to_ = section_end node level in
              if to_ > stop then Some { Fold.from = stop; to_ }
              else search (Node.parent node)
          | None -> search (Node.parent node))
      | _ -> None
    in
    let node =
      Tree.resolve_inner ~side:Left (Language.syntax_tree state) stop
    in
    search (Some node)
  in
  Facet.of_ Fold.fold_service fold

type code_language =
  | Language of Language.t
  | Description of {
      support : unit -> Language.Support.t option;
      load : unit -> Parse_context.readiness;
    }

type code_languages = Utf16.t -> code_language option

let info_word text =
  let length = Utf16.length text in
  let rec stop pos =
    if pos < length && not (Markdown_text.is_whitespace (Utf16.get text pos))
    then stop (pos + 1)
    else pos
  in
  Utf16.sub text 0 (stop 0)

let get_code_parser ?code_languages ?default_code_language info =
  let found =
    if Utf16.length info = 0 then None
    else Option.bind code_languages (fun select -> select (info_word info))
  in
  match found with
  | Some (Language lang) -> Some (Language.parser lang)
  | Some (Description { support; load }) -> (
      match support () with
      | Some support ->
          Some (Language.parser (Language.Support.language support))
      | None -> Some (Parse_context.skipping_parser ~until:(load ()) ()))
  | None -> Option.map Language.parser default_code_language

module Descriptions
    (Text : Language.Description.Text with type t = Utf16.t)
    (Async : Language.Description.Async) =
struct
  module Description = Language.Description.Make (Text) (Async)

  let of_description
      ?(on_error = fun _ -> Failure "Could not load fenced code language")
      description =
    let load () =
      let pending = Description.load description in
      fun notify ->
        ignore
          (Async.map
             (fun result ->
               notify
                 (Result.map_error on_error (Result.map (fun _ -> ()) result)))
             pending)
    in
    Description { support = (fun () -> Description.support description); load }

  let of_list ?on_error descriptions info =
    Option.map (of_description ?on_error)
      (Description.match_language_name ~fuzzy:true descriptions info)
end
