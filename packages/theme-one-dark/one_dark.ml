(* Ported from @codemirror/theme-one-dark src/one-dark.ts at
   5c4c69e48964fab6b3fbb2b60501533ff69d5238.
   Copyright (C) 2018-2021 by Marijn Haverbeke and others. MIT license. *)

module Spec = Codemirror_ml_style_mod.Style_spec
module Theme = Codemirror_ml_view.Theme
module Style = Codemirror_ml_language.Highlight.Highlight_style
module Tags = Codemirror_ml_lezer_highlight.Highlight.Tags

type palette = {
  chalky : Spec.Color.t;
  coral : Spec.Color.t;
  cyan : Spec.Color.t;
  invalid : Spec.Color.t;
  ivory : Spec.Color.t;
  stone : Spec.Color.t;
  malibu : Spec.Color.t;
  sage : Spec.Color.t;
  whiskey : Spec.Color.t;
  violet : Spec.Color.t;
  dark_background : Spec.Color.t;
  highlight_background : Spec.Color.t;
  background : Spec.Color.t;
  tooltip_background : Spec.Color.t;
  selection : Spec.Color.t;
  cursor : Spec.Color.t;
}

let hex literal = Result.get_ok (Spec.Color.of_hex literal)

let color =
  {
    chalky = hex "#e5c07b";
    coral = hex "#e06c75";
    cyan = hex "#56b6c2";
    invalid = hex "#ffffff";
    ivory = hex "#abb2bf";
    stone = hex "#7d8799";
    malibu = hex "#61afef";
    sage = hex "#98c379";
    whiskey = hex "#d19a66";
    violet = hex "#c678dd";
    dark_background = hex "#21252b";
    highlight_background = hex "#2c313a";
    background = hex "#282c34";
    tooltip_background = hex "#353a42";
    selection = hex "#3E4451";
    cursor = hex "#528bff";
  }

let one_dark_theme =
  let open Theme in
  let open Spec in
  let rule targets declarations = { targets; declarations } in
  let panel_border = Solid { width_px = 2; color = Black } in
  {
    kind = Dark;
    rules =
      [
        rule [ Editor ] [ Foreground color.ivory; Background color.background ];
        rule [ Content ] [ Caret_color color.cursor ];
        rule [ Cursor; Drop_cursor ] [ Border_left_color color.cursor ];
        rule
          [
            Focused_scroller_selection_background;
            Selection_background;
            Content_native_selection;
          ]
          [ Background color.selection ];
        rule [ Panels ]
          [ Background color.dark_background; Foreground color.ivory ];
        rule [ Top_panels ] [ Border_bottom panel_border ];
        rule [ Bottom_panels ] [ Border_top panel_border ];
        rule [ Search_match ]
          [
            Background (hex "#72a1ff59");
            Outline (Solid { width_px = 1; color = hex "#457dff" });
          ];
        rule [ Selected_search_match ] [ Background (hex "#6199ff2f") ];
        rule [ Active_line ] [ Background (hex "#6699ff0b") ];
        rule [ Selection_match ] [ Background (hex "#aafe661a") ];
        rule
          [ Focused_matching_bracket; Focused_nonmatching_bracket ]
          [ Background (hex "#bad0f847") ];
        rule [ Gutters ]
          [
            Background color.background;
            Foreground color.stone;
            Border No_border;
          ];
        rule [ Active_line_gutter ] [ Background color.highlight_background ];
        rule [ Fold_placeholder ]
          [ Background Transparent; Border No_border; Foreground (hex "#ddd") ];
        rule [ Tooltip ]
          [ Border No_border; Background color.tooltip_background ];
        rule [ Tooltip_arrow_before ]
          [ Border_top_color Transparent; Border_bottom_color Transparent ];
        rule [ Tooltip_arrow_after ]
          [
            Border_top_color color.tooltip_background;
            Border_bottom_color color.tooltip_background;
          ];
        rule
          [ Autocomplete_selected_option ]
          [ Background color.highlight_background; Foreground color.ivory ];
      ];
  }

let one_dark_highlight_style =
  let palette = color in
  let open Tags in
  let open Spec in
  let rule tags declarations : Style.tag_style =
    { tags; presentation = Declarations declarations }
  in
  let foreground tags color = rule tags [ Foreground color ] in
  Style.define
    [
      foreground [ keyword ] palette.violet;
      foreground
        [ name; deleted; character; property_name; macro_name ]
        palette.coral;
      foreground [ function_ variable_name; label_name ] palette.malibu;
      foreground [ color; constant name; standard name ] palette.whiskey;
      foreground [ definition name; separator ] palette.ivory;
      foreground
        [
          type_name;
          class_name;
          number;
          changed;
          annotation;
          modifier;
          self;
          namespace;
        ]
        palette.chalky;
      foreground
        [
          operator; operator_keyword; url; escape; regexp; link; special string;
        ]
        palette.cyan;
      foreground [ meta; comment ] palette.stone;
      rule [ strong ] [ Font_weight Bold ];
      rule [ emphasis ] [ Font_style Italic ];
      rule [ strikethrough ] [ Text_decoration Line_through ];
      rule [ link ] [ Foreground palette.stone; Text_decoration Underline ];
      rule [ heading ] [ Font_weight Bold; Foreground palette.coral ];
      foreground [ atom; bool; special variable_name ] palette.whiskey;
      foreground [ processing_instruction; string; inserted ] palette.sage;
      foreground [ invalid ] palette.invalid;
    ]

type extension = Editor_theme of Theme.t | Syntax_highlighting of Style.t

let one_dark =
  [ Editor_theme one_dark_theme; Syntax_highlighting one_dark_highlight_style ]
