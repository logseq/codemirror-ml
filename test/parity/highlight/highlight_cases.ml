module Highlight = Codemirror_ml_language.Highlight
module Lezer = Codemirror_ml_lezer_highlight.Highlight
module One_dark = Codemirror_ml_theme_one_dark.One_dark
module Spec = Codemirror_ml_style_mod.Style_spec
module Style = Highlight.Highlight_style
module T = Lezer.Tags
module Tag = Lezer.Tag
module Theme = Codemirror_ml_view.Theme

let check_equal label expected actual =
  if expected <> actual then failwith label

let check_rows label =
  let rec compare index expected actual =
    match (expected, actual) with
    | [], [] -> ()
    | want :: rest, got :: tail when want = got -> compare (index + 1) rest tail
    | want :: _, got :: _ ->
        failwith
          (Printf.sprintf "%s, row %d: expected %S, got %S" label index want got)
    | _ -> failwith (Printf.sprintf "%s: wrong number of rows" label)
  in
  compare 1

let css_color = function
  | Spec.Color.Hex hex -> Spec.Color.hex_literal hex
  | Black -> "black"
  | Transparent -> "transparent"

let css_border = function
  | Spec.No_border -> "none"
  | Solid { width_px; color } ->
      Printf.sprintf "%dpx solid %s" width_px (css_color color)

let css_declaration (declaration : Spec.declaration) =
  let key, value =
    match declaration with
    | Foreground color -> ("color", css_color color)
    | Background color -> ("background-color", css_color color)
    | Caret_color color -> ("caret-color", css_color color)
    | Border_left_color color -> ("border-left-color", css_color color)
    | Border_top_color color -> ("border-top-color", css_color color)
    | Border_bottom_color color -> ("border-bottom-color", css_color color)
    | Border border -> ("border", css_border border)
    | Border_top border -> ("border-top", css_border border)
    | Border_bottom border -> ("border-bottom", css_border border)
    | Outline border -> ("outline", css_border border)
    | Font_weight Bold -> ("font-weight", "bold")
    | Font_style Italic -> ("font-style", "italic")
    | Text_decoration Underline -> ("text-decoration", "underline")
    | Text_decoration Line_through -> ("text-decoration", "line-through")
  in
  key ^ ": " ^ value ^ ";"

let css_declarations declarations =
  String.concat " " (List.map css_declaration declarations)

let selector (target : Theme.target) =
  ".editor"
  ^
  match target with
  | Editor -> ""
  | Content -> " .cm-content"
  | Cursor -> " .cm-cursor"
  | Drop_cursor -> " .cm-dropCursor"
  | Focused_scroller_selection_background ->
      ".cm-focused > .cm-scroller > .cm-selectionLayer .cm-selectionBackground"
  | Selection_background -> " .cm-selectionBackground"
  | Content_native_selection -> " .cm-content ::selection"
  | Panels -> " .cm-panels"
  | Top_panels -> " .cm-panels.cm-panels-top"
  | Bottom_panels -> " .cm-panels.cm-panels-bottom"
  | Search_match -> " .cm-searchMatch"
  | Selected_search_match -> " .cm-searchMatch.cm-searchMatch-selected"
  | Active_line -> " .cm-activeLine"
  | Selection_match -> " .cm-selectionMatch"
  | Focused_matching_bracket -> ".cm-focused .cm-matchingBracket"
  | Focused_nonmatching_bracket -> ".cm-focused .cm-nonmatchingBracket"
  | Gutters -> " .cm-gutters"
  | Active_line_gutter -> " .cm-activeLineGutter"
  | Fold_placeholder -> " .cm-foldPlaceholder"
  | Tooltip -> " .cm-tooltip"
  | Tooltip_arrow_before -> " .cm-tooltip .cm-tooltip-arrow:before"
  | Tooltip_arrow_after -> " .cm-tooltip .cm-tooltip-arrow:after"
  | Autocomplete_selected_option ->
      " .cm-tooltip-autocomplete > ul > li[aria-selected]"

let palette_rows (palette : One_dark.palette) =
  [
    ("chalky", palette.chalky);
    ("coral", palette.coral);
    ("cyan", palette.cyan);
    ("invalid", palette.invalid);
    ("ivory", palette.ivory);
    ("stone", palette.stone);
    ("malibu", palette.malibu);
    ("sage", palette.sage);
    ("whiskey", palette.whiskey);
    ("violet", palette.violet);
    ("darkBackground", palette.dark_background);
    ("highlightBackground", palette.highlight_background);
    ("background", palette.background);
    ("tooltipBackground", palette.tooltip_background);
    ("selection", palette.selection);
    ("cursor", palette.cursor);
  ]
  |> List.map (fun (name, color) -> name ^ "=" ^ css_color color)

let theme_rows (theme : Theme.t) =
  List.map
    (fun (rule : Theme.rule) ->
      String.concat ", " (List.map selector rule.targets)
      ^ " {"
      ^ css_declarations rule.declarations
      ^ "}")
    theme.rules

let style_rows style =
  Style.specs style
  |> List.map (fun (spec : Style.tag_style) ->
      let presentation =
        match spec.presentation with
        | Declarations declarations -> css_declarations declarations
        | Class css_class -> css_class
      in
      String.concat " " (List.map Tag.to_string spec.tags)
      ^ " => " ^ presentation)

