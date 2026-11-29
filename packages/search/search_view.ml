(* Adapted from CodeMirror search.ts and selection-match.ts at d1153bef3f36.
   Copyright (C) 2018-2022 Marijn Haverbeke and others. MIT licensed. *)

open Codemirror_ml_state
open Codemirror_ml_view
module State = Codemirror_ml_state
module View = Codemirror_ml_view
module Extension = State.Extension
module Search = Search_state

type config = {
  state : Search.config;
  top : bool option;
  create_panel : (Editor_view.t -> unit -> Panel_ui.t) option;
  scroll_to_match :
    (Selection_range.t -> Editor_view.t -> State_effect.t) option;
}

let configure ?top ?case_sensitive ?literal ?whole_word ?regexp ?create_panel
    ?scroll_to_match () =
  {
    state = Search.configure ?case_sensitive ?literal ?whole_word ?regexp ();
    top;
    create_panel;
    scroll_to_match;
  }

let top_field = Config.field ~equal:Bool.equal "top"
let panel_field = Config.field ~equal:( == ) "createPanel"
let scroll_field = Config.field ~equal:( == ) "scrollToMatch"

let set_option field option config =
  match option with
  | None -> config
  | Some value -> Config.set config field value

let combine configs =
  match Config.combine_config configs with
  | Ok config -> config
  | Error (Config.Conflict field) ->
      invalid_arg ("Conflicting search configuration: " ^ field)

let config_facet = Facet.define ~combine ()
let panel_scope = "search-panel"
let panel_id = "search"

let mount_focus =
  Facet.compute_n Editor_view.panel_mount_focus
    [ Facet.dependency config_facet ]
    (fun state ->
      let config = Editor_state.facet state config_facet in
      if Option.is_some (Config.get config panel_field) then []
      else [ (panel_id, { Panel_ui.field = "search"; select = true }) ])

let query = Search.query
let set_search_query = Search.set_search_query
let get_search_query = Search.get_search_query
let search_panel_open = Search.search_panel_open
let announce text = State_effect.of_ Editor_view.announce text
let space = Char_category.categorizer ~word_chars:Utf16.empty

let announcement_break text pos =
  0 <= pos
  && pos < Utf16.length text
  &&
  match Utf16.get text pos with
  | 0x2E | 0x2C | 0x3A | 0x3B | 0x3F | 0x21 -> true
  | _ -> space (Utf16.sub text pos 1) = Char_category.Space

let announce_match state { Search_text.from; to_ } =
  let doc = Editor_state.doc state in
  let line = Text.line_bounds_at doc from in
  let line_end = (Text.line_bounds_at doc to_).to_ in
  let margin = 30 in
  let start = max line.from (from - margin)
  and finish = min line_end (to_ + margin) in
  let text = Editor_state.slice_doc state ~from:start ~to_:finish () in
  let text =
    if start = line.from then text
    else
      let rec trim i =
        if i = margin then text
        else if
          announcement_break text i && not (announcement_break text (i + 1))
        then Utf16.sub text i (Utf16.length text - i)
        else trim (i + 1)
      in
      trim 0
  in
  let text =
    if finish = line_end then text
    else
      let rec trim i =
        if i <= Utf16.length text - margin then text
        else if
          announcement_break text i && not (announcement_break text (i - 1))
        then Utf16.sub text 0 i
        else trim (i - 1)
      in
      trim (Utf16.length text - 1)
  in
  let phrase = Editor_state.phrase state in
  announce
    (Utf16.concat
       [
         Utf16.of_utf8 (phrase "current match" ^ ". ");
         text;
         Utf16.of_utf8
           (" " ^ phrase "on line" ^ " " ^ Int.to_string line.number ^ ".");
       ])

let scroll_to_match view range =
  let config = Editor_state.facet (Editor_view.state view) config_facet in
  match Config.get config scroll_field with
  | Some scroll -> scroll range view
  | None -> Editor_view.scroll_into_view range

let match_effects view state span range =
  let announcement = announce_match state span in
  [ announcement; scroll_to_match view range ]

