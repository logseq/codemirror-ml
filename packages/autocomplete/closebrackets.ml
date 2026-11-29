(* Ported from @codemirror/autocomplete src/closebrackets.ts at
   5e4c57ab8d0bfd0a8428c6c129741f4a47faa8fc.
   Copyright (C) 2018-2021 by Marijn Haverbeke and others. See LICENSE. *)

module State = Codemirror_ml_state
module Editor_state = State.Editor_state
module Selection = State.Editor_selection
module Range = State.Selection_range
module Text = State.Text
module Utf16 = State.Utf16
module Effect = State.State_effect
module Transaction = State.Transaction
module View = Codemirror_ml_view
module Editor_view = View.Editor_view
module Keymap = View.Keymap
module Language = Codemirror_ml_language.Language
module Tree = Lezer_common.Tree
module Node = Lezer_common.Syntax_node

type config = Language.Data.close_brackets = {
  brackets : Utf16.t list option;
  before : Utf16.t option;
  string_prefixes : Utf16.t list option;
}

let language_data : config Editor_state.Language_data.key =
  Language.Data.close_brackets

let default_brackets = List.map Utf16.of_utf8 [ "("; "["; "{"; "'"; "\"" ]
let default_before = Utf16.of_utf8 ")]}:;>"
let defaults = { brackets = None; before = None; string_prefixes = None }

let config_at state pos =
  match Editor_state.language_data_at state language_data pos with
  | config :: _ -> config
  | [] -> defaults

let close_bracket_effect =
  Effect.define
    ~map:(fun pos changes ->
      State.Change_desc.map_pos_tracked changes ~assoc:(-1) ~mode:Track_after
        pos)
    ()

let closed_bracket = State.Range_value.create ~start_side:1 ~end_side:(-1) ()

let bracket_state =
  State.State_field.define
    ~create:(fun _ -> State.Range_set.empty)
    ~update:(fun ranges tr ->
      let ranges =
        State.Range_set.map ranges
          (State.Change_set.desc (Transaction.changes tr))
      in
      let ranges =
        match Transaction.selection tr with
        | Some selection when not (State.Range_set.is_empty ranges) ->
            let head = Range.head (Selection.main selection) in
            let line = Text.line_bounds_at (Transaction.new_doc tr) head in
            State.Range_set.update
              ~filter:(fun from _ _ -> line.from <= from && from <= line.to_)
              ranges
        | _ -> ranges
      in
      let added =
        List.filter_map
          (fun entry ->
            Option.map
              (fun from ->
                State.Range.create ~from ~to_:(from + 1) closed_bracket)
              (Effect.get close_bracket_effect entry))
          (Transaction.effects tr)
      in
      State.Range_set.update ~add:added ~sort:true ranges)
    ()

let closed_bracket_at state pos =
  match Editor_state.field_opt state bracket_state with
  | None -> false
  | Some ranges ->
      let found = ref false in
      State.Range_set.between ranges ~from:pos ~to_:pos (fun from _ _ ->
          if from <> pos then true
          else (
            found := true;
            false));
      !found

let closing = function
  | 0x28 -> 0x29
  | 0x5b -> 0x5d
  | 0x7b -> 0x7d
  | 0x3c -> 0x3e
  | 0xab -> 0xbb
  | 0xbb -> 0xab
  | 0xff3b -> 0xff3d
  | 0xff5b -> 0xff5d
  | code -> if code < 0x80 then code else code + 1

let closing_token token =
  Option.bind (Utf16.code_point_at token 0) (fun code ->
      let code = closing code in
      if code > 0x10ffff then None else Some (Utf16.from_code_point code))

let next_char doc pos =
  let next = Text.slice_string doc ~from:pos ~to_:(pos + 2) () in
  match Utf16.code_point_at next 0 with
  | None -> next
  | Some code -> Utf16.sub next 0 (Utf16.code_point_size code)

let prev_char doc pos =
  let previous = Text.slice_string doc ~from:(pos - 2) ~to_:pos () in
  match Utf16.code_point_at previous 0 with
  | Some code when Utf16.code_point_size code < Utf16.length previous ->
      Utf16.sub previous 1 1
  | _ -> previous

let index_of text needle =
  let needle_length = Utf16.length needle in
  let rec matches i j =
    j = needle_length
    || (Utf16.get text (i + j) = Utf16.get needle j && matches i (j + 1))
  in
  let last = Utf16.length text - needle_length in
  let rec search i =
    if i > last then None else if matches i 0 then Some i else search (i + 1)
  in
  search 0

