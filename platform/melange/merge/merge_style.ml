(* Based on @codemirror/merge src/theme.ts at
   d206cc871bf9f8bdaaa46e1030265da8bce468b5.
   Copyright (C) 2018-2021 by Marijn Haverbeke and others. MIT license. *)

let rule selector declarations =
  ( selector,
    Some
      (List.map
         (fun (property, value) -> (property, Style_mod.Value value))
         declarations) )

let theme =
  lazy
    (Result.get_ok
       (Style_mod.create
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
            rule
              ".cm-mergeView .cm-editor > .cm-scroller, .cm-mergeView \
               .cm-editor"
              [
                ("height", "auto !important");
                ("overflow-y", "visible !important");
              ];
            rule ".cm-merge-a .cm-changedLine, .cm-merge-b .cm-deletedChunk"
              [ ("background-color", "rgba(160, 128, 100, .08)") ];
            rule
              ".cm-merge-b .cm-changedLine, .cm-merge-b .cm-inlineChangedLine"
              [ ("background-color", "rgba(100, 160, 128, .08)") ];
            rule
              ".cm-merge-a:not(.cm-dark) .cm-changedText, \
               .cm-merge-b:not(.cm-dark) .cm-deletedChunk .cm-deletedText"
              [
                ( "background",
                  "linear-gradient(#ee443366, #ee443366) bottom/100% 2px \
                   no-repeat" );
              ];
            rule
              ".cm-merge-a.cm-dark .cm-changedText, .cm-merge-b.cm-dark \
               .cm-deletedChunk .cm-deletedText"
              [
                ( "background",
                  "linear-gradient(#ffaa9966, #ffaa9966) bottom/100% 2px \
                   no-repeat" );
              ];
            rule ".cm-merge-b:not(.cm-dark) .cm-changedText"
              [
                ( "background",
                  "linear-gradient(#22bb22aa, #22bb22aa) bottom/100% 2px \
                   no-repeat" );
              ];
            rule ".cm-merge-b.cm-dark .cm-changedText"
              [
                ( "background",
                  "linear-gradient(#88ff88aa, #88ff88aa) bottom/100% 2px \
                   no-repeat" );
              ];
            rule ".cm-merge-b .cm-deletedText" [ ("background", "#ff000033") ];
            rule
              ".cm-merge-b .cm-insertedLine, .cm-merge-a .cm-deletedLine, \
               .cm-merge-b .cm-deletedLine, .cm-merge-b .cm-deletedLine del"
              [ ("text-decoration", "none") ];
            rule ".cm-merge-b .cm-deletedChunk" [ ("padding-left", "6px") ];
            rule ".cm-merge-b .cm-deletedChunk .cm-chunkButtons"
              [ ("position", "absolute"); ("inset-inline-end", "5px") ];
            rule ".cm-merge-b .cm-deletedChunk button"
              [
                ("border", "none");
                ("cursor", "pointer");
                ("color", "white");
                ("margin", "0 2px");
                ("border-radius", "3px");
              ];
            rule ".cm-merge-b .cm-deletedChunk button[name=accept]"
              [ ("background", "#2a2") ];
            rule ".cm-merge-b .cm-deletedChunk button[name=reject]"
              [ ("background", "#d43") ];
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
                  "linear-gradient(to bottom, transparent 0, #f3f3f3 30%, \
                   #f3f3f3 70%, transparent 100%)" );
              ];
            rule ".cm-editor.cm-dark .cm-collapsedLines"
              [
                ("color", "#ddd");
                ( "background",
                  "linear-gradient(to bottom, transparent 0, #222 30%, #222 \
                   70%, transparent 100%)" );
              ];
            rule ".cm-merge-gutters .cm-changeGutter"
              [ ("width", "3px"); ("padding-left", "1px") ];
            rule
              ".cm-merge-a:not(.cm-dark) .cm-changedLineGutter, \
               .cm-merge-b:not(.cm-dark) .cm-deletedLineGutter"
              [ ("background", "#e43") ];
            rule
              ".cm-merge-a.cm-dark .cm-changedLineGutter, .cm-merge-b.cm-dark \
               .cm-deletedLineGutter"
              [ ("background", "#fa9") ];
            rule ".cm-merge-b:not(.cm-dark) .cm-changedLineGutter"
              [ ("background", "#2b2") ];
            rule ".cm-merge-b.cm-dark .cm-changedLineGutter"
              [ ("background", "#8f8") ];
            rule ".cm-merge-gutters .cm-inlineChangedLineGutter"
              [ ("background", "#75d") ];
            rule ".cm-gutters.cm-merge-gutters"
              [
                ("display", "flex");
                ("position", "sticky");
                ("inset-inline-start", "0");
                ("min-height", "100%");
                ("flex-shrink", "0");
                ("align-self", "stretch");
                ("box-sizing", "border-box");
                ("z-index", "200");
                ("pointer-events", "none");
              ];
            rule ".cm-editor:not(.cm-dark) .cm-merge-gutters"
              [
                ("background-color", "#f5f5f5");
                ("color", "#6c6c6c");
                ("border-inline-end", "1px solid #ddd");
              ];
            rule ".cm-editor.cm-dark .cm-merge-gutters"
              [ ("background-color", "#333338"); ("color", "#ccc") ];
            rule ".cm-merge-gutters .cm-gutter"
              [
                ("display", "flex !important");
                ("flex-direction", "column");
                ("flex-shrink", "0");
                ("box-sizing", "border-box");
                ("min-height", "100%");
                ("overflow", "hidden");
              ];
            rule ".cm-merge-gutters .cm-gutterElement"
              [ ("box-sizing", "border-box") ];
          ]))

let mount root ?nonce () =
  Codemirror_ml_melange.Style_mod_dom.mount root ?nonce [ Lazy.force theme ]