let announce_number state label value =
  announce
    (Utf16.of_utf8
       (Editor_state.phrase state ~insert:[ Int.to_string value ] label ^ "."))

let panel_main view =
  List.find_map
    (fun (panel : Panel_ui.t) ->
      if panel.id <> panel_id then None
      else
        List.find_map
          (function
            | Panel_ui.Text { name; main = true; _ }
            | Panel_ui.Commit_text { name; main = true; _ } -> Some name
            | _ -> None)
          panel.controls)
    (Editor_view.current_panels view)

let dispatch_effects view effects =
  ignore (Editor_view.dispatch_specs view [ Transaction.spec ~effects () ])

let select_search_input view =
  Option.iter
    (fun field ->
      if Editor_view.panel_has_focus ~field view panel_id then
        Editor_view.focus_panel view panel_id { field; select = true })
    (panel_main view)

let close_search_panel view =
  if not (search_panel_open (Editor_view.state view)) then false
  else (
    if Editor_view.panel_has_focus view panel_id then Editor_view.focus view;
    dispatch_effects view [ State_effect.of_ Search.toggle_panel false ];
    true)

let run view command =
  command ~state:(Editor_view.state view) ~dispatch:(fun tr ->
      ignore (Editor_view.dispatch view tr))

let select_selection_matches = Search.select_selection_matches

let select_next_occurrence ~state ~dispatch =
  Search.select_next_occurrence_with_scroll ~state ~dispatch
    ~scroll:(fun pos ->
      Editor_view.scroll_into_view (Selection_range.cursor pos))
    ()

let search_match = Decoration.mark ~class_name:"cm-searchMatch" ()

let selected_search_match =
  Decoration.mark ~class_name:"cm-searchMatch cm-searchMatch-selected" ()

let is_selected state =
  let selection = Editor_state.selection state in
  let equal range { Search_text.from; to_ } =
    Selection_range.from range = from && Selection_range.to_ range = to_
  in
  match Editor_selection.ranges selection with
  | [ only ] -> equal only
  | ranges ->
      let selected =
        lazy
          (let index = Hashtbl.create (List.length ranges) in
           List.iter
             (fun range ->
               Hashtbl.replace index
                 (Selection_range.from range, Selection_range.to_ range)
                 ())
             ranges;
           index)
      in
      fun { Search_text.from; to_ } ->
        Hashtbl.mem (Lazy.force selected) (from, to_)

let search_highlights view =
  let state = Editor_view.state view in
  match Search.installed state with
  | Some { query; valid = true; panel_open = true } ->
      let decorations = ref [] in
      let selected = is_selected state in
      let add ({ Search_text.from; to_ } as span) =
        let mark =
          if selected span then selected_search_match else search_match
        in
        decorations := Decoration.range mark ~from ~to_ :: !decorations
      in
      let rec scan ~from ~to_ = function
        | (range : View_host.range) :: rest
          when to_ > range.from - (2 * Search.highlight_margin) ->
            scan ~from ~to_:range.to_ rest
        | rest ->
            Search.iter_highlight_matches state query ~from ~to_ add;
            ranges rest
      and ranges = function
        | [] -> ()
        | (range : View_host.range) :: rest ->
            scan ~from:range.from ~to_:range.to_ rest
      in
      ranges (Editor_view.visible_ranges view);
      Decoration.set (List.rev !decorations)
  | _ -> Decoration.none

let decoration_update update =
  View_update.doc_changed update
  || View_update.selection_set update
  || View_update.viewport_changed update

let search_highlighter =
  let spec =
    {
      View_plugin.default_spec with
      update =
        (fun highlights update ->
          if
            decoration_update update
            || not
                 (Option.equal ( == )
                    (Search.installed (View_update.state update))
                    (Search.installed (View_update.start_state update)))
          then highlights := search_highlights (View_update.view update));
    }
  in
  Editor_view.Plugin.define ~spec ~decorations:( ! ) (fun view () ->
      ref (search_highlights view))

let css declarations =
  List.map
    (fun (property, value) -> (property, Style_mod.Value value))
    declarations

