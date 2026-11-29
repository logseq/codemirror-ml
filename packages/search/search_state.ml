(* Adapted from CodeMirror search.ts and selection-match.ts at d1153bef3f36.
   Copyright (C) 2018-2022 Marijn Haverbeke and others. MIT licensed. *)

open Codemirror_ml_state
module Unicode = Codemirror_unicode
module Regex = Codemirror_regexp

type query = Editor_state.t Search_core.query
type match_ = String of Search_core.string_match | Regexp of Search_core.regexp_match

let query ?replace ?case_sensitive ?literal ?regexp ?whole_word ?test search =
  Search_core.query ?replace:(Option.map Search_text.of_utf16 replace)
    ?case_sensitive ?literal ?regexp ?whole_word ?test (Search_text.of_utf16 search)

module Engine = Regexp_cursor.Make (struct
  type compiled = Regex.t
  type subject = Regex.Utf16.t
  type error = Regex.compile_error

  let prepare text =
    Regex.Utf16.init (Search_text.length text) (Search_text.get text)

  let compile ~pattern ~ignore_case =
    Regex.compile ~flags:(if ignore_case then "gmui" else "gmu") (prepare pattern)

  let exec compiled subject ~from =
    let to_span { Regex.start; stop } = Search_text.{ from = start; to_ = stop } in
    let found, _ = Regex.exec ~last_index:from compiled subject in
    Option.map
      (fun m ->
        let captures =
          Array.init (Regex.capture_count m) (fun i ->
              Option.map to_span (Regex.capture m (i + 1)))
        in
        let named_groups =
          match Regex.named_captures m with
          | None -> []
          | Some groups ->
              List.map
                (fun (name, range) ->
                  (Search_text.of_code_units (Regex.Utf16.to_code_units name),
                   Option.map to_span range))
                groups
        in
        { Regexp_cursor.full_match = to_span (Regex.span m); captures; named_groups })
      found
end)

let regexp_backend = Engine.backend ()
let valid = Search_core.valid ~valid_regexp:regexp_backend.valid_pattern

let transform f text =
  Search_text.of_utf16 (f (Search_text.to_utf16 text))

let nfkd = transform Unicode.Normalize.nfkd
let lowercase = transform Unicode.Case.to_lowercase

let ascii_fold spec =
  if spec.Search_core.case_sensitive then Search_cursor.Identity
  else Search_cursor.Lowercase

let ascii = Array.init 128 Utf16.from_code_point

let environment state =
  let doc = Search_text.of_document (Editor_state.doc state) in
  let head = Selection_range.head (Editor_selection.main (Editor_state.selection state)) in
  let categorize = lazy (Editor_state.char_categorizer state head) in
  let is_word text =
    let length = Search_text.length text in
    length <> 0
    && let cluster =
         if length = 1 && Search_text.get text 0 < 0x80 then
           ascii.(Search_text.get text 0)
         else Search_text.to_utf16 text
       in
       (Lazy.force categorize) cluster = Char_category.Word
  in
  let last_buffer = ref None in
  let cluster_break input position direction =
    let length = Search_text.length input in
    let ascii_at index = Search_text.get input index < 0x80 in
    let general forward =
      let buffer =
        match !last_buffer with
        | Some (source, buffer) when source == input -> buffer
        | _ ->
            let buffer = Search_text.to_utf16 input in
            last_buffer := Some (input, buffer);
            buffer
      in
      Grapheme.find_cluster_break buffer ~forward position
    in
    match direction with
    | Search_core.Forward ->
        if position = length then position
        else if ascii_at position && (position + 1 = length || ascii_at (position + 1))
        then position + 1
        else general true
    | Backward ->
        if position <= 1 then 0
        else if ascii_at (position - 1) && ascii_at (position - 2) then position - 1
        else general false
  in
  { Search_core.doc; context = state; unicode = { nfkd; lowercase; cluster_break }; is_word }

let open_cursor ?from ?to_ env (spec : query) =
  if spec.regexp then
    Result.map (fun next () -> Option.map (fun m -> Regexp m) (next ()))
      (Search_core.regexp_query_cursor regexp_backend ?from ?to_ env spec)
  else
    let cursor =
      Search_core.string_query_cursor ~normalize_ascii:(ascii_fold spec) ?from ?to_ env spec
    in
    Ok (fun () -> Option.map (fun m -> String m) (Search_core.next cursor))

