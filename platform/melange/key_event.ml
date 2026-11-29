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

(* Shared keymap shortcuts are OCaml byte strings on both backends. Keep an
   isolated surrogate as its three-byte WTF-8 encoding. *)
let key_of_browser_name name =
  let text = Utf16.of_js_string name in
  let length = Utf16.length text in
  let rec all_ascii index =
    index = length || (Utf16.get text index < 0x80 && all_ascii (index + 1))
  in
  if all_ascii 0 then Keymap.key_of_name name
  else
    let output = Buffer.create (length * 3) in
    let add_byte byte = Buffer.add_char output (Char.chr byte) in
    let rec add index =
      if index < length then (
        let unit = Utf16.get text index in
        let next =
          if unit >= 0xd800 && unit <= 0xdbff && index + 1 < length
          then Utf16.get text (index + 1) else 0
        in
        if next >= 0xdc00 && next <= 0xdfff then (
          let u = ((unit - 0xd800) lsl 10) + next - 0xdc00 + 0x10000 in
          Buffer.add_utf_8_uchar output (Uchar.of_int u);
          add (index + 2))
        else (
          if unit >= 0xd800 && unit <= 0xdfff then (
            add_byte (0xe0 lor (unit lsr 12));
            add_byte (0x80 lor ((unit lsr 6) land 0x3f));
            add_byte (0x80 lor (unit land 0x3f)))
          else Buffer.add_utf_8_uchar output (Uchar.of_int unit);
          add (index + 1)))
    in
    add 0;
    Keymap.key_of_name (Buffer.contents output)

let normalize t raw =
  let mods = Input.modifiers raw in
  let code = Input.key_code raw in
  let name =
    W3c_keyname.key_name ~browser:t.browser
      { key = raw_key raw; key_code = Some code; shift_key = mods.shift;
        meta_key = mods.meta; ctrl_key = mods.ctrl; alt_key = mods.alt }
  in
  Keymap.{
    key = key_of_browser_name name;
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