let rule selector declarations = (selector, Some (css declarations))
let background selector color = rule selector [ ("background-color", color) ]

let search_style =
  Result.get_ok
    (Style_mod.create
       [
         ( ".cm-editor .cm-panel.cm-search",
           Some
             (css [ ("padding", "2px 6px 4px"); ("position", "relative") ]
             @ [
                 ( "& [name=close]",
                   Style_mod.Rules
                     (css
                        [
                          ("position", "absolute");
                          ("top", "0");
                          ("right", "4px");
                          ("background-color", "inherit");
                          ("border", "none");
                          ("font", "inherit");
                          ("padding", "0");
                          ("margin", "0");
                        ]) );
                 ( "& input, & button, & label",
                   Style_mod.Rules (css [ ("margin", ".2em .6em .2em 0") ]) );
                 ( "& input[type=checkbox]",
                   Style_mod.Rules (css [ ("margin-right", ".2em") ]) );
                 ( "& label",
                   Style_mod.Rules
                     (css [ ("font-size", "80%"); ("white-space", "pre") ]) );
               ]) );
         background ".cm-editor .cm-searchMatch" "#ffff0054";
         background ".cm-editor .cm-searchMatch-selected" "#ff6a0054";
         background ".cm-editor.cm-dark .cm-searchMatch" "#00ffff8a";
         background ".cm-editor.cm-dark .cm-searchMatch-selected" "#ff00ff8a";
       ])

type default_panel = {
  mutable query : Search.query;
  mutable model : Panel_ui.t option;
  labels : (string * string) list;
  read_only : bool;
}

type panel = Default of default_panel | Custom of (unit -> Panel_ui.t)

let update_panel_query panel query =
  if not (Search_core.equal panel.query query) then (
    panel.query <- query;
    panel.model <- None;
    true)
  else false

let panel_labels =
  [
    "Find";
    "Replace";
    "next";
    "previous";
    "all";
    "match case";
    "regexp";
    "by word";
    "replace";
    "replace all";
    "close";
  ]

let create_panel view state =
  let config = Editor_state.facet state config_facet in
  match Config.get config panel_field with
  | Some create -> Custom (create view)
  | None ->
      Default
        {
          query = get_search_query state;
          model = None;
          labels =
            List.map
              (fun key -> (key, Editor_state.phrase state key))
              panel_labels;
          read_only = Editor_state.read_only state;
        }

let panel_plugin =
  let panel_at view state =
    if search_panel_open state then Some (create_panel view state) else None
  in
  let spec =
    {
      View_plugin.default_spec with
      update =
        (fun panel update ->
          let state = View_update.state update in
          if not (search_panel_open state) then panel := None
          else
            match !panel with
            | None -> panel := panel_at (View_update.view update) state
            | Some (Custom _) -> ()
            | Some (Default panel) ->
                List.iter
                  (fun tr ->
                    List.iter
                      (fun item ->
                        match State_effect.get set_search_query item with
                        | Some query -> ignore (update_panel_query panel query)
                        | None -> ())
                      (Transaction.effects tr))
                  (View_update.transactions update));
    }
  in
  Editor_view.Plugin.define ~spec (fun view () ->
      ref (panel_at view (Editor_view.state view)))

let text_controls panel =
  let label key = List.assoc key panel.labels in
  let text name caption main value =
    Panel_ui.Commit_text
      { name; value = Search_text.to_utf16 value; label = label caption; main }
  in
  let button name caption =
    Panel_ui.Button { name; label = label caption; title = None }
  in
  let checkbox name caption checked =
    Panel_ui.Commit_checkbox { name; label = label caption; checked }
  in
  let query = panel.query in
  [
    text "search" "Find" true query.search;
    button "next" "next";
    button "prev" "previous";
    button "select" "all";
    checkbox "case" "match case" query.case_sensitive;
    checkbox "re" "regexp" query.regexp;
    checkbox "word" "by word" query.whole_word;
  ]
  @ (if panel.read_only then []
     else
       [
         Panel_ui.Break;
         text "replace" "Replace" false query.replace;
         button "replace" "replace";
         button "replaceAll" "replace all";
       ])
  @ [
      Panel_ui.Icon_button
        { name = "close"; glyph = "×"; label = label "close" };
    ]

