module S = Codemirror_ml_state
module L = Codemirror_ml_language
module V = Codemirror_ml_view
module Editor = V.Editor_view
module Highlight = L.Editor_highlight
module Lezer = Codemirror_ml_lezer_highlight.Highlight
module Tags = Lezer.Tags
module Common = Lezer_common

let check message condition = if not condition then failwith message
let utf16 = S.Utf16.of_utf8

let json =
  L.Language.Lr_language.define Lezer_json.parser
  |> L.Language.Lr_language.language |> L.Language.extension

let create ?selection text extensions =
  let rendered = ref [] and styles = ref [] in
  let host =
    {
      V.View_host.inert with
      render =
        (fun request ->
          rendered := request.decorations;
          true);
      mount_styles = (fun modules -> styles := modules);
    }
  in
  let editor =
    Editor.create ~host ?selection
      ~doc:(S.Change_set.String (utf16 text))
      ~extensions:(S.Extension.group extensions)
      ()
  in
  (editor, rendered, styles)

let spans sets =
  let found = ref [] in
  List.iter
    (fun set ->
      let ranges = V.Decoration.indexed_ranges set in
      S.Range_set.between ranges ~from:0 ~to_:(S.Range_set.length ranges)
        (fun from to_ value ->
          let attrs = V.Decoration.attributes (S.Range_value.payload value) in
          Option.iter
            (fun cls -> found := (from, to_, cls) :: !found)
            (List.assoc_opt "class" attrs);
          true))
    sets;
  List.sort compare !found

let dispatch editor spec =
  check "view dispatch" (Editor.dispatch_specs editor [ spec ] = Ok ())

let test_fallback_and_custom_highlights () =
  let style tags cls =
    L.Highlight.Highlight_style.define [ { tags; presentation = Class cls } ]
  in
  let preferred =
    S.Extension.group
      [
        Highlight.syntax_highlighting (style [ Tags.bool ] "boolean");
        S.Precedence.high
          (Highlight.syntax_highlighting (style [ Tags.bool ] "preferred"));
      ]
  in
  let backup = style [ Tags.bool ] "second-fallback" in
  let compartment = S.Compartment.create () in
  let editor, rendered, styles =
    create {|["x",true]|}
      [
        json;
        Highlight.default_highlighting ();
        Highlight.syntax_highlighting ~fallback:true backup;
        S.Compartment.of_ compartment S.Extension.empty;
      ]
  in
  let initial = spans !rendered in
  let fallback_boolean =
    Highlight.highlighting_for (Editor.state editor) [ Tags.bool ]
  in
  let fallback_string =
    Highlight.highlighting_for (Editor.state editor) [ Tags.string ]
  in
  check "default classes are installed and first fallback wins"
    (match (fallback_boolean, fallback_string, !styles) with
    | Some bool, Some str, css :: _ ->
        bool <> "second-fallback"
        && initial = [ (1, 4, str); (5, 9, bool) ]
        && List.mem ("." ^ bool ^ " {color: #219;}") (Style_mod.rules css)
    | _ -> false);
  let reconfigure extension =
    dispatch editor
      (S.Transaction.spec
         ~effects:[ S.Compartment.reconfigure compartment extension ]
         ())
  in
  reconfigure preferred;
  check "primary styles compose in precedence order and hide all fallback tags"
    (spans !rendered = [ (5, 9, "preferred boolean") ]);
  reconfigure S.Extension.empty;
  check "removing all primary styles restores the first fallback"
    (spans !rendered = initial);
  let dark_style =
    L.Highlight.Highlight_style.define ~theme_type:V.Theme.Dark
      [ { tags = [ Tags.bool ]; presentation = Class "dark-boolean" } ]
  in
  let dark_highlighting = Highlight.syntax_highlighting dark_style in
  let scope =
    Common.Tree.node_type (L.Language.syntax_tree (Editor.state editor))
  in
  let scoped =
    Lezer.Highlighter.of_tags ~scope:(( == ) scope)
      [ ([ Tags.string ], "scoped-string") ]
    |> Highlight.syntax_highlighting_lezer
  in
  reconfigure dark_highlighting;
  check "light editor uses fallback when only dark primary styles are installed"
    (spans !rendered = initial);
  reconfigure
    (S.Extension.group
       [ dark_highlighting; S.Facet.of_ Editor.dark_theme true; scoped ]);
  check "theme change activates the primary and the Lezer scope limits queries"
    (spans !rendered = [ (1, 4, "scoped-string"); (5, 9, "dark-boolean") ]
    && Highlight.highlighting_for (Editor.state editor) [ Tags.string ] = None
    && Highlight.highlighting_for ~scope (Editor.state editor) [ Tags.string ]
       = Some "scoped-string");
  dispatch editor
    (S.Transaction.spec
       ~changes:
         (S.Change_set.Edit
            { from = 5; to_ = Some 9; insert = Some (String (utf16 "false")) })
       ());
  check "document changes rebuild visible syntax spans"
    (spans !rendered = [ (1, 4, "scoped-string"); (5, 10, "dark-boolean") ])

