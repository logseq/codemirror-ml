open W3c_keyname

let check label expected actual =
  if actual <> expected then failwith ("w3c-keyname 2.2.8: " ^ label)

let event ?key ?key_code ?(shift_key = false) ?(meta_key = false)
    ?(ctrl_key = false) ?(alt_key = false) () =
  { key; key_code; shift_key; meta_key; ctrl_key; alt_key }

let test_upstream_key_names () =
  let no_browser = detect_browser None in
  let flags ~platform ~user_agent =
    detect_browser (Some { platform; user_agent })
  in
  let mac = flags ~platform:"MacIntel" ~user_agent:"Firefox" in
  let ie = flags ~platform:"Win32" ~user_agent:"Trident/7.0; rv:11.0" in
  let line_separator, lone_surrogate =
    match Sys.backend_type with
    | Sys.Other "Melange" -> ({js|\u2028|js}, {js|\ud800|js})
    | _ -> ("\u{2028}", "\xED\xA0\x80")
  in
  List.iter
    (fun (label, expected, actual) -> check label expected actual)
    [
      ("no navigator", { mac = false; ie = false }, no_browser);
      ("Mac platform", { mac = true; ie = false }, mac);
      ("Trident IE", { mac = false; ie = true }, ie);
      ( "independent flags and MSIE substring",
        { mac = true; ie = true },
        flags ~platform:"beforeMacafter" ~user_agent:"Mozilla MSIE 6.0" );
      ( "multi-digit Trident major and version",
        { mac = false; ie = true },
        flags ~platform:"iPhone" ~user_agent:"Trident/06.rv:1" );
      ( "old Trident",
        { mac = false; ie = false },
        flags ~platform:"macintel" ~user_agent:"Trident/6.0; rv:11.0" );
      ( "Trident rv must start with an ASCII digit",
        { mac = false; ie = false },
        flags ~platform:"Win32" ~user_agent:"Trident/7.0; rv:" );
      ( "Trident version requires a dot",
        { mac = false; ie = false },
        flags ~platform:"Win32" ~user_agent:"Trident/7; rv:11" );
      ( "Trident rv cannot cross a JavaScript line terminator",
        { mac = false; ie = false },
        flags ~platform:"Win32"
          ~user_agent:("Trident/7.0" ^ line_separator ^ "rv:11") );
    ];
  List.iter
    (fun (code, normal, shifted) ->
      check (Printf.sprintf "base[%d]" code) normal (base code);
      check (Printf.sprintf "shift[%d]" code) shifted (shift code))
    [
      (-1, None, None);
      (10, Some "Enter", Some "Enter");
      (32, Some " ", Some " ");
      (48, Some "0", Some ")");
      (59, Some ";", Some ":");
      (65, Some "a", Some "A");
      (90, Some "z", Some "Z");
      (96, Some "0", Some "0");
      (112, Some "F1", Some "F1");
      (135, Some "F24", Some "F24");
      (136, None, None);
      (173, Some "-", Some "_");
      (220, Some "\\", Some "|");
      (222, Some "'", Some "\"");
    ];
  let cases =
    [
      ( "prefer the modern key",
        no_browser,
        event ~key:"someKey" ~key_code:65 (),
        "someKey" );
      ("space key", no_browser, event ~key:" " ~key_code:65 (), " ");
      ("missing key", no_browser, event ~key_code:65 (), "a");
      ( "empty key",
        no_browser,
        event ~key:"" ~shift_key:true ~key_code:65 (),
        "A" );
      ("missing key and code", no_browser, event (), "Unidentified");
      ( "unidentified key",
        no_browser,
        event ~key:"Unidentified" ~key_code:65 (),
        "a" );
      ( "unidentified key with unknown code",
        no_browser,
        event ~key:"Unidentified" ~key_code:0 (),
        "Unidentified" );
      ( "Mac Cmd+Shift",
        mac,
        event ~key:"a" ~key_code:65 ~meta_key:true ~shift_key:true (),
        "A" );
      ( "Mac Cmd+Shift+Ctrl",
        mac,
        event ~key:"a" ~key_code:65 ~meta_key:true ~shift_key:true
          ~ctrl_key:true (),
        "a" );
      ( "Mac Cmd+Shift+Alt",
        mac,
        event ~key:"a" ~key_code:65 ~meta_key:true ~shift_key:true ~alt_key:true
          (),
        "a" );
      ( "Mac Cmd+Shift with unknown code",
        mac,
        event ~key:"Esc" ~key_code:0 ~meta_key:true ~shift_key:true (),
        "Escape" );
      ( "IE Shift with a BMP key",
        ie,
        event ~key:({js|鍵|js}) ~key_code:65 ~shift_key:true (),
        "A" );
      ( "IE Shift with a lone surrogate",
        ie,
        event ~key:lone_surrogate ~key_code:65 ~shift_key:true (),
        "A" );
      ( "IE Shift with an astral key",
        ie,
        event ~key:({js|😀|js}) ~key_code:65 ~shift_key:true (),
        ({js|😀|js}) );
      ( "IE Shift with two code units",
        ie,
        event ~key:({js|é©|js}) ~key_code:65 ~shift_key:true (),
        ({js|é©|js}) );
      ("IE without Shift", ie, event ~key:"a" ~key_code:66 (), "a");
      ( "IE Shift with a named key",
        ie,
        event ~key:"Enter" ~key_code:65 ~shift_key:true (),
        "Enter" );
      ("Esc alias", no_browser, event ~key:"Esc" (), "Escape");
      ("Del alias", no_browser, event ~key:"Del" (), "Delete");
      ("Left alias", no_browser, event ~key:"Left" (), "ArrowLeft");
      ("Up alias", no_browser, event ~key:"Up" (), "ArrowUp");
      ("Right alias", no_browser, event ~key:"Right" (), "ArrowRight");
      ("Down alias", no_browser, event ~key:"Down" (), "ArrowDown");
    ]
  in
  List.iter
    (fun (label, browser, event, expected) ->
      check label expected (key_name ~browser event))
    cases

let () = test_upstream_key_names ()