let commit view panel event =
  let before = panel.query in
  let build ?(search = before.search) ?(replace = before.replace)
      ?(case_sensitive = before.case_sensitive) ?(regexp = before.regexp)
      ?(whole_word = before.whole_word) () =
    Search_core.query ~replace ~case_sensitive ~regexp ~whole_word search
  in
  let query =
    match event with
    | Panel_ui.Commit fields ->
        let text name = Option.map Search_text.of_utf16 (fields.text name) in
        build ?search:(text "search") ?replace:(text "replace")
          ?case_sensitive:(fields.checked "case") ?regexp:(fields.checked "re")
          ?whole_word:(fields.checked "word") ()
    | Panel_ui.Text_changed ("search", text) ->
        build ~search:(Search_text.of_utf16 text) ()
    | Panel_ui.Text_changed ("replace", text) ->
        build ~replace:(Search_text.of_utf16 text) ()
    | Panel_ui.Checked ("case", case_sensitive) -> build ~case_sensitive ()
    | Panel_ui.Checked ("re", regexp) -> build ~regexp ()
    | Panel_ui.Checked ("word", whole_word) -> build ~whole_word ()
    | _ -> before
  in
  if update_panel_query panel query then
    dispatch_effects view [ State_effect.of_ set_search_query query ];
  true

let rec open_search_panel view =
  let state = Editor_view.state view in
  match Search.installed state with
  | Some { query; panel_open = true; _ } ->
      Option.iter
        (fun field ->
          if not (Editor_view.panel_has_focus ~field view panel_id) then (
            let query = Search.default_query ~fallback:query state in
            if Search.valid query then
              dispatch_effects view [ State_effect.of_ set_search_query query ];
            Editor_view.focus_panel view panel_id { field; select = true }))
        (panel_main view);
      true
  | installed ->
      let initialize =
        match installed with
        | Some { query; _ } ->
            [
              State_effect.of_ set_search_query
                (Search.default_query ~fallback:query state);
            ]
        | None -> []
      in
      let initialize =
        if Option.is_some (Editor_view.plugin view panel_plugin) then initialize
        else
          initialize
          @ [
              State_effect.of_ State_effect.append_config
                (Lazy.force search_extensions);
            ]
      in
      dispatch_effects view
        (State_effect.of_ Search.toggle_panel true :: initialize);
      true

and with_query view action =
  let state = Editor_view.state view in
  match Search.installed state with
  | Some { valid = true; _ } -> action state
  | _ -> open_search_panel view

and navigate direction view =
  with_query view (fun state ->
      let handled =
        run view (Search.navigate ~effects:(match_effects view state) direction)
      in
      if handled then select_search_input view;
      handled)

and select_matches view =
  with_query view (fun _ -> run view Search.select_matches)

and replace_next view =
  with_query view (fun state ->
      let effects replaced next =
        let replacement =
          Option.map
            (fun ({ Search_text.from; _ } : Search_text.span) ->
              let line = Text.line_bounds_at (Editor_state.doc state) from in
              announce_number state "replaced match on line $" line.number)
            replaced
        in
        let navigation =
          match next with
          | Some (span, range) -> match_effects view state span range
          | None -> []
        in
        Option.to_list replacement @ navigation
      in
      run view (Search.replace_next_with_effects ~effects ()))

and replace_all view =
  with_query view (fun state ->
      let effects count =
        [ announce_number state "replaced $ matches" count ]
      in
      run view (Search.replace_all_with_effects ~effects ()))

