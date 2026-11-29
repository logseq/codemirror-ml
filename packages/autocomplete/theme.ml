(* Ported from CodeMirror autocomplete 6.20.4 src/theme.ts, MIT,
   Marijn Haverbeke and contributors. *)
let info_margin = 30.
let info_width = 400.

let rule selector declarations =
  ".cm-editor " ^ selector,
  Some (List.map (fun (property, value) -> property, Style_mod.Value value) declarations)

let rules =
  let icon kinds glyph =
    (List.map (fun kind -> ".cm-editor .cm-completionIcon-" ^ kind ^ ":after") kinds
      |> String.concat ", "),
    Some ["content", Style_mod.Value glyph]
  in
  Result.get_ok (Style_mod.create [
    rule ".cm-tooltip" [
      "border", "1px solid #bbb"; "background-color", "#f5f5f5";
      "box-sizing", "border-box"];
    rule ".cm-tooltip.cm-tooltip-autocomplete > ul" [
      "font-family", "monospace"; "white-space", "nowrap"; "overflow", "hidden auto";
      "max-width_fallback", "700px"; "max-width", "min(700px, 95vw)";
      "min-width", "250px"; "max-height", "10em"; "height", "100%";
      "list-style", "none"; "margin", "0"; "padding", "0"];
    rule ".cm-tooltip-autocomplete ul > li, .cm-editor .cm-tooltip-autocomplete ul > completion-section" [
      "padding", "1px 3px"; "line-height", "1.2"];
    rule ".cm-tooltip-autocomplete ul > li" [
      "overflow-x", "hidden"; "text-overflow", "ellipsis"; "cursor", "pointer"];
    rule ".cm-tooltip-autocomplete ul > completion-section" [
      "display", "list-item"; "border-bottom", "1px solid silver";
      "padding-left", "0.5em"; "opacity", "0.7"];
    rule ".cm-tooltip-autocomplete ul li[aria-selected]" ["background", "#17c"; "color", "white"];
    rule ".cm-tooltip-autocomplete-disabled ul li[aria-selected]" ["background", "#777"];
    (".cm-editor.cm-dark .cm-tooltip-autocomplete ul li[aria-selected]",
      Some ["background", Style_mod.Value "#347"; "color", Style_mod.Value "white"]);
    (".cm-editor.cm-dark .cm-tooltip-autocomplete-disabled ul li[aria-selected]",
      Some ["background", Style_mod.Value "#444"]);
    rule ".cm-completionPage" [
      "display", "block"; "text-align", "center"; "opacity", "0.5"; "cursor", "pointer"];
    rule ".cm-tooltip.cm-completionInfo" [
      "position", "absolute"; "padding", "3px 9px"; "width", "max-content";
      "max-width", "400px"; "box-sizing", "border-box"; "white-space", "pre-line"];
    rule ".cm-completionInfo.cm-completionInfo-left" ["right", "100%"];
    rule ".cm-completionInfo.cm-completionInfo-right" ["left", "100%"];
    rule ".cm-completionInfo.cm-completionInfo-left-narrow" ["right", "30px"];
    rule ".cm-completionInfo.cm-completionInfo-right-narrow" ["left", "30px"];
    rule ".cm-snippetField" ["background-color", "#00000022"];
    (".cm-editor.cm-dark .cm-snippetField", Some ["background-color", Style_mod.Value "#ffffff22"]);
    rule ".cm-snippetFieldPosition" [
      "vertical-align", "text-top"; "width", "0"; "height", "1.15em";
      "display", "inline-block"; "margin", "0 -0.7px -.7em"; "border-left", "1.4px dotted #888"];
    rule ".cm-completionMatchedText" ["text-decoration", "underline"];
    rule ".cm-completionDetail" ["margin-left", "0.5em"; "font-style", "italic"];
    rule ".cm-completionIcon" [
      "font-size", "90%"; "width", ".8em"; "display", "inline-block";
      "text-align", "center"; "padding-right", ".6em"; "opacity", "0.6";
      "box-sizing", "content-box"];
    icon ["function"; "method"] "'ƒ'";
    icon ["class"] "'○'";
    icon ["interface"] "'◌'";
    icon ["variable"] "'𝑥'";
    icon ["constant"] "'𝐶'";
    icon ["type"] "'𝑡'";
    icon ["enum"] "'∪'";
    icon ["property"] "'□'";
    icon ["keyword"] "'🔑︎'";
    icon ["namespace"] "'▢'";
    rule ".cm-completionIcon-text:after" [
      "content", "'abc'"; "font-size", "50%"; "vertical-align", "middle"];
  ])

let extension =
  Codemirror_ml_state.Facet.of_ Codemirror_ml_view.Editor_view.style_modules [rules]
