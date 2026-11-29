module Host = Codemirror_ml_melange
module Dom = Host.Dom
module Sink = Host.Style_mod_dom

let check label condition = if not condition then failwith label
let require label = function Some value -> value | None -> failwith label

let css selector color =
  (selector, Some [ ("color", Style_mod.Value color) ])

let mod_a = Result.get_ok (Style_mod.create [ css ".style-mod-check" "red"; css ".auxiliary" "green" ])
let mod_b = Result.get_ok (Style_mod.create [ css ".style-mod-check" "blue" ])

let unicode_class = ".\u{03bb}-\u{1f680}"
let unicode_module =
  Result.get_ok (Style_mod.create [ css (".style-mod-check" ^ unicode_class) "purple" ])

let create_html_document : Dom.document -> Dom.document =
  [%mel.raw {|doc => doc.implementation.createHTMLDocument("")|}]
let shadow : Dom.element -> Dom.shadow_root =
  [%mel.raw {|element => element.attachShadow({mode: "open"})|}]
let disable_adoption : Dom.shadow_root -> unit =
  [%mel.raw {|root => Object.defineProperty(root, "adoptedStyleSheets", {value: undefined})|}]
let supports_constructed : Dom.shadow_root -> bool =
  [%mel.raw {|root => !!(root.adoptedStyleSheets && root.ownerDocument.defaultView.CSSStyleSheet)|}]
let add_external_sheet : Dom.shadow_root -> unit =
  [%mel.raw {|root => {
    const sheet = new root.ownerDocument.defaultView.CSSStyleSheet()
    sheet.insertRule(".external-style-mod-test {color: yellow}")
    root.adoptedStyleSheets = [sheet]
  }|}]
let constructed_count : Dom.shadow_root -> int =
  [%mel.raw {|root => root.adoptedStyleSheets.length|}]
let first_sheet_shared : Dom.shadow_root -> Dom.shadow_root -> bool =
  [%mel.raw {|(a, b) => a.adoptedStyleSheets[0] === b.adoptedStyleSheets[0]|}]
let sheet_rule : Dom.shadow_root -> int -> int -> string =
  [%mel.raw {|(root, sheet, rule) => root.adoptedStyleSheets[sheet].cssRules[rule]?.cssText || ""|}]
let clear_adoption : Dom.shadow_root -> unit =
  [%mel.raw {|root => { root.adoptedStyleSheets = root.adoptedStyleSheets.slice(1) }|}]
let raises_css_syntax_error : (unit -> unit) -> bool =
  [%mel.raw {|run => {
    try { run(); return false }
    catch (error) { return error.name === "SyntaxError" }
  }|}]
let text_content : Dom.element -> string =
  [%mel.raw {|element => element.textContent|}]
let color : Dom.element -> string =
  [%mel.raw {|element => element.ownerDocument.defaultView.getComputedStyle(element).color|}]

external get_attribute : Dom.element -> string -> string = "getAttribute" [@@mel.send]
external frame_document : Dom.element -> Dom.document = "contentDocument" [@@mel.get]

let add document parent tag =
  let element = Dom.create_element document tag in
  Dom.append_child parent (Dom.node_of_element element);
  element

let tag root = require "style tag" (Dom.query_selector root "style")
let is_first parent element =
  Dom.same_node
    (require "parent first child" (Dom.first_child parent))
    (Dom.node_of_element element)

let document_tag document =
  let document = create_html_document document in
  let root = Dom.Document document in
  let head = require "document head" (Dom.query_selector root "head") |> Dom.node_of_element in
  let before = add document head "meta" in
  Sink.mount root ~nonce:"first" [ mod_a; mod_b ];
  let style = tag root in
  check "style starts at first child" (is_first head style);
  check "initial nonce" (get_attribute style "nonce" = "first");
  check "serialized order" (text_content style =
    Style_mod.get_rules mod_a ^ "\n" ^ Style_mod.get_rules mod_b ^ "\n");
  Dom.insert_before head (Dom.node_of_element before) ~before:(Some (Dom.node_of_element style));
  Sink.mount root ~nonce:"" [ mod_a ];
  check "untouched tag position" (is_first head before);
  check "empty nonce leaves value" (get_attribute style "nonce" = "first");
  Dom.set_attribute style "nonce" "external";
  Sink.mount root ~nonce:"first" [ mod_b; mod_a ];
  check "live nonce restored" (get_attribute style "nonce" = "first");
  check "reordered style" (text_content style =
    Style_mod.get_rules mod_b ^ "\n" ^ Style_mod.get_rules mod_a ^ "\n");
  Dom.remove_child head (Dom.node_of_element style);
  Sink.mount root [ mod_b; mod_a ];
  check "same style reattached on no-op" (is_first head style)