let check_goldens () =
  check_rows "One Dark palette" Highlight_goldens.palette
    (palette_rows One_dark.color);
  check_rows "One Dark theme rules" Highlight_goldens.theme_rules
    (theme_rows One_dark.one_dark_theme);
  check_rows "One Dark highlight rules" Highlight_goldens.one_dark_specs
    (style_rows One_dark.one_dark_highlight_style);
  check_rows "Default highlight rules" Highlight_goldens.default_specs
    (style_rows Highlight.default_highlight_style);
  check_equal "A dark theme sets dark mode" (Theme.Light, Theme.Dark)
    (Theme.effective_kind [], Theme.effective_kind [ One_dark.one_dark_theme ]);
  match One_dark.one_dark with
  | [ Editor_theme theme; Syntax_highlighting style ]
    when theme == One_dark.one_dark_theme
         && style == One_dark.one_dark_highlight_style ->
      ()
  | _ -> failwith "One Dark extension order"

let check_tag_matching () =
  let open Tag in
  let base = Result.get_ok (define ~name:"root" ()) in
  let leaf = Result.get_ok (define ~name:"leaf" ~parent:base ()) in
  let distinct = Result.get_ok (define ~name:"root" ()) in
  check_equal "Tag names do not determine identity" false (equal base distinct);
  let a = define_modifier ~name:"a" () in
  let b = define_modifier ~name:"b" () in
  let c = define_modifier ~name:"c" () in
  let d = define_modifier ~name:"d" () in
  let modified = a (b (c (d leaf))) in
  check_equal "Repeated and reordered modifiers share identity" true
    (modified == d (a (c (b (a leaf)))));
  check_equal "Cannot derive from a modified tag" (Error `Modified_parent)
    (define ~parent:modified ());
  let names = specificity (b (a leaf)) |> List.map to_string in
  check_rows "Tag specificity within each level"
    [
      "b(a(leaf))";
      "a(leaf)";
      "b(leaf)";
      "leaf";
      "b(a(root))";
      "a(root)";
      "b(root)";
      "root";
    ]
    names;
  let match_class =
    Lezer.tag_class_highlighter ~all:"all"
      [
        ([ b (c leaf) ], "bc");
        ([ a (d leaf) ], "ad");
        ([ a base ], "parent");
        ([ leaf ], "old");
        ([ leaf ], "new");
      ]
  in
  check_equal "Class output order, subset tie breaking and replacement"
    (Some "all bc new bc parent")
    (match_class [ modified; leaf; modified; a base ]);
  let match_class =
    Lezer.tag_class_highlighter ~all:"" [ ([ leaf ], ""); ([ base ], "root") ]
  in
  check_equal "Empty mapped class continues fallback" (Some "root")
    (match_class [ leaf ]);
  check_equal "Explicit empty all class remains distinguishable" (Some "")
    (match_class []);
  check_equal "Lezer stable external classes"
    (Some "tok-typeName tok-variableName tok-local tok-string2 tok-string2")
    (Lezer.class_highlighter
       [ T.tag_name; T.local T.variable_name; T.escape; T.special T.string ]);
  let early_child =
    Lezer.tag_highlighter [ ([ modified ], 1); ([ leaf ], 2); ([ a base ], 3) ]
  in
  check_equal "An unmodified child beats a fully modified parent" [ 2 ]
    (early_child [ a leaf ])

let rule_ids style tags =
  Style.style style tags |> List.map (fun (rule : Style.rule) -> rule.index)

let check_language_matching () =
  let open Style in
  let open Theme in
  let one_dark_style = One_dark.one_dark_highlight_style in
  check_equal "Source precedence is independent of matched tag order"
    [ 12; 11; 12; 2; 10 ]
    (rule_ids one_dark_style
       [
         T.heading1;
         T.link;
         T.heading;
         T.definition (T.function_ T.variable_name);
         T.strikethrough;
       ]);
  check_equal "Source retains the original link color rule"
    (Declarations [ Spec.Foreground One_dark.color.cyan ])
    (List.nth (rules one_dark_style) 6).presentation;
  let class_style ?all ?theme_type class_name =
    define ?all ?theme_type
      [ { tags = [ T.keyword ]; presentation = Class class_name } ]
  in
  let main = class_style ~all:(Class "all") ~theme_type:Dark "main" in
  let second = class_style "second" in
  let fallback = class_style ~theme_type:Dark "fallback" in
  let register = Highlight.syntax_highlighting in
  let classes ?scope theme registrations tags =
    Highlight.highlighting_for ?scope ~theme registrations tags
    |> List.concat_map (fun (matched : Highlight.match_) ->
        List.filter_map
          (fun (rule : Style.rule) ->
            match rule.presentation with
            | Class name -> Some name
            | Declarations _ -> None)
          matched.rules)
  in
  let fallback = register ~fallback:true fallback in
  let scoped_main = register ~scope:(String.equal "js") main in
  check_equal "First fallback ignores theme gating" [ "fallback" ]
    (classes Light
       [ scoped_main; fallback; register ~fallback:true second ]
       [ T.keyword ]);
  check_equal "Primary fails scope after fallback decision" []
    (classes Dark [ scoped_main; fallback ] [ T.keyword ]);
  check_equal "Primary with no matching tags still suppresses fallback" []
    (classes Dark [ register second; fallback ] [ T.invalid ]);
  check_equal "Scoped first fallback suppresses later fallbacks" []
    (classes Light
       [ register ~fallback:true ~scope:(String.equal "js") main; fallback ]
       [ T.keyword ]);
  check_equal "All and multiple registrations keep match order and duplicates"
    [ "all"; "main"; "main"; "second"; "second" ]
    (classes ~scope:"js" Dark
       [ scoped_main; register second; fallback ]
       [ T.keyword; T.control_keyword ]);
  check_equal "An empty tag class generates an empty declaration rule"
    [ Declarations [] ]
    (style (class_style ~all:(Class "") "") [ T.keyword ]
    |> List.map (fun (rule : Style.rule) -> rule.presentation))

let run () =
  check_goldens ();
  check_tag_matching ();
  check_language_matching ();
  print_endline "Highlight and One Dark parity passed"