let handled_language ?(structural_only = false) ?(gap = 0) () =
  let open Common in
  let base =
    L.Language.Data.set L.Language.Data.bracket_matching_structural_only
      structural_only L.Language.Data.empty
  in
  let data = L.Language.define_language_facet ~base () in
  let define ~id ~name props =
    Node_type.define ~name
      ~props:(List.map (fun p -> Node_type.Binding p) props)
      id
  in
  let use_child node = Tree.Syntax_node.first_child node in
  let handle_prop =
    Node_prop.bind L.Language.bracket_matching_handle use_child
  in
  let open_tag =
    define ~id:1 ~name:"Open"
      [ Node_prop.bind Node_prop.closed_by [ "Close" ]; handle_prop ]
  in
  let close_tag =
    define ~id:2 ~name:"Close"
      [ Node_prop.bind Node_prop.opened_by [ "Open" ]; handle_prop ]
  in
  let part = define ~id:3 ~name:"Name" [] in
  let root =
    Node_type.define ~name:"Root" ~top:true
      ~props:[ Binding (Node_prop.bind L.Language.language_data_prop data) ]
      4
  in
  let tag ty offset =
    Tree.Node
      (Tree.make ty
         [| (offset, Node (Tree.make part [||] ~length:1)) |]
         ~length:(offset + 2))
  in
  let length = 10 + gap in
  let closing = 3 + gap in
  let parser =
    Parser.create (fun _ _ _ ->
        let limit = ref length in
        Partial_parse.create
          ~advance:(fun () ->
            let open_ = (0, tag open_tag 1) in
            let children =
              if closing + 4 <= !limit then [| open_; (closing, tag close_tag 2) |]
              else [| open_ |]
            in
            Done (Tree.make root children ~length:!limit))
          ~parsed_pos:(fun () -> !limit)
          ~stop_at:(fun pos -> limit := pos))
  in
  L.Language.create data parser |> L.Language.extension