let edit ?to_ ?insert from =
  State.Change_set.Edit
    {
      from;
      to_;
      insert =
        Option.map
          (fun text -> State.Change_set.Text (Text.of_lines [ text ]))
          insert;
    }

let change ?effects changes range : Editor_state.range_change =
  { range; changes = Some changes; effects = Option.to_list effects }

let closer_at pos = Effect.of_ close_bracket_effect pos

let insert_pair pos ~open_ ~close =
  let middle = pos + Utf16.length open_ in
  change ~effects:(closer_at middle)
    (edit ~insert:(Utf16.append open_ close) pos)
    (Range.cursor middle)

let wrap_range range ~open_ ~close =
  let width = Utf16.length open_ in
  let from = Range.from range and to_ = Range.to_ range in
  change
    ~effects:(closer_at (to_ + width))
    (State.Change_set.Specs [ edit ~insert:open_ from; edit ~insert:close to_ ])
    (Range.range
       ~anchor:(Range.anchor range + width)
       (Range.head range + width))

let skip pos content =
  let after = pos + Utf16.length content in
  change (edit ~to_:after ~insert:content pos) (Range.cursor after)

let by_range state ~user_event handle =
  let all_handled = ref true in
  let changes =
    Editor_state.change_by_range state (fun range ->
        match handle range with
        | Some change -> change
        | None ->
            all_handled := false;
            { range; changes = None; effects = [] })
  in
  if !all_handled then
    Some
      (Editor_state.update state
         [ changes; Transaction.spec ~scroll_into_view:true ~user_event () ])
  else None

let base_category = State.Char_category.categorizer ~word_chars:Utf16.empty

let handle_open state open_ close before =
  let doc = Editor_state.doc state in
  by_range state ~user_event:"input.type" (fun range ->
      if not (Range.is_empty range) then Some (wrap_range range ~open_ ~close)
      else
        let pos = Range.head range in
        let next = next_char doc pos in
        if
          base_category next = State.Char_category.Space
          || Option.is_some (index_of before next)
        then Some (insert_pair pos ~open_ ~close)
        else None)

let handle_close state close =
  let doc = Editor_state.doc state in
  by_range state ~user_event:"input.type" (fun range ->
      let pos = Range.head range in
      if Range.is_empty range && Utf16.equal (next_char doc pos) close then
        Some (skip pos close)
      else None)

let node_start state pos =
  let node = Tree.resolve_inner (Language.syntax_tree state) (pos + 1) in
  Node.from node = pos && Option.is_some (Node.parent node)

let can_start_string_at state pos prefixes =
  let category = Editor_state.char_categorizer state pos in
  let word_before at =
    category (Editor_state.slice_doc state ~from:(at - 1) ~to_:at ()) = Word
  in
  if not (word_before pos) then Some pos
  else
    List.find_map
      (fun prefix ->
        let from = pos - Utf16.length prefix in
        if
          from >= 0
          && Utf16.equal (Editor_state.slice_doc state ~from ~to_:pos ()) prefix
          && not (word_before from)
        then Some from
        else None)
      prefixes

let probably_in_string state pos quote prefixes =
  let node = Tree.resolve_inner ~side:Left (Language.syntax_tree state) pos in
  let quote_width = Utf16.length quote in
  let max_prefix =
    List.fold_left (fun width p -> max width (Utf16.length p)) 0 prefixes
  in
  let rec check_parent node remaining =
    let from = Node.from node in
    let to_ = min (Node.to_ node) (from + quote_width + max_prefix) in
    let start = Editor_state.slice_doc state ~from ~to_ () in
    let quote_pos = index_of start quote in
    match quote_pos with
    | Some i
      when i = 0 || List.exists (Utf16.equal (Utf16.sub start 0 i)) prefixes ->
        let rec check_child = function
          | Some child
            when Node.from child = from
                 && Node.to_ child - from > quote_width + i ->
              let to_ = Node.to_ child in
              if
                Utf16.equal
                  (Editor_state.slice_doc state ~from:(to_ - quote_width) ~to_
                     ())
                  quote
              then false
              else check_child (Node.first_child child)
          | _ -> true
        in
        check_child (Node.first_child node)
    | _ ->
        remaining > 1
        && Node.to_ node = pos
        && Option.fold ~none:false
             ~some:(fun parent -> check_parent parent (remaining - 1))
             (Node.parent node)
  in
  check_parent node 5

