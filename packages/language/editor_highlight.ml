(* Ported from @codemirror/language src/highlight.ts at
   21a38068286652eceb17d8e02da88cbed52f8263.
   Copyright (C) 2018-2021 by Marijn Haverbeke and others. MIT license. *)

module State = Codemirror_ml_state
module View = Codemirror_ml_view
module Editor = View.Editor_view
module Decoration = View.Decoration
module Update = View.View_update
module Tree = Lezer_common.Tree
module Lezer = Codemirror_ml_lezer_highlight.Highlight
module Style = Highlight.Highlight_style

let primary : (Lezer.Highlighter.t, _) State.Facet.t =
  State.Facet.define_list ()

let fallback =
  State.Facet.define
    ~combine:(function first :: _ -> [ first ] | [] -> [])
    ~compare:(fun a b ->
      match (a, b) with [], [] -> true | [ a ], [ b ] -> a == b | _ -> false)
    ()

let highlighters state =
  match State.Editor_state.facet state primary with
  | [] -> State.Editor_state.facet state fallback
  | primary -> primary

let highlighting_for ?scope state tags =
  let classes =
    List.filter_map
      (fun highlighter ->
        let applies =
          match Lezer.Highlighter.scope highlighter with
          | None -> true
          | Some accepts -> Option.exists accepts scope
        in
        if applies then
          match Lezer.Highlighter.style highlighter tags with
          | Some "" | None -> None
          | Some _ as cls -> cls
        else None)
      (highlighters state)
  in
  match classes with [] -> None | _ -> Some (String.concat " " classes)

type tree_highlighter = {
  mark_cache : (string, Decoration.t) Hashtbl.t;
  mutable tree : Tree.t;
  mutable decorations : Decoration.set;
  mutable decorated_to : int;
}

let build_decorations mark_cache tree view highlighters =
  if highlighters = [] || Tree.length tree = 0 then Decoration.none
  else
    let converted = ref [] in
    let put_style from to_ cls =
      let mark =
        match Hashtbl.find_opt mark_cache cls with
        | Some mark -> mark
        | None ->
            let mark = Decoration.mark ~class_name:cls () in
            Hashtbl.add mark_cache cls mark;
            mark
      in
      converted := Decoration.range mark ~from ~to_ :: !converted
    in
    List.iter
      (fun (range : View.View_host.range) ->
        Lezer.highlight_tree tree highlighters ~from:range.from ~to_:range.to_
          ~put_style)
      (Editor.visible_ranges view);
    Decoration.set (List.rev !converted)

let tree_plugin =
  let create view () =
    let state = Editor.state view in
    let tree = Language.syntax_tree state in
    let mark_cache = Hashtbl.create 16 in
    {
      mark_cache;
      tree;
      decorations = build_decorations mark_cache tree view (highlighters state);
      decorated_to = (Editor.viewport view).to_;
    }
  in
  let update model update =
    let view = Update.view update in
    let state = Update.state update in
    let tree = Language.syntax_tree state in
    let active = highlighters state in
    let style_change = active != highlighters (Update.start_state update) in
    let viewport_end = (Editor.viewport view).to_ in
    let changes = State.Change_set.desc (Update.changes update) in
    let decorated_to =
      State.Change_desc.map_pos changes ~assoc:1 model.decorated_to
    in
    if
      Tree.length tree < viewport_end
      && (not style_change)
      && Tree.node_type tree == Tree.node_type model.tree
      && decorated_to >= viewport_end
    then (
      model.decorations <- Decoration.map model.decorations changes;
      model.decorated_to <- decorated_to)
    else if tree != model.tree || Update.viewport_changed update || style_change
    then (
      model.tree <- tree;
      model.decorations <- build_decorations model.mark_cache tree view active;
      model.decorated_to <- viewport_end)
  in
  Editor.Plugin.define create
    ~spec:{ View.View_plugin.default_spec with update }
    ~decorations:(fun model -> model.decorations)
  |> Editor.Plugin.extension |> State.Precedence.high

let registration ~is_fallback ?theme_type highlighter =
  if is_fallback then State.Facet.of_ fallback highlighter
  else
    match theme_type with
    | None -> State.Facet.of_ primary highlighter
    | Some theme ->
        let dark = theme = View.Theme.Dark in
        State.Facet.compute_n primary
          [ State.Facet.dependency Editor.dark_theme ]
          (fun state ->
            if State.Editor_state.facet state Editor.dark_theme = dark then
              [ highlighter ]
            else [])

let style_extension ~fallback style highlighter =
  let styles =
    Option.map (State.Facet.of_ Editor.style_module) (Style.style_module style)
  in
  State.Extension.group
    (tree_plugin
    :: (Option.to_list styles
        @ [ registration ~is_fallback:fallback ?theme_type:(Style.theme_type style)
              highlighter ]))

let syntax_highlighting ?(fallback = false) ?scope style =
  style_extension ~fallback style (Style.to_highlighter ?scope style)

let syntax_highlighting_lezer ?(fallback = false) highlighter =
  State.Extension.group
    [ tree_plugin; registration ~is_fallback:fallback highlighter ]

let default_highlighter = Style.to_highlighter Highlight.default_highlight_style

let default_highlighting () =
  style_extension ~fallback:true Highlight.default_highlight_style default_highlighter
let bracket_matching = Bracket_matching.extension
