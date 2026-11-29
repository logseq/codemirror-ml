(* Rules from @codemirror/lsp-client 6.3.1 src/theme.ts.
   Copyright (C) Marijn Haverbeke and contributors. MIT license. *)

let values = List.map (fun (key, value) -> (key, Style_mod.Value value))

let nested selector declarations =
  (selector, Style_mod.Rules (values declarations))

let rule selector declarations children =
  (selector, Some (values declarations @ children))

let style =
  lazy
    (Result.get_ok
       (Style_mod.create
          ~finish:(fun selector -> ".cm-editor " ^ selector)
          [
            rule ".cm-lsp-documentation"
              [ ("padding", "0 7px") ]
              [ nested "& p, & pre" [ ("margin", "2px 0") ] ];
            rule ".cm-lsp-signature-tooltip"
              [
                ("padding", "2px 6px");
                ("border-radius", "2.5px");
                ("position", "relative");
                ("max-width", "30em");
                ("max-height", "10em");
                ("overflow-y", "scroll");
              ]
              [
                nested "& .cm-lsp-documentation"
                  [ ("padding", "0"); ("font-size", "80%") ];
                nested "& .cm-lsp-signature-num"
                  [
                    ("font-family", "monospace");
                    ("position", "absolute");
                    ("left", "2px");
                    ("top", "4px");
                    ("font-size", "70%");
                    ("line-height", "1.3");
                  ];
                nested "& .cm-lsp-signature"
                  [
                    ("font-family", "monospace"); ("text-indent", "1em hanging");
                  ];
                nested "& .cm-lsp-active-parameter" [ ("font-weight", "bold") ];
              ];
            rule ".cm-lsp-signature-multiple" [ ("padding-left", "1.5em") ] [];
            rule ".cm-panel.cm-lsp-rename-panel"
              [ ("padding", "2px 6px 4px"); ("position", "relative") ]
              [
                nested "& label" [ ("font-size", "80%") ];
                nested "& [name=close]"
                  [
                    ("position", "absolute");
                    ("top", "0");
                    ("bottom", "0");
                    ("right", "4px");
                    ("background-color", "inherit");
                    ("border", "none");
                    ("font", "inherit");
                    ("padding", "0");
                  ];
              ];
            rule ".cm-lsp-message button[type=submit]"
              [ ("display", "block") ]
              [];
            rule ".cm-lsp-reference-panel"
              [
                ("font-family", "monospace");
                ("white-space", "pre");
                ("padding", "3px 6px");
                ("max-height", "120px");
                ("overflow", "auto");
              ]
              [
                nested "& .cm-lsp-reference-file" [ ("font-weight", "bold") ];
                nested "& .cm-lsp-reference" [ ("cursor", "pointer") ];
                nested "& .cm-lsp-reference[aria-selected]"
                  [ ("background-color", "#0077ee44") ];
                nested "& .cm-lsp-reference-line" [ ("opacity", "0.7") ];
              ];
          ]))
