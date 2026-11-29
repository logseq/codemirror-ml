(* Ported from @codemirror/lang-xml 6.1.0 src/xml.ts.
   Copyright (C) 2018-2021 by Marijn Haverbeke and others. MIT. *)

open Codemirror_ml_language
open Codemirror_ml_state
open Lezer_common
include Complete

module Node = Syntax_node
module View = Codemirror_ml_view.Editor_view
module Domchange = Codemirror_ml_view.Domchange
module Autocomplete = Codemirror_ml_autocomplete.Editor

let utf16 = Utf16.of_utf8
let whitespace = Xml_text.is_whitespace

let after_space text =
  let length = Utf16.length text in
  let rec skip pos =
    if pos < length && whitespace (Utf16.get text pos) then skip (pos + 1)
    else pos
  in
  skip 0

let starts_close text pos =
  pos + 1 < Utf16.length text && Utf16.get text pos = 60
  && Utf16.get text (pos + 1) = 47

let tag_name node = Node.get_child node (Node_type.Name "TagName")

let xml_language =
  let open Indent in
  let element_indent tree =
    let cx = Tree_indent_context.context tree in
    let text = Tree_indent_context.text_after tree in
    let closing = starts_close text (after_space text) in
    let from = Node.from (Tree_indent_context.node tree) in
    Some (Indent_context.line_indent cx from + if closing then 0 else Indent_context.unit cx)
  in
  let tag_indent tree =
    let cx = Tree_indent_context.context tree in
    let from = Node.from (Tree_indent_context.node tree) in
    Some (Indent_context.column cx from + Indent_context.unit cx)
  in
  let fold_element node _ =
    match Node.first_child node with
    | Some first when Node.name first = "OpenTag" ->
        let to_ =
          match Node.last_child node with
          | Some last when Node.name last = "CloseTag" -> Node.from last
          | _ -> Node.to_ node
        in
        Some (Range.make ~from:(Node.to_ first) ~to_)
    | _ -> None
  in
  let props =
    [
      Node_prop.add indent_node_prop
        (Node_type.match_
           [ ("Element", element_indent); ("OpenTag CloseTag SelfClosingTag", tag_indent) ]);
      Node_prop.add Fold.fold_node_prop (Node_type.match_ [ ("Element", fold_element) ]);
      Node_prop.add Language.bracket_matching_handle
        (Node_type.match_ [ ("OpenTag CloseTag", tag_name) ]);
    ]
  in
  let open Language.Data in
  let data =
    empty
    |> set comment_tokens
         { line = None; block = Some { opening = utf16 "<!--"; closing = utf16 "-->" } }
    |> set indent_on_input_rule (fun text ->
           let pos = after_space text in
           pos + 2 = Utf16.length text && starts_close text pos)
  in
  Language.Lr_language.define ~name:"xml" ~language_data:data
    (Lezer_lr.Parse.configure ~props Lezer_xml.parser)

let language = Language.Lr_language.language xml_language
let gt = utf16 ">"
let slash = utf16 "/"

let element_name state head = function
  | None -> Utf16.empty
  | Some node -> (
      match Option.bind (Node.first_child node) tag_name with
      | None -> Utf16.empty
      | Some name ->
          Editor_state.slice_doc state ~from:(Node.from name)
            ~to_:(min head (Node.to_ name)) ())

let closed node =
  Option.exists (fun last -> Node.name last = "CloseTag")
    (Option.bind node Node.last_child)

type input_handler =
  View.t -> Domchange.edit -> default:(unit -> Transaction.t) -> bool

type input_handler_facet = (input_handler, input_handler list) Facet.t

let close_tags_in view text base =
  let state = Transaction.state base in
  let tree = Language.syntax_tree state in
  let char_at pos =
    Editor_state.slice_doc state ~from:pos ~to_:(pos + 1) ()
  in
  let needs_completion = ref false in
  let change (range : Selection_range.t) : Editor_state.range_change =
    let head = Selection_range.head range in
    let unchanged = { Editor_state.range; changes = None; effects = [] } in
    if head = 0 || not (Utf16.equal (char_at (head - 1)) text) then unchanged
    else
      let after = Tree.resolve_inner ~side:Left tree head in
      let candidate =
        match Node.name after with
        | "EndTag" when Utf16.equal text gt ->
            Some (Option.bind (Node.parent after) Node.parent, false)
        | "StartCloseTag" when Utf16.equal text slash && Node.from after = head - 2 ->
            Some (Node.parent after, true)
        | _ -> None
      in
      match candidate with
      | Some (element, move_cursor) when not (closed element) ->
          let name = element_name state head element in
          if Utf16.length name = 0 then unchanged
          else (
            needs_completion := true;
            let prefix = if move_cursor then Utf16.empty else utf16 "</" in
            let insert = Utf16.concat [ prefix; name; gt ] in
            let to_ = head + Bool.to_int (Utf16.equal (char_at head) gt) in
            let range =
              if move_cursor then Selection_range.cursor ~assoc:(-1) (head + Utf16.length insert)
              else range
            in
            {
              Editor_state.range;
              changes =
                Some (Change_set.Edit { from = head; to_ = Some to_; insert = Some (Change_set.String insert) });
              effects = [];
            })
      | _ -> unchanged
  in
  let completion = Editor_state.change_by_range state change in
  if not !needs_completion then false
  else
    let finished =
      Editor_state.update state
        [ completion; Transaction.spec ~user_event:"input.complete" ~scroll_into_view:true () ]
    in
    match View.dispatch_transactions view [ base; finished ] with
    | Ok () -> true
    | Error _ -> false

let close_after_input view (edit : Domchange.edit) ~default =
  let from = edit.replaced.from_ and to_ = edit.replaced.to_ in
  let before = View.state view in
  if View.composing view || Editor_state.read_only before || from <> to_
     || Text.length edit.inserted <> 1
  then false
  else
    let text = Text.to_string edit.inserted in
    (Utf16.equal text gt || Utf16.equal text slash)
    && Language.is_active_at language before ~side:Before from
    && close_tags_in view text (default ())

let auto_close_tags facet = Facet.of_ facet close_after_input

let xml ?(elements = []) ?(attributes = []) ?input_handler ?auto_close_tags:close_tags () =
  let data =
    Language.Data.empty
    |> Language.Data.set Autocomplete.language_data (complete_from_schema elements attributes)
  in
  let completion = Facet.of_ (Language.data language) data in
  let support =
    match input_handler with
    | Some facet when Option.value ~default:true close_tags ->
        Extension.group [ completion; auto_close_tags facet ]
    | _ -> completion
  in
  Language.Support.create ~support language
