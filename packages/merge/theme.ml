(* Adapted from @codemirror/merge 6.13.0, src/theme.ts, at
   d206cc871bf9f8bdaaa46e1030265da8bce468b5 (MIT). *)

module View = Codemirror_ml_view.Editor_view
module State = Codemirror_ml_state

let rule selector declarations =
  ( selector,
    Some
      (List.map
         (fun (name, value) -> (name, Style_mod.Value value))
         declarations) )

let styles rules =
  State.Facet.of_ View.style_modules (Result.get_ok (Style_mod.create rules))

let external_ =
  styles
    [
      rule ".cm-mergeView" [ ("overflow-y", "auto") ];
      rule ".cm-mergeViewEditors"
        [ ("display", "flex"); ("align-items", "stretch") ];
      rule ".cm-mergeViewEditor"
        [
          ("flex-grow", "1");
          ("flex-basis", "0");
          ("min-width", "0");
          ("overflow", "clip");
        ];
      rule ".cm-merge-revert"
        [
          ("width", "1.6em");
          ("flex-grow", "0");
          ("flex-shrink", "0");
          ("position", "relative");
        ];
      rule ".cm-merge-revert button"
        [
          ("position", "absolute");
          ("display", "block");
          ("width", "100%");
          ("box-sizing", "border-box");
          ("text-align", "center");
          ("background", "none");
          ("border", "none");
          ("font", "inherit");
          ("cursor", "pointer");
        ];
    ]

let base =
  let background color = [ ("background", color) ] in
  let underline color =
    background
      ("linear-gradient(" ^ color ^ ", " ^ color ^ ") bottom/100% 2px no-repeat")
  in
  styles
    [
      rule ".cm-mergeView .cm-editor .cm-scroller, .cm-mergeView .cm-editor"
        [ ("height", "auto !important"); ("overflow-y", "visible !important") ];
      rule ".cm-merge-a .cm-changedLine, .cm-editor .cm-deletedChunk"
        [ ("background-color", "rgba(160, 128, 100, .08)") ];
      rule ".cm-merge-b .cm-changedLine, .cm-editor .cm-inlineChangedLine"
        [ ("background-color", "rgba(100, 160, 128, .08)") ];
      rule
        ".cm-editor:not(.cm-dark).cm-merge-a .cm-changedText, \
         .cm-editor:not(.cm-dark) .cm-deletedChunk .cm-deletedText"
        (underline "#ee443366");
      rule
        ".cm-dark.cm-merge-a .cm-changedText, .cm-dark .cm-deletedChunk \
         .cm-deletedText"
        (underline "#ffaa9966");
      rule ".cm-editor:not(.cm-dark).cm-merge-b .cm-changedText"
        (underline "#22bb22aa");
      rule ".cm-dark.cm-merge-b .cm-changedText" (underline "#88ff88aa");
      rule ".cm-merge-b .cm-deletedText" (background "#ff000033");
      rule
        ".cm-editor .cm-insertedLine, .cm-editor .cm-deletedLine, .cm-editor \
         .cm-deletedLine del"
        [ ("text-decoration", "none") ];
      rule ".cm-editor .cm-deletedChunk" [ ("padding-left", "6px") ];
      rule ".cm-deletedChunk .cm-chunkButtons"
        [ ("position", "absolute"); ("inset-inline-end", "5px") ];
      rule ".cm-deletedChunk button"
        [
          ("border", "none");
          ("cursor", "pointer");
          ("color", "white");
          ("margin", "0 2px");
          ("border-radius", "3px");
        ];
      rule ".cm-deletedChunk button[name=accept]" (background "#2a2");
      rule ".cm-deletedChunk button[name=reject]" (background "#d43");
      rule ".cm-editor .cm-collapsedLines"
        [ ("padding", "5px 5px 5px 10px"); ("cursor", "pointer") ];
      rule ".cm-editor .cm-collapsedLines:before"
        [ ("content", "\"⦚\""); ("margin-inline-end", "7px") ];
      rule ".cm-editor .cm-collapsedLines:after"
        [ ("content", "\"⦚\""); ("margin-inline-start", "7px") ];
      rule ".cm-editor:not(.cm-dark) .cm-collapsedLines"
        [
          ("color", "#444");
          ( "background",
            "linear-gradient(to bottom, transparent 0, #f3f3f3 30%, #f3f3f3 \
             70%, transparent 100%)" );
        ];
      rule ".cm-dark .cm-collapsedLines"
        [
          ("color", "#ddd");
          ( "background",
            "linear-gradient(to bottom, transparent 0, #222 30%, #222 70%, \
             transparent 100%)" );
        ];
      rule ".cm-editor .cm-changeGutter"
        [ ("width", "3px"); ("padding-left", "1px") ];
      rule
        ".cm-editor:not(.cm-dark).cm-merge-a .cm-changedLineGutter, \
         .cm-editor:not(.cm-dark) .cm-deletedLineGutter"
        (background "#e43");
      rule
        ".cm-dark.cm-merge-a .cm-changedLineGutter, .cm-dark \
         .cm-deletedLineGutter"
        (background "#fa9");
      rule ".cm-editor:not(.cm-dark).cm-merge-b .cm-changedLineGutter"
        (background "#2b2");
      rule ".cm-dark.cm-merge-b .cm-changedLineGutter" (background "#8f8");
      rule ".cm-editor .cm-inlineChangedLineGutter" (background "#75d");
    ]

let dark = State.Facet.of_ View.dark_theme true
