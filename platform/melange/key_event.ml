module Keymap = Codemirror_ml_view.Keymap

type navigator
external navigator : Dom.window -> navigator = "navigator" [@@mel.get]
external platform_name : navigator -> string = "platform" [@@mel.get]
external user_agent : navigator -> string = "userAgent" [@@mel.get]
external raw_key : [ `Keyboard ] Input.event -> string option = "key"
[@@mel.get] [@@mel.return undefined_to_opt]

type t = { browser : W3c_keyname.browser; platform : Keymap.platform }

let detect window =
  let data =
    Option.map
      (fun window ->
        let nav = navigator window in
        W3c_keyname.{ platform = platform_name nav; user_agent = user_agent nav })
      window
  in
  let browser = W3c_keyname.detect_browser data in
  let platform =
    match data with
    | Some nav ->
        let starts prefix = String.starts_with ~prefix nav.platform in
        if browser.mac || starts "iP" then Keymap.Mac
        else if starts "Win" then Windows
        else if starts "Linux" then Linux
        else Other
    | None -> Other
  in
  { browser; platform }

let platform t = t.platform

let normalize t raw =
  let mods = Input.modifiers raw in
  let code = Input.key_code raw in
  let name =
    W3c_keyname.key_name ~browser:t.browser
      { key = raw_key raw; key_code = Some code; shift_key = mods.shift;
        meta_key = mods.meta; ctrl_key = mods.ctrl; alt_key = mods.alt }
  in
  Keymap.{
    key = key_of_name name;
    modifiers = { alt = mods.alt; ctrl = mods.ctrl; meta = mods.meta; shift = mods.shift };
    base_key = Option.map key_of_name (W3c_keyname.base code);
    shifted_key = Option.map key_of_name (W3c_keyname.shift code);
    is_modifier =
      (match code with
      | 16 | 17 | 18 | 20 | 91 | 92 | 224 | 225 -> true
      | _ -> false);
  }

let apply (result : Keymap.dispatch_result) raw =
  if result.stop_propagation then Input.stop_propagation raw;
  if result.prevent_default then Input.prevent_default raw
