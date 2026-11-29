(* Ported from w3c-keyname 2.2.8, index.js, at
   5ea93b04bb62230c7de4165e3a9b5c840f05cd44.
   Copyright (C) 2016 by Marijn Haverbeke and others. See LICENSE. *)

type navigator = { platform : string; user_agent : string }
type browser = { mac : bool; ie : bool }

type keyboard_event = {
  key : string option;
  key_code : int option;
  shift_key : bool;
  meta_key : bool;
  ctrl_key : bool;
  alt_key : bool;
}

let javascript_strings =
  match Sys.backend_type with Sys.Other "Melange" -> true | _ -> false

let rec prefix_matches text offset prefix index =
  index = String.length prefix
  || text.[offset + index] = prefix.[index]
     && prefix_matches text offset prefix (index + 1)

let starts_at text offset prefix =
  offset <= String.length text - String.length prefix
  && prefix_matches text offset prefix 0

let mac_platform platform =
  let rec scan index =
    index <= String.length platform - 3
    && (starts_at platform index "Mac" || scan (index + 1))
  in
  scan 0

let is_line_terminator text index =
  match Char.code text.[index] with
  | 0x0A | 0x0D | 0x2028 | 0x2029 -> true
  | 0xE2 when not javascript_strings ->
      starts_at text index "\u{2028}" || starts_at text index "\u{2029}"
  | _ -> false

let ie_user_agent user_agent =
  let length = String.length user_agent in
  let digit_at index =
    index < length
    && match user_agent.[index] with '0' .. '9' -> true | _ -> false
  in
  let rec skip_digits index =
    if digit_at index then skip_digits (index + 1) else index
  in
  (* ECMAScript's dot does not cross a line terminator. Track whether the
     current line contains a viable Trident prefix to scan it only once. *)
  let rec scan index trident =
    if index = length then false
    else if starts_at user_agent index "MSIE " && digit_at (index + 5) then true
    else if trident && starts_at user_agent index "rv:" && digit_at (index + 3)
    then true
    else if is_line_terminator user_agent index then scan (index + 1) false
    else if starts_at user_agent index "Trident/" then
      let major = index + 8 in
      let dot = skip_digits major in
      let valid_major =
        dot - major >= 2 || (dot - major = 1 && user_agent.[major] >= '7')
      in
      if valid_major && dot < length && user_agent.[dot] = '.' then
        scan (dot + 1) true
      else scan dot trident
    else scan (index + 1) trident
  in
  scan 0 false

let detect_browser = function
  | None -> { mac = false; ie = false }
  | Some { platform; user_agent } ->
      { mac = mac_platform platform; ie = ie_user_agent user_agent }

let name_table entries =
  let names = Array.make 223 None in
  List.iter (fun (code, name) -> names.(code) <- Some name) entries;
  names

let base_names =
  let base =
    name_table
      [
        (8, "Backspace");
        (9, "Tab");
        (10, "Enter");
        (12, "NumLock");
        (13, "Enter");
        (16, "Shift");
        (17, "Control");
        (18, "Alt");
        (20, "CapsLock");
        (27, "Escape");
        (32, " ");
        (33, "PageUp");
        (34, "PageDown");
        (35, "End");
        (36, "Home");
        (37, "ArrowLeft");
        (38, "ArrowUp");
        (39, "ArrowRight");
        (40, "ArrowDown");
        (44, "PrintScreen");
        (45, "Insert");
        (46, "Delete");
        (59, ";");
        (61, "=");
        (91, "Meta");
        (92, "Meta");
        (106, "*");
        (107, "+");
        (108, ",");
        (109, "-");
        (110, ".");
        (111, "/");
        (144, "NumLock");
        (145, "ScrollLock");
        (160, "Shift");
        (161, "Shift");
        (162, "Control");
        (163, "Control");
        (164, "Alt");
        (165, "Alt");
        (173, "-");
        (186, ";");
        (187, "=");
        (188, ",");
        (189, "-");
        (190, ".");
        (191, "/");
        (192, "`");
        (219, "[");
        (220, "\\");
        (221, "]");
        (222, "'");
      ]
  in
  for digit = 0 to 9 do
    let name = Some (string_of_int digit) in
    base.(48 + digit) <- name;
    base.(96 + digit) <- name
  done;
  for number = 1 to 24 do
    base.(111 + number) <- Some ("F" ^ string_of_int number)
  done;
  for code = 65 to 90 do
    base.(code) <- Some (String.make 1 (Char.chr (code + 32)))
  done;
  base

let shift_names =
  let shift =
    name_table
      [
        (48, ")");
        (49, "!");
        (50, "@");
        (51, "#");
        (52, "$");
        (53, "%");
        (54, "^");
        (55, "&");
        (56, "*");
        (57, "(");
        (59, ":");
        (61, "+");
        (173, "_");
        (186, ":");
        (187, "+");
        (188, "<");
        (189, "_");
        (190, ">");
        (191, "?");
        (192, "~");
        (219, "{");
        (220, "|");
        (221, "}");
        (222, "\"");
      ]
  in
  for code = 65 to 90 do
    shift.(code) <- Some (String.make 1 (Char.chr code))
  done;
  shift

let lookup names code =
  if code >= 0 && code < Array.length names then names.(code) else None

let base = lookup base_names

let shift code =
  match lookup shift_names code with
  | Some _ as shifted -> shifted
  | None -> base code

let single_utf16_unit key =
  let length = String.length key in
  if javascript_strings then length = 1
  else if length = 1 then Char.code key.[0] < 0x80
  else if length < 2 || length > 3 then false
  else
    let decoded = String.get_utf_8_uchar key 0 in
    Uchar.utf_decode_is_valid decoded
    && Uchar.utf_decode_length decoded = length
    (* A three-byte WTF-8 surrogate denotes one UTF-16 code unit. *)
    || length = 3
       && key.[0] = '\xED'
       && (match key.[1] with '\xA0' .. '\xBF' -> true | _ -> false)
       && match key.[2] with '\x80' .. '\xBF' -> true | _ -> false

let key_name ~browser event =
  let key = Option.value event.key ~default:"" in
  (* macOS Cmd+Shift and IE Shift can omit Shift's effect in .key. *)
  let ignore_key =
    browser.mac && event.meta_key && event.shift_key && (not event.ctrl_key)
    && not event.alt_key
    || (browser.ie && event.shift_key && single_utf16_unit key)
    || key = "Unidentified"
  in
  let name =
    if (not ignore_key) && key <> "" then key
    else
      let table = if event.shift_key then shift else base in
      match Option.bind event.key_code table with
      | Some name -> name
      | None -> if key = "" then "Unidentified" else key
  in
  (* Legacy Edge names. *)
  match name with
  | "Esc" -> "Escape"
  | "Del" -> "Delete"
  | "Left" -> "ArrowLeft"
  | "Up" -> "ArrowUp"
  | "Right" -> "ArrowRight"
  | "Down" -> "ArrowDown"
  | _ -> name
