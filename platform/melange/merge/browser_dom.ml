module Browser = Codemirror_ml_melange
module Dom = Browser.Dom
module State = Codemirror_ml_state

let node = Dom.node_of_element

let utf16 text =
  match Browser.Utf16.of_code_units (State.Utf16.to_code_units text) with
  | Ok text -> text
  | Error _ -> invalid_arg "Merge browser DOM: invalid UTF-16 code unit"

let js_string text =
  Browser.Utf16.to_js_string (utf16 (State.Utf16.of_utf8 text))

let set_attr element name value =
  Dom.set_attribute element (js_string name) (js_string value)

let element document tag = Dom.create_element document (js_string tag)

let div document cls =
  let element = Dom.create_element document "div" in
  Dom.set_attribute element "class" cls;
  element

let append parent child = Dom.append_child (node parent) (node child)

let remove node =
  Option.iter (fun parent -> Dom.remove_child parent node) (Dom.parent node)

let target element = Dom.target_of_node (node element)

type style

external style : Dom.element -> style = "style" [@@mel.get]
external set_top : style -> string -> unit = "top" [@@mel.set]
external set_height : style -> string -> unit = "height" [@@mel.set]
external set_margin_top : style -> string -> unit = "marginTop" [@@mel.set]

external set_property : style -> string -> string -> unit = "setProperty"
[@@mel.send]

external offset_height : Dom.element -> float = "offsetHeight" [@@mel.get]
external client_height : Dom.element -> float = "clientHeight" [@@mel.get]
external client_top : Dom.element -> float = "clientTop" [@@mel.get]

let px number = Js.Float.toString number ^ "px"
let top element value = set_top (style element) (px value)
let property element name value = set_property (style element) name value

let spacer_height element height =
  set_height (style element)
    ("calc(" ^ px height ^ " / var(--cm-merge-scale-y, 1))")

let row_dimensions element ~above ~height =
  let style = style element in
  set_margin_top style (px above);
  set_height style (px height)

let client_scale_y element box =
  let measured = Browser.Geometry.bottom box -. Browser.Geometry.top box
  and offset = offset_height element in
  if measured > 0. && offset > 0. then measured /. offset else 1.