let get_cursor ?from ?to_ state spec = open_cursor ?from ?to_ (environment state) spec

let get_document_cursor ?from ?to_ doc spec =
  get_cursor ?from ?to_ (Editor_state.create ~doc:(Change.Set.Text doc) ()) spec

type config = Config.t

let case_sensitive_field = Config.field ~equal:Bool.equal "caseSensitive"
let literal_field = Config.field ~equal:Bool.equal "literal"
let regexp_field = Config.field ~equal:Bool.equal "regexp"
let whole_word_field = Config.field ~equal:Bool.equal "wholeWord"

let configure ?case_sensitive ?literal ?regexp ?whole_word () =
  let set field value config =
    match value with Some setting -> Config.set config field setting | None -> config
  in
  Config.empty
  |> set case_sensitive_field case_sensitive
  |> set literal_field literal
  |> set regexp_field regexp
  |> set whole_word_field whole_word

let config_facet =
  Facet.define ~combine:(fun configs ->
      match Config.combine_config configs with
      | Ok config -> config
      | Error (Config.Conflict field) ->
          invalid_arg ("Conflicting search configuration: " ^ field)) ()

let escaped_newlines =
  let escape = Utf16.of_utf8 "\\n" in
  fun text ->
    let finish = Utf16.length text in
    let rec scan start pos parts =
      if pos = finish then
        if start = 0 then text
        else Utf16.concat (List.rev (Utf16.sub text start (finish - start) :: parts))
      else if Utf16.get text pos = 10 then
        scan (pos + 1) (pos + 1) (escape :: Utf16.sub text start (pos - start) :: parts)
      else scan start (pos + 1) parts
    in
    scan 0 0 []

let range_span range =
  Search_text.{ from = Selection_range.from range; to_ = Selection_range.to_ range }

let main_span state = range_span (Editor_selection.main (Editor_state.selection state))

let slice_doc state { Search_text.from; to_ } =
  Editor_state.slice_doc state ~from ~to_ () |> Search_text.of_utf16

let default_query ?fallback state =
  let { Search_text.from; to_ } = main_span state in
  let selection =
    if to_ - from > 100 then Utf16.empty
    else Editor_state.slice_doc state ~from ~to_ ()
  in
  match fallback with
  | Some query when Utf16.length selection = 0 -> query
  | _ ->
    let config = Editor_state.facet state config_facet in
    let get field from_query =
      match fallback with
      | Some spec -> from_query spec
      | None -> Option.value (Config.get config field) ~default:false
    in
    let literal = get literal_field (fun spec -> spec.Search_core.literal) in
    query
      ~case_sensitive:(get case_sensitive_field (fun spec -> spec.case_sensitive))
      ~literal ~regexp:(get regexp_field (fun spec -> spec.regexp))
      ~whole_word:(get whole_word_field (fun spec -> spec.whole_word))
      (if literal then selection else escaped_newlines selection)

let set_search_query = State_effect.define ()
let toggle_panel = State_effect.define ()

type field_value = { query : query; valid : bool; panel_open : bool }

let field_value ~panel_open query = { query; valid = valid query; panel_open }

let field =
  State_field.define ~create:(fun state -> field_value ~panel_open:false (default_query state))
    ~update:(fun value transaction ->
      List.fold_left
        (fun value item ->
          match State_effect.get set_search_query item with
          | Some query -> field_value ~panel_open:value.panel_open query
          | None ->
            match State_effect.get toggle_panel item with
            | Some panel_open -> { value with panel_open }
            | None -> value)
        value (Transaction.effects transaction))
    ()

let search ?config () =
  let extension = State_field.extension field in
  match config with
  | None -> extension
  | Some config -> Extension.group [ Facet.of_ config_facet config; extension ]

let get_search_query state =
  match Editor_state.field_opt state field with
  | None -> default_query state
  | Some value -> value.query

let installed state = Editor_state.field_opt state field
let search_panel_open state =
  match installed state with Some value -> value.panel_open | None -> false

