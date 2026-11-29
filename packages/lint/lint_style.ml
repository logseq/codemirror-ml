(* SPDX-License-Identifier: MIT
   Copyright (C) 2018-2021 by Marijn Haverbeke and others.
   Based on CodeMirror lint 6.9.8 baseTheme and lintGutterTheme. *)
let base =
  let open Style_mod in
  let rule selector declarations =
    ( ".cm-editor " ^ selector,
      Some (List.map (fun (name, value) -> (name, Value value)) declarations) )
  in
  let underline color =
    "url('data:image/svg+xml,<svg xmlns=\"http://www.w3.org/2000/svg\" \
     width=\"6\" height=\"3\"><path d=\"m0 2.5 l2 -1.5 l1 0 l2 1.5 l1 0\" \
     stroke=\"" ^ color ^ "\" fill=\"none\" stroke-width=\".7\"/></svg>')"
  in
  let colors =
    [
      ("error", "#d11", "%23d11");
      ("warning", "orange", "orange");
      ("info", "#999", "%23999");
      ("hint", "#66d", "%2366d");
    ]
  in
  let markers =
    List.concat_map
      (fun (name, color, encoded_color) ->
        [
          rule (".cm-lintRange-" ^ name)
            [ ("backgroundImage", underline encoded_color) ];
          rule
            (".cm-lintPoint-" ^ name ^ ":after")
            [ ("borderBottomColor", color) ];
        ])
      colors
  in
  let rules =
    [
      rule ".cm-lintRange"
        [
          ("backgroundPosition", "left bottom");
          ("backgroundRepeat", "repeat-x");
          ("paddingBottom", "0.7px");
        ];
      rule ".cm-lintRange-active" [ ("backgroundColor", "#ffdd9980") ];
      rule ".cm-lintPoint" [ ("position", "relative") ];
      rule ".cm-lintPoint:after"
        [
          ("content", "''");
          ("position", "absolute");
          ("bottom", "0");
          ("left", "-2px");
          ("borderLeft", "3px solid transparent");
          ("borderRight", "3px solid transparent");
          ("borderBottom", "4px solid #d11");
        ];
      rule ".cm-tooltip-lint"
        [ ("padding", "0"); ("margin", "0"); ("listStyle", "none") ];
      rule ".cm-panel-lint" [ ("position", "relative") ];
      rule ".cm-panel-lint ul"
        [
          ("maxHeight", "100px");
          ("overflowY", "auto");
          ("margin", "0");
          ("padding", "0");
          ("listStyle", "none");
        ];
      rule ".cm-panel-lint [aria-selected]" [ ("backgroundColor", "#ddd") ];
      rule ".cm-panel-lint ul:focus [aria-selected]"
        [ ("backgroundColor", "#bdf") ];
      rule ".cm-gutter-lint" [ ("width", "1.4em") ];
      rule ".cm-lint-marker" [ ("width", "1em"); ("height", "1em") ];
      rule ".cm-lint-marker-error" [ ("color", "#f43") ];
      rule ".cm-lint-marker-warning" [ ("color", "#da4") ];
      rule ".cm-lint-marker-info" [ ("color", "#77e") ];
    ]
    @ markers
  in
  match create rules with
  | Ok style -> style
  | Error _ -> invalid_arg "Invalid lint styles"