let test_bracket_selection_and_composition () =
  let brackets = Highlight.bracket_matching () in
  let matching = "cm-matchingBracket" in
  let nonmatching = "cm-nonmatchingBracket" in
  let pair from to_ cls = [ (from, from + 1, cls); (to_, to_ + 1, cls) ] in
  let create_at ?(language = S.Extension.empty) text pos =
    create
      ~selection:(S.Editor_selection.single pos)
      text [ language; brackets ]
  in
  let cursor_cases =
    [
      ("after cursor", S.Extension.empty, "()[]", 0, pair 0 1 matching);
      ( "previous adjacent pair wins",
        S.Extension.empty,
        "()[]",
        2,
        pair 0 1 matching );
      ( "UTF-16 mismatch with nesting",
        S.Extension.empty,
        "😀([)]",
        3,
        pair 2 5 nonmatching );
      ("marked siblings", json, "[[true]]", 1, pair 0 7 matching);
      ( "plain scan stays within its syntax type",
        json,
        {|["[",true]|},
        3,
        [ (2, 3, nonmatching) ] );
      ( "marked handles restrict the extent",
        handled_language (),
        "<a></a>(x)",
        2,
        pair 1 5 matching );
      ("non-handle part is skipped", handled_language (), "<a></a>(x)", 0, []);
      ( "structural-only mode still matches explicit delimiters",
        handled_language ~structural_only:true (),
        "<a></a>(x)",
        2,
        pair 1 5 matching );
      ( "structural-only mode ignores unmarked delimiters",
        handled_language ~structural_only:true (),
        "<a></a>(x)",
        8,
        [] );
      ( "scan limit checks between chunks",
        S.Extension.empty,
        "(" ^ String.make 10_001 'a' ^ ")",
        1,
        pair 0 10_002 matching );
      ( "scan stops before a distant line",
        S.Extension.empty,
        "(" ^ String.make 10_001 'a' ^ "\n)",
        1,
        [] );
    ]
  in
  List.iter
    (fun (message, language, text, pos, expected) ->
      let _, rendered, _ = create_at ~language text pos in
      check message (spans !rendered = expected))
    cursor_cases;
  let editor, rendered, styles = create_at "()[]" 2 in
  let declarations = List.concat_map Style_mod.rules !styles in
  let focused class_name color =
    List.mem
      ("." ^ V.Theme.base_class ^ ".cm-focused ." ^ class_name
     ^ " {background-color: " ^ color ^ ";}")
      declarations
  in
  check "only focused matches use the base bracket theme"
    (focused matching "#328c8252" && focused nonmatching "#bb555544");
  Editor.set_composing editor true;
  dispatch editor
    (S.Transaction.spec
       ~changes:
         (S.Change_set.Edit
            { from = 0; to_ = None; insert = Some (String (utf16 "x")) })
       ~selection:(S.Editor_selection.single 5)
       ());
  check "composition maps prior matched marks"
    (spans !rendered = pair 1 2 matching);
  Editor.set_composing editor false;
  dispatch editor (S.Transaction.spec ());
  check "first update after composition matches at the current cursor"
    (spans !rendered = pair 3 4 matching);
  dispatch editor
    (S.Transaction.spec ~selection:(S.Editor_selection.single ~head:4 3) ());
  check "nonempty selections have no bracket marks" (spans !rendered = []);
  let selection =
    S.Editor_selection.create
      [
        S.Selection_range.cursor 1;
        S.Selection_range.range ~anchor:3 4;
        S.Selection_range.cursor 5;
      ]
  in
  let _, rendered, _ =
    create ~selection "()[]{}"
      [ S.Facet.of_ S.Editor_state.allow_multiple_selections true; brackets ]
  in
  check "each empty selection receives bracket marks"
    (spans !rendered = pair 0 1 matching @ pair 4 5 matching)

let test_bracket_parser_refresh () =
  let gap = 3_200 in
  let editor, rendered, _ =
    create ~selection:(S.Editor_selection.single 2)
      ("<a>" ^ String.make gap 'x' ^ "</a>(x)")
      [ handled_language ~structural_only:true ~gap (); Highlight.bracket_matching () ]
  in
  let state = Editor.state editor in
  let length = S.Text.length (S.Editor_state.doc state) in
  check "incomplete tree marks the known opener as unmatched"
    (spans !rendered = [ (1, 2, "cm-nonmatchingBracket") ]);
  check "parse-only transaction publishes the complete tree"
    (L.Language.force_parsing ~dispatch:(dispatch editor) state length);
  check "new syntax refreshes bracket marks with the selection unchanged"
    (S.Editor_state.selection (Editor.state editor) == S.Editor_state.selection state
    && spans !rendered =
       [ (1, 2, "cm-matchingBracket"); (gap + 5, gap + 6, "cm-matchingBracket") ])

let () =
  test_fallback_and_custom_highlights ();
  test_bracket_selection_and_composition ();
  test_bracket_parser_refresh ()