and panel_event view panel = function
  | ( Panel_ui.Commit _
    | Panel_ui.Text_changed (("search" | "replace"), _)
    | Panel_ui.Checked (("case" | "re" | "word"), _) ) as event ->
      commit view panel event
  | Panel_ui.Click "next" -> navigate Search_core.Forward view
  | Panel_ui.Click "prev" -> navigate Search_core.Backward view
  | Panel_ui.Click "select" -> select_matches view
  | Panel_ui.Click "replace" -> replace_next view
  | Panel_ui.Click "replaceAll" -> replace_all view
  | Panel_ui.Click "close" -> close_search_panel view
  | Panel_ui.Key (Some field, key) when Keymap.key_name key.key = "Enter" -> (
      match field with
      | "search" ->
          ignore
            (navigate
               (if key.modifiers.shift then Search_core.Backward else Forward)
               view);
          true
      | "replace" ->
          ignore (replace_next view);
          true
      | _ -> false)
  | _ -> false

and show_panel view =
  match Editor_view.plugin view panel_plugin with
  | None | Some { contents = None } -> None
  | Some { contents = Some (Custom render) } ->
      let panel = render () in
      Some { panel with id = panel_id }
  | Some { contents = Some (Default panel) } -> (
      let config = Editor_state.facet (Editor_view.state view) config_facet in
      let top = Option.value (Config.get config top_field) ~default:false in
      match panel.model with
      | Some model when model.top = top -> panel.model
      | _ ->
          let model =
            Some
              {
                Panel_ui.id = panel_id;
                class_name = "cm-search";
                top;
                position = 80;
                scope = Some panel_scope;
                controls = text_controls panel;
                on_event = panel_event view panel;
              }
          in
          panel.model <- model;
          model)

and search_extensions =
  lazy
    (Extension.group
       [
         Search.search ();
         Editor_view.Plugin.extension panel_plugin;
         Facet.of_ Editor_view.panels show_panel;
         mount_focus;
         Precedence.low (Editor_view.Plugin.extension search_highlighter);
         Precedence.lowest (Facet.of_ Editor_view.style_modules search_style);
       ])

let find_next = navigate Search_core.Forward
let find_previous = navigate Search_core.Backward

let search ?config () =
  let extension = Lazy.force search_extensions in
  match config with
  | None -> extension
  | Some { state; top; create_panel; scroll_to_match } ->
      let config =
        Config.empty |> set_option top_field top
        |> set_option panel_field create_panel
        |> set_option scroll_field scroll_to_match
      in
      Extension.group
        [
          Search.search ~config:state ();
          Facet.of_ config_facet config;
          extension;
        ]

let search_keymap =
  let scopes = [ Keymap.editor_scope; panel_scope ] in
  let binding key ?scopes ?shift ?prevent_default run =
    let key = Result.get_ok (Keymap.parse_shortcut key) in
    Editor_view.key_binding ~key ?scopes ~run ?shift ?prevent_default ()
  in
  [
    binding "Mod-f" ~scopes open_search_panel;
    binding "F3" ~scopes ~shift:find_previous ~prevent_default:true find_next;
    binding "Mod-g" ~scopes ~shift:find_previous ~prevent_default:true find_next;
    binding "Escape" ~scopes close_search_panel;
    binding "Mod-Shift-l" (fun view -> run view select_selection_matches);
    binding "Mod-Alt-g" Goto_line.goto_line;
    binding "Mod-d" ~prevent_default:true (fun view ->
        run view select_next_occurrence);
  ]

let around_field =
  Config.field ~equal:Bool.equal ~combine:( || ) "highlightWordAroundCursor"

let min_length_field =
  Config.field ~equal:Int.equal ~combine:min "minSelectionLength"

let max_matches_field = Config.field ~equal:Int.equal ~combine:min "maxMatches"
let whole_words_field = Config.field ~equal:Bool.equal "wholeWords"
let highlight_config = Facet.define ~combine ()
let occurrence_mark = Decoration.mark ~class_name:"cm-selectionMatch" ()

let cursor_word_mark =
  Decoration.mark ~class_name:"cm-selectionMatch cm-selectionMatch-main" ()