let target document shadow =
  let child = add document (Dom.node_of_shadow_root shadow) "span" in
  Dom.set_attribute child "class" "style-mod-check";
  child

let fallback_tag document body =
  let container = add document body "div" |> shadow in
  disable_adoption container;
  let child = target document container in
  let root = Dom.Shadow_root container in
  Sink.mount root ~nonce:"fallback" [ mod_a ];
  check "fallback is prepended" (is_first (Dom.node_of_shadow_root container) (tag root));
  check "fallback nonce" (get_attribute (tag root) "nonce" = "fallback");
  check "fallback computed style" (color child = "rgb(255, 0, 0)");
  Dom.set_attribute child "class" {js|style-mod-check λ-🚀|js};
  Sink.mount root [ unicode_module ];
  check "non-ASCII style selector is realized" (color child = "rgb(128, 0, 128)")

let constructed document body =
  let first = add document body "div" |> shadow in
  check "Chromium supports constructed stylesheets" (supports_constructed first);
  let second = add document body "div" |> shadow in
  let first_target = target document first and second_target = target document second in
  add_external_sheet first;
  let first_root = Dom.Shadow_root first and second_root = Dom.Shadow_root second in
  Sink.mount first_root ~nonce:"ignored" [ mod_a; mod_b ];
  Sink.mount second_root [];
  check "constructed sheet shared" (first_sheet_shared first second);
  check "constructed prepends without replacing external sheet"
    (constructed_count first = 2 && sheet_rule first 1 0 <> "");
  check "constructed roots have no style tags" (Dom.query_selector first_root "style" = None);
  check "constructed initial cascade" (color first_target = "rgb(0, 0, 255)");
  check "second root uses same cascade" (color second_target = color first_target);
  Sink.mount second_root [ mod_b; mod_a ];
  check "retained CSSOM rule and inserted rule"
    (sheet_rule first 0 0 = sheet_rule first 0 3
     && sheet_rule first 0 1 = sheet_rule first 0 4
     && sheet_rule first 0 4 <> "");
  check "CSSOM reorder observed by both roots"
    (color first_target = "rgb(255, 0, 0)" && color second_target = color first_target);
  clear_adoption first;
  Sink.mount first_root [ mod_b; mod_a ];
  check "constructed sheet reattached once"
    (first_sheet_shared first second && constructed_count first = 2);
  let frame = add document body "iframe" in
  let frame_doc = frame_document frame in
  let frame_body = require "frame body" (Dom.body frame_doc) |> Dom.node_of_element in
  let foreign = add frame_doc frame_body "div" |> shadow in
  Sink.mount (Dom.Shadow_root foreign) [ mod_b ];
  let child = target frame_doc foreign in
  check "iframe sheet uses distinct document and constructor"
    (not (first_sheet_shared first foreign) && color child = "rgb(0, 0, 255)");
  let partial =
    Result.get_ok (Style_mod.create [ css ".style-mod-check" "red"; css ".invalid[" "blue" ])
  in
  check "invalid CSSOM rule raises"
    (raises_css_syntax_error (fun () -> Sink.mount (Dom.Shadow_root foreign) [ mod_b; partial ]));
  check "earlier CSSOM insertion survives"
    (color child = "rgb(255, 0, 0)" && sheet_rule foreign 0 2 = "")

let run () =
  let document = require "browser document" (Dom.global_document ()) in
  let body = require "browser body" (Dom.body document) |> Dom.node_of_element in
  document_tag document;
  fallback_tag document body;
  constructed document body;
  Js.Promise.resolve ()