let highlight_margin = 250

let iter_highlight_matches state spec ~from ~to_ add =
  let margin =
    if spec.Search_core.regexp then highlight_margin else Search_text.length spec.unquoted
  in
  let from = max 0 (from - margin) in
  let to_ = min (Text.length (Editor_state.doc state)) (to_ + margin) in
  match get_cursor ~from ~to_ state spec with
  | Error _ -> ()
  | Ok next ->
    let rec scan () =
      match next () with
      | None -> ()
      | Some (String { span; _ } | Regexp { span; _ }) ->
        add span;
        scan ()
    in
    scan ()

let selection_of_span { Search_text.from; to_ } = Editor_selection.single ~head:to_ from
let range_of_span { Search_text.from; to_ } = Selection_range.range ~anchor:from to_

let span_of_match = function String { span; _ } | Regexp { span; _ } -> span

let to_plan = function
  | String { span; precise } as content -> Search_actions.{ span; precise; content }
  | Regexp { span; _ } as content -> Search_actions.{ span; precise = true; content }

let find env (spec : query) direction selection =
  if spec.regexp then
    Result.map (Option.map (fun m -> Regexp m))
      (Search_core.find_regexp regexp_backend env spec ~direction ~selection)
  else
    Ok (Option.map (fun m -> String m)
      (Search_core.find_string ~normalize_ascii:(ascii_fold spec) env spec ~direction ~selection))

let with_query command ~state ~dispatch =
  match Editor_state.field_opt state field with
  | Some { query; valid = true; _ } -> command (environment state) query ~state ~dispatch
  | _ -> false

let dispatch_spec state dispatch spec =
  dispatch (Editor_state.update state [ spec ]);
  true

let navigate ?effects direction =
  with_query (fun env spec ~state ~dispatch ->
      let { Search_text.from; to_ } = main_span state in
      let pos = if direction = Search_core.Forward then to_ else from in
      match find env spec direction { from = pos; to_ = pos } with
      | Ok (Some found) ->
          let span = span_of_match found in
          let selection = selection_of_span span in
          let scroll_into_view, effects =
            match effects with
            | Some make -> false, make span (Editor_selection.main selection)
            | None -> true, []
          in
          dispatch_spec state dispatch
            (Transaction.spec ~selection ~effects ~scroll_into_view ~user_event:"select.search" ())
      | Ok None | Error _ -> false)

let find_next = navigate Search_core.Forward
let find_previous = navigate Search_core.Backward

let select_matches =
  with_query (fun env spec ~state ~dispatch ->
      match open_cursor env spec with
      | Error _ -> false
      | Ok next ->
          let rec gather count ranges =
            match next () with
            | None -> Some (List.rev ranges)
            | Some _ when count = 1000 -> None
            | Some found ->
                gather (count + 1) (range_of_span (span_of_match found) :: ranges)
          in
          match gather 0 [] with
          | None | Some [] -> false
          | Some ranges ->
              let selection = Editor_selection.create ranges in
              dispatch_spec state dispatch
                (Transaction.spec ~selection ~user_event:"select.search.matches" ()))

let selection_range range =
  Selection_match.{ anchor = Selection_range.anchor range; head = Selection_range.head range }

let literal_match_spans doc query ({ Search_text.from; to_ } : Search_text.span) =
  let cursor =
    Search_cursor.create ~nfkd ~normalize_ascii:Search_cursor.Identity ~from ~to_ ~query doc
  in
  Seq.of_dispenser (fun () -> Option.map (fun m -> m.Search_cursor.span) (Search_cursor.next cursor))

let select_selection_matches ~state ~dispatch =
  let doc = Search_text.of_document (Editor_state.doc state) in
  let selections =
    List.map selection_range (Editor_selection.ranges (Editor_state.selection state))
  in
  match Search_actions.select_selection_matches ~document_length:(Search_text.length doc)
          ~selections ~slice:(slice_doc state) ~matches:(literal_match_spans doc) with
  | None -> false
  | Some (ranges, main_index) ->
      let selection = Editor_selection.create ~main_index (List.map range_of_span ranges) in
      dispatch_spec state dispatch
        (Transaction.spec ~selection ~user_event:"select.search.matches" ())