let selection_highlights view =
  let state = Editor_view.state view in
  let doc = Editor_state.doc state in
  let length = Text.length doc in
  let config = Editor_state.facet state highlight_config in
  let whole_words =
    Option.value (Config.get config whole_words_field) ~default:false
  in
  let around = Option.value (Config.get config around_field) ~default:false in
  let min_length =
    Option.value (Config.get config min_length_field) ~default:1
  in
  let max_matches =
    Option.value (Config.get config max_matches_field) ~default:100
  in
  let slice ~from ~to_ = Editor_state.slice_doc state ~from ~to_ () in
  let is_word classify pos =
    classify (slice ~from:pos ~to_:(pos + 1)) = Char_category.Word
  in
  let boundaries classify ~from ~to_ =
    (from = 0 || not (is_word classify (from - 1)))
    && (to_ = length || not (is_word classify to_))
  in
  let highlight range =
    let from = Selection_range.from range and to_ = Selection_range.to_ range in
    let head = Selection_range.head range in
    let classify = lazy (Editor_state.char_categorizer state head) in
    let source =
      if from = to_ then
        if around then
          Option.map
            (fun word -> (word, true))
            (Editor_state.word_at state head)
        else None
      else if to_ - from < min_length || to_ - from > 200 then None
      else if whole_words then
        let classify = Lazy.force classify in
        if
          boundaries classify ~from ~to_
          && is_word classify from
          && is_word classify (to_ - 1)
        then Some (range, true)
        else None
      else Some (range, false)
    in
    match source with
    | None -> Decoration.none
    | Some (word, by_word) ->
        let query =
          slice
            ~from:(Selection_range.from word)
            ~to_:(Selection_range.to_ word)
        in
        if Utf16.length query = 0 then Decoration.none
        else
          let doc = Search_text.of_document doc
          and query = Search_text.of_utf16 query in
          let rec ranges count decorations = function
            | [] -> Decoration.set (List.rev decorations)
            | (part : View_host.range) :: rest ->
                let rec scan count decorations next =
                  match next () with
                  | Seq.Nil -> ranges count decorations rest
                  | Seq.Cons ({ Search_text.from = start; to_ = finish }, next)
                    -> (
                      if
                        by_word
                        && not
                             (boundaries (Lazy.force classify) ~from:start
                                ~to_:finish)
                      then scan count decorations next
                      else
                        let mark =
                          if from = to_ && start <= from && finish >= to_ then
                            Some cursor_word_mark
                          else if start >= to_ || finish <= from then
                            Some occurrence_mark
                          else None
                        in
                        match mark with
                        | Some _ when count >= max_matches -> Decoration.none
                        | Some mark ->
                            scan (count + 1)
                              (Decoration.range mark ~from:start ~to_:finish
                              :: decorations)
                              next
                        | None when count > max_matches -> Decoration.none
                        | None -> scan count decorations next)
                in
                scan count decorations
                  (Search.literal_match_spans doc query
                     { from = part.from; to_ = part.to_ })
          in
          ranges 0 [] (Editor_view.visible_ranges view)
  in
  match Editor_selection.ranges (Editor_state.selection state) with
  | [ range ] -> highlight range
  | _ -> Decoration.none

let selection_highlighter =
  let spec =
    {
      View_plugin.default_spec with
      update =
        (fun highlights update ->
          if decoration_update update then
            highlights := selection_highlights (View_update.view update));
    }
  in
  Editor_view.Plugin.define ~spec ~decorations:( ! ) (fun view () ->
      ref (selection_highlights view))

let selection_style =
  Result.get_ok
    (Style_mod.create
       [
         background ".cm-editor .cm-selectionMatch" "#99ff7780";
         background ".cm-editor .cm-searchMatch .cm-selectionMatch"
           "transparent";
       ])

let selection_extensions =
  Extension.group
    [
      Precedence.lowest (Facet.of_ Editor_view.style_modules selection_style);
      Editor_view.Plugin.extension selection_highlighter;
    ]

let highlight_selection_matches ?highlight_word_around_cursor
    ?min_selection_length ?max_matches ?whole_words () =
  let config =
    Config.empty
    |> set_option around_field highlight_word_around_cursor
    |> set_option min_length_field min_selection_length
    |> set_option max_matches_field max_matches
    |> set_option whole_words_field whole_words
  in
  Extension.group [ selection_extensions; Facet.of_ highlight_config config ]
