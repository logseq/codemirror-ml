open Codemirror_ml_commands.Command_descriptor

let check label condition = if not condition then failwith label

let rec drop count values =
  match values with
  | _ :: rest when count > 0 -> drop (count - 1) rest
  | _ -> values

let () =
  let names = List.map name all in
  check "command count" (List.length names = 102);
  check "unique command identities" (List.length (List.sort_uniq compare all) = 102);
  check "unique command names" (List.length (List.sort_uniq String.compare names) = 102);
  check "logical cursor takes a state target" (target CursorCharForwardLogical = State);
  check "visual cursor takes a view target" (target CursorCharForward = View);
  check "history is a state command" (target Undo = State);
  check "standard map order"
    (List.length standard_keymap = 39 && List.map (fun b -> b.run) (drop 26 standard_keymap)
     = List.map (fun b -> b.run) emacs_style_keymap);
  check "default map precedes the standard map"
    (List.length default_keymap = 59 && drop 20 default_keymap = standard_keymap);
  let emacs_b = List.hd emacs_style_keymap in
  let mac_b = List.nth standard_keymap 26 in
  check "standalone Emacs Ctrl-b explicitly prevents default" emacs_b.prevent_default;
  check "macOS copy drops prevention and retains Shift action"
    (not mac_b.prevent_default && mac_b.shift = Some SelectCharLeft);
  check "macOS-only copy"
    (key_for_platform Mac mac_b = Some "Ctrl-b"
     && key_for_platform Linux mac_b = None
     && key_for_platform Windows mac_b = None);
  let mac_group_left = List.nth standard_keymap 1 in
  check "macOS replacement and portable fallback"
    (key_for_platform Mac mac_group_left = Some "Alt-ArrowLeft"
     && key_for_platform Windows mac_group_left = Some "Mod-ArrowLeft");
  let history_keys platform = List.filter_map (key_for_platform platform) history_keymap in
  check "macOS history order"
    (history_keys Mac = [ "Mod-z"; "Mod-Shift-z"; "Mod-u"; "Mod-Shift-u" ]);
  check "Linux history order"
    (history_keys Linux = [ "Mod-z"; "Mod-y"; "Ctrl-Shift-z"; "Mod-u"; "Alt-u" ]);
  check "Windows history order"
    (history_keys Windows = [ "Mod-z"; "Mod-y"; "Mod-u"; "Alt-u" ]);
  check "history always prevents default"
    (List.for_all (fun b -> b.prevent_default) history_keymap);
  check "opt-in Tab has a shifted action"
    (key_for_platform Other indent_with_tab = Some "Tab"
     && indent_with_tab.run = IndentMore && indent_with_tab.shift = Some IndentLess);
  print_endline "Command descriptor and keymap contract passed"