let handle_same state token triple prefixes =
  let doc = Editor_state.doc state in
  let width = Utf16.length token in
  let double = Utf16.append token token in
  let pair pos = insert_pair pos ~open_:token ~close:token in
  by_range state ~user_event:"input.type" (fun range ->
      if not (Range.is_empty range) then
        Some (wrap_range range ~open_:token ~close:token)
      else
        let pos = Range.head range in
        let next = next_char doc pos in
        if Utf16.equal next token then
          if node_start state pos then Some (pair pos)
          else if closed_bracket_at state pos then
            let content =
              match triple with
              | Some triple
                when Utf16.equal
                       (Editor_state.slice_doc state ~from:pos
                          ~to_:(pos + (width * 3))
                          ())
                       triple ->
                  triple
              | _ -> token
            in
            Some (skip pos content)
          else None
        else if
          Option.is_some triple
          && Utf16.equal
               (Editor_state.slice_doc state
                  ~from:(pos - (2 * width))
                  ~to_:pos ())
               double
          && Option.fold ~none:false ~some:(node_start state)
               (can_start_string_at state (pos - (2 * width)) prefixes)
        then
          Some
            (change
               ~effects:(closer_at (pos + width))
               (edit ~insert:(Utf16.append double double) pos)
               (Range.cursor (pos + width)))
        else if
          Editor_state.char_categorizer state pos next <> Word
          && Option.is_some (can_start_string_at state pos prefixes)
          && not (probably_in_string state pos token prefixes)
        then Some (pair pos)
        else None)

let insert_bracket state bracket =
  let main = Selection.main (Editor_state.selection state) in
  let config = config_at state (Range.head main) in
  let tokens = Option.value ~default:default_brackets config.brackets in
  let rec find = function
    | [] -> None
    | token :: rest -> (
        match closing_token token with
        | None -> find rest
        | Some close when Utf16.equal bracket token ->
            if Utf16.equal close token then
              let triple = Utf16.concat [ token; token; token ] in
              let triple =
                if List.exists (Utf16.equal triple) tokens then Some triple
                else None
              in
              handle_same state token triple
                (Option.value ~default:[] config.string_prefixes)
            else
              let before =
                match config.before with
                | Some before when Utf16.length before > 0 -> before
                | _ -> default_before
              in
              handle_open state token close before
        | Some close
          when Utf16.equal bracket close
               && closed_bracket_at state (Range.from main) ->
            handle_close state close
        | Some _ -> find rest)
  in
  find tokens

let delete_bracket_pair ~state ~dispatch =
  if Editor_state.read_only state then false
  else
    let main = Selection.main (Editor_state.selection state) in
    let config = config_at state (Range.head main) in
    let tokens = Option.value ~default:default_brackets config.brackets in
    let doc = Editor_state.doc state in
    let transaction =
      by_range state ~user_event:"delete.backward" (fun range ->
          if not (Range.is_empty range) then None
          else
            let head = Range.head range in
            let before = prev_char doc head and after = next_char doc head in
            List.find_map
              (fun token ->
                if Utf16.length token = 0 || not (Utf16.equal token before) then
                  None
                else
                  match closing_token token with
                  | Some close when Utf16.equal close after ->
                      let width = Utf16.length token in
                      let from = head - width in
                      Some
                        (change
                           (edit ~to_:(head + width) from)
                           (Range.cursor from))
                  | _ -> None)
              tokens)
    in
    match transaction with
    | Some tr ->
        dispatch tr;
        true
    | None -> false

let close_brackets_keymap =
  [
    Keymap.state_binding
      ~key:(Result.get_ok (Keymap.parse_shortcut "Backspace"))
      ~run:(Keymap.state_command delete_bracket_pair)
      ();
  ]

let handle_input view event =
  let state = Editor_view.state view in
  if Editor_view.composing view || Editor_state.read_only state then false
  else
    match View.View_event.get View.View_event.before_input event with
    | Some text
      when Option.fold ~none:false
             ~some:(fun code -> Utf16.code_point_size code = Utf16.length text)
             (Utf16.code_point_at text 0) -> (
        match insert_bracket state text with
        | Some tr -> Result.is_ok (Editor_view.dispatch view tr)
        | None -> false)
    | _ -> false

let extension =
  State.Extension.group
    [
      Editor_view.event_handlers [ ("beforeinput", handle_input) ];
      State.State_field.extension bracket_state;
    ]

let close_brackets () = extension
