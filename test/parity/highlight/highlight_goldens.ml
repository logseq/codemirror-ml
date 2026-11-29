(* Captured from @codemirror/theme-one-dark 6.1.3 and
   @codemirror/language 6.13.1. The generated editor class is normalized
   to .editor. Tag names come from @lezer/highlight 1.2.5. *)

let palette =
  [
    "chalky=#e5c07b";
    "coral=#e06c75";
    "cyan=#56b6c2";
    "invalid=#ffffff";
    "ivory=#abb2bf";
    "stone=#7d8799";
    "malibu=#61afef";
    "sage=#98c379";
    "whiskey=#d19a66";
    "violet=#c678dd";
    "darkBackground=#21252b";
    "highlightBackground=#2c313a";
    "background=#282c34";
    "tooltipBackground=#353a42";
    "selection=#3E4451";
    "cursor=#528bff";
  ]

let theme_rules =
  [
    ".editor {color: #abb2bf; background-color: #282c34;}";
    ".editor .cm-content {caret-color: #528bff;}";
    ".editor .cm-cursor, .editor .cm-dropCursor {border-left-color: #528bff;}";
    ".editor.cm-focused > .cm-scroller > .cm-selectionLayer \
     .cm-selectionBackground, .editor .cm-selectionBackground, .editor \
     .cm-content ::selection {background-color: #3E4451;}";
    ".editor .cm-panels {background-color: #21252b; color: #abb2bf;}";
    ".editor .cm-panels.cm-panels-top {border-bottom: 2px solid black;}";
    ".editor .cm-panels.cm-panels-bottom {border-top: 2px solid black;}";
    ".editor .cm-searchMatch {background-color: #72a1ff59; outline: 1px solid \
     #457dff;}";
    ".editor .cm-searchMatch.cm-searchMatch-selected {background-color: \
     #6199ff2f;}";
    ".editor .cm-activeLine {background-color: #6699ff0b;}";
    ".editor .cm-selectionMatch {background-color: #aafe661a;}";
    ".editor.cm-focused .cm-matchingBracket, .editor.cm-focused \
     .cm-nonmatchingBracket {background-color: #bad0f847;}";
    ".editor .cm-gutters {background-color: #282c34; color: #7d8799; border: \
     none;}";
    ".editor .cm-activeLineGutter {background-color: #2c313a;}";
    ".editor .cm-foldPlaceholder {background-color: transparent; border: none; \
     color: #ddd;}";
    ".editor .cm-tooltip {border: none; background-color: #353a42;}";
    ".editor .cm-tooltip .cm-tooltip-arrow:before {border-top-color: \
     transparent; border-bottom-color: transparent;}";
    ".editor .cm-tooltip .cm-tooltip-arrow:after {border-top-color: #353a42; \
     border-bottom-color: #353a42;}";
    ".editor .cm-tooltip-autocomplete > ul > li[aria-selected] \
     {background-color: #2c313a; color: #abb2bf;}";
  ]

let one_dark_specs =
  [
    "keyword => color: #c678dd;";
    "name deleted character propertyName macroName => color: #e06c75;";
    "function(variableName) labelName => color: #61afef;";
    "color constant(name) standard(name) => color: #d19a66;";
    "definition(name) separator => color: #abb2bf;";
    "typeName className number changed annotation modifier self namespace => \
     color: #e5c07b;";
    "operator operatorKeyword url escape regexp link special(string) => color: \
     #56b6c2;";
    "meta comment => color: #7d8799;";
    "strong => font-weight: bold;";
    "emphasis => font-style: italic;";
    "strikethrough => text-decoration: line-through;";
    "link => color: #7d8799; text-decoration: underline;";
    "heading => font-weight: bold; color: #e06c75;";
    "atom bool special(variableName) => color: #d19a66;";
    "processingInstruction string inserted => color: #98c379;";
    "invalid => color: #ffffff;";
  ]

let default_specs =
  [
    "meta => color: #404740;";
    "link => text-decoration: underline;";
    "heading => text-decoration: underline; font-weight: bold;";
    "emphasis => font-style: italic;";
    "strong => font-weight: bold;";
    "strikethrough => text-decoration: line-through;";
    "keyword => color: #708;";
    "atom bool url contentSeparator labelName => color: #219;";
    "literal inserted => color: #164;";
    "string deleted => color: #a11;";
    "regexp escape special(string) => color: #e40;";
    "definition(variableName) => color: #00f;";
    "local(variableName) => color: #30a;";
    "typeName namespace => color: #085;";
    "className => color: #167;";
    "special(variableName) macroName => color: #256;";
    "definition(propertyName) => color: #00c;";
    "comment => color: #940;";
    "invalid => color: #f00;";
  ]