let select_next_occurrence_with_scroll ?scroll ~state ~dispatch () =
  let doc = Search_text.of_document (Editor_state.doc state) in
  let selection = Editor_state.selection state in
  let selections = List.map selection_range (Editor_selection.ranges selection) in
  let main = selection_range (Editor_selection.main selection) in
  let word_at pos = Option.map range_span (Editor_state.word_at state pos) in
  match Selection_match.next_occurrence ~document_length:(Search_text.length doc)
          ~selections ~main ~slice:(slice_doc state) ~equal:Search_text.equal
          ~word_at ~matches:(literal_match_spans doc) with
  | No_occurrence -> false
  | Expand_words ranges ->
      let selection' =
        Editor_selection.create ~main_index:(Editor_selection.main_index selection)
          (List.map (fun { Selection_match.anchor; head } -> Selection_range.range ~anchor head) ranges)
      in
      if Editor_selection.equal selection selection' () then false
      else dispatch_spec state dispatch (Transaction.spec ~selection:selection' ())
  | Append_secondary span ->
      let selection = Editor_selection.add_range selection ~main:false (range_of_span span) in
      let scroll_into_view, effects =
        match scroll with
        | Some make -> false, [ make span.to_ ]
        | None -> true, []
      in
      dispatch_spec state dispatch (Transaction.spec ~selection ~scroll_into_view ~effects ())

let select_next_occurrence ~state ~dispatch =
  select_next_occurrence_with_scroll ~state ~dispatch ()

let replacement (spec : query) =
  let unquoted = lazy (Search_core.unquote ~literal:spec.literal spec.replace) in
  function
  | String _ -> Search_text.to_utf16 (Lazy.force unquoted)
  | Regexp found ->
      Search_text.to_utf16 (Search_actions.expand_regex ~unquoted:(Lazy.force unquoted) found)

let change_spec { Search_actions.span = { from; to_ }; insert } =
  Change.Set.Edit { from; to_ = Some to_; insert = Some (String insert) }

let replace_next_with_effects ?effects () =
  with_query (fun env spec ~state ~dispatch ->
      let next_match span =
        match find env spec Search_core.Forward span with
        | Ok found -> Option.map to_plan found
        | Error _ -> None
      in
      match Search_actions.replace_next ~read_only:(Editor_state.read_only state)
              ~selected:(main_span state) ~next_match ~replacement:(replacement spec) with
      | Declined -> false
      | Planned { edit; next } ->
          let changes =
            Editor_state.changes state (Change.Set.Specs (List.map change_spec (Option.to_list edit)))
          in
          let next =
            Option.map
              (fun span ->
                span, Editor_selection.map (selection_of_span span) (Change.Set.desc changes))
              next
          in
          let scroll_into_view, effects =
            match effects with
            | Some make ->
              let edit = Option.map (fun edit -> edit.Search_actions.span) edit in
              false, make edit (Option.map (fun (span, sel) -> span, Editor_selection.main sel) next)
            | None -> Option.is_some next, []
          in
          let selection = Option.map snd next in
          dispatch_spec state dispatch
            (Transaction.spec ~changes:(Change.Set.Set changes) ?selection
               ~scroll_into_view ~effects ~user_event:"input.replace" ()))

let replace_next = replace_next_with_effects ()

let replace_all_with_effects ?effects () =
  with_query (fun env spec ~state ~dispatch ->
      if Editor_state.read_only state then false
      else
        match open_cursor env spec with
        | Error _ -> false
        | Ok next ->
            let matches = Seq.of_dispenser (fun () -> Option.map to_plan (next ())) in
            match Search_actions.replace_all ~read_only:false ~matches
                    ~replacement:(replacement spec) with
            | [] -> false
            | edits ->
                let changes = Change.Set.Specs (List.map change_spec edits) in
                let effects =
                  match effects with None -> [] | Some make -> make (List.length edits)
                in
                dispatch_spec state dispatch
                  (Transaction.spec ~changes ~effects ~user_event:"input.replace.all" ()))

let replace_all = replace_all_with_effects ()
