(* Callback expectations from @codemirror/legacy-modes 6.5.5 and
   @codemirror/streamparser 6.0.0. See SPEC.md for the upstream revision. *)

open Codemirror_ml_legacy_modes
module Stream = Mode.Stream
module Text = Mode.Text

type span = Plain of int | Styled of string * int

let changes_cases =
  [
    ("", []);
    ("-", [ Styled ("tag", 1) ]);
    ("------", [ Styled ("tag", 6) ]);
    ("----x", [ Plain 5 ]);
    ("----\u{2028}", [ Plain 5 ]);
    (" ----", [ Plain 5 ]);
    ("# person@example.org", [ Plain 2; Styled ("string", 18) ]);
    ( "Mon Jan 1 00:00 UTC 2026 - Someone <mail@example.org>",
      [ Styled ("tag", 27); Plain 9; Styled ("string", 16); Plain 1 ] );
    ("Tue Feb  12 12:34:56 GMTX 1999 - ", [ Styled ("tag", 33) ]);
    ("Wed Mar 00 99:77 AXY 0000 - ", [ Styled ("tag", 28) ]);
    ("Thu Apr 00 99:77 AXY 0000 - ", [ Styled ("tag", 28) ]);
    ("Fri May 00 99:77 AXY 0000 - ", [ Styled ("tag", 28) ]);
    ("Sat Jun 00 99:77 AXY 0000 - ", [ Styled ("tag", 28) ]);
    ("Sun Jul 00 99:77 AXY 0000 - ", [ Styled ("tag", 28) ]);
    ("Mon Aug 00 99:77 AXY 0000 - ", [ Styled ("tag", 28) ]);
    ("Tue Sep 00 99:77 AXY 0000 - ", [ Styled ("tag", 28) ]);
    ("Wed Oct 00 99:77 AXY 0000 - ", [ Styled ("tag", 28) ]);
    ("Thu Nov 00 99:77 AXY 0000 - ", [ Styled ("tag", 28) ]);
    ("Fri Dec 00 99:77 AXY 0000 - ", [ Styled ("tag", 28) ]);
    ( " Monday Jan 1 00:00 UTC 2026 - foo@bar",
      [ Plain 31; Styled ("string", 7) ] );
    ("Mon jan 1 00:00 UTC 2026 - ", [ Plain 27 ]);
    ("Mon Jan   1 00:00 UTC 2026 - ", [ Plain 29 ]);
    ("Mon Jan 123 00:00 UTC 2026 - ", [ Plain 29 ]);
    ("Mon Jan 1 00:0 UTC 2026 - ", [ Plain 26 ]);
    ("Mon Jan 1 00:00:0 UTC 2026 - ", [ Plain 29 ]);
    ("Mon Jan 1 00:00 utc 2026 - ", [ Plain 27 ]);
    ("Mon Jan 1 00:00 UTCXX 2026 - ", [ Plain 29 ]);
    ("Mon Jan 1 00:00 UT 2026 - ", [ Plain 26 ]);
    ("Mon Jan 1 00:00 UTC 026 - ", [ Plain 26 ]);
    ("Mon Jan 1 00:00 UTC 2026 -", [ Plain 26 ]);
    ( ".+-_AZ09@.-_1+two@x@@y:éx@a😃z@q @domain empty@",
      [
        Styled ("string", 13);
        Styled ("string", 6);
        Plain 5;
        Styled ("string", 3);
        Plain 2;
        Styled ("string", 3);
        Plain 15;
      ] );
    ( "x@+j@p !--@-",
      [ Plain 2; Styled ("string", 4); Plain 2; Styled ("string", 4) ] );
    ("\t😃a@b", [ Plain 3; Styled ("string", 3) ]);
  ]

let spec_cases =
  [
    [
      ("", []);
      ("#foo %{x}", [ Styled ("comment", 9) ]);
      ( "Name(x)9: v # tail",
        [ Styled ("header", 9); Plain 3; Styled ("comment", 6) ] );
      ("1: x", [ Styled ("header", 2); Plain 2 ]);
      ("(): x", [ Styled ("header", 3); Plain 2 ]);
      (":", [ Plain 1 ]);
      ("A_B: bad", [ Plain 8 ]);
      ("ÉX: bad", [ Plain 7 ]);
      (" Name: bad", [ Plain 10 ]);
      ("a b: no", [ Plain 7 ]);
      ("Name:x #x", [ Styled ("header", 5); Plain 2; Styled ("comment", 2) ]);
    ];
    [
      ("%debug_packageExtra", [ Styled ("atom", 14); Plain 5 ]);
      ("%packageExtra", [ Styled ("atom", 8); Plain 5 ]);
      ("%descriptionExtra", [ Styled ("atom", 12); Plain 5 ]);
      ("%prepExtra", [ Styled ("atom", 5); Plain 5 ]);
      ("%buildExtra", [ Styled ("atom", 6); Plain 5 ]);
      ("%installExtra", [ Styled ("atom", 8); Plain 5 ]);
      ("%filesExtra", [ Styled ("atom", 6); Plain 5 ]);
      ("%cleanExtra", [ Styled ("atom", 6); Plain 5 ]);
      ("%changelogExtra", [ Styled ("atom", 10); Plain 5 ]);
      ("%preinstallExtra", [ Styled ("atom", 11); Plain 5 ]);
      ("%preunExtra", [ Styled ("atom", 6); Plain 5 ]);
      ("%postinstallExtra", [ Styled ("atom", 12); Plain 5 ]);
      ("%postunExtra", [ Styled ("atom", 7); Plain 5 ]);
      ("%pretransExtra", [ Styled ("atom", 9); Plain 5 ]);
      ("%posttransExtra", [ Styled ("atom", 10); Plain 5 ]);
      ("%preExtra", [ Styled ("atom", 4); Plain 5 ]);
      ("%postExtra", [ Styled ("atom", 5); Plain 5 ]);
      ("%triggerinExtra", [ Styled ("atom", 10); Plain 5 ]);
      ("%triggerunExtra", [ Styled ("atom", 10); Plain 5 ]);
      ("%verifyscriptExtra", [ Styled ("atom", 13); Plain 5 ]);
      ("%checkExtra", [ Styled ("atom", 6); Plain 5 ]);
      ("%triggerpostunExtra", [ Styled ("atom", 14); Plain 5 ]);
      ("%triggerpreinExtra", [ Styled ("atom", 13); Plain 5 ]);
      ("%triggerExtra", [ Styled ("atom", 8); Plain 5 ]);
    ];
    [
      (" %build", [ Plain 1; Styled ("keyword", 6) ]);
      ("%BUILD", [ Styled ("keyword", 6) ]);
      ( "$a0_$9 ${a0_} ${} ${bad-x} ${é} $é $_ $😃",
        [
          Styled ("def", 4);
          Styled ("def", 2);
          Plain 1;
          Styled ("def", 6);
          Plain 22;
          Styled ("def", 2);
          Plain 4;
        ] );
      ( "%{word} %{?something} %{!?} %{} %{?} %{foo-bar: baz!} %{ } %{é} \
         %{\tbad}",
        [
          Styled ("def", 7);
          Plain 1;
          Styled ("def", 13);
          Plain 16;
          Styled ("def", 16);
          Plain 1;
          Styled ("def", 4);
          Plain 13;
        ] );
    ];
    [
      ( "i386 i586 i686 x86_64 ppc64le ppc64 ppc ia64 s390x s390 sparc64 \
         sparcv9 sparc noarch alphaev6 alpha hppa mipsel",
        [
          Styled ("number", 4);
          Plain 1;
          Styled ("number", 4);
          Plain 1;
          Styled ("number", 4);
          Plain 1;
          Styled ("number", 6);
          Plain 1;
          Styled ("number", 7);
          Plain 1;
          Styled ("number", 5);
          Plain 1;
          Styled ("number", 3);
          Plain 1;
          Styled ("number", 4);
          Plain 1;
          Styled ("number", 5);
          Plain 1;
          Styled ("number", 4);
          Plain 1;
          Styled ("number", 7);
          Plain 1;
          Styled ("number", 7);
          Plain 1;
          Styled ("number", 5);
          Plain 1;
          Styled ("number", 6);
          Plain 1;
          Styled ("number", 8);
          Plain 1;
          Styled ("number", 5);
          Plain 1;
          Styled ("number", 4);
          Plain 1;
          Styled ("number", 6);
        ] );
      ( "bnoarchiture x86_64x i3866 alphaev6ish ARM64",
        [
          Plain 1;
          Styled ("number", 6);
          Plain 6;
          Styled ("number", 6);
          Plain 2;
          Styled ("number", 4);
          Plain 2;
          Styled ("number", 8);
          Plain 9;
        ] );
      ("10 + 9 && 3", [ Plain 11 ]);
    ];
    [
      ( "%ifnarchsuffix <= >= < > == && || ! ? = & | 091",
        [
          Styled ("keyword", 8);
          Plain 7;
          Styled ("operator", 2);
          Plain 1;
          Styled ("operator", 2);
          Plain 1;
          Styled ("operator", 1);
          Plain 1;
          Styled ("operator", 1);
          Plain 1;
          Styled ("operator", 2);
          Plain 1;
          Styled ("operator", 2);
          Plain 1;
          Styled ("operator", 2);
          Plain 1;
          Styled ("operator", 1);
          Plain 1;
          Styled ("operator", 1);
          Plain 7;
          Styled ("number", 3);
        ] );
      ("", []);
      ("# hidden", [ Styled ("comment", 8) ]);
      ("%elsewhere 7", [ Styled ("keyword", 5); Plain 6; Styled ("number", 1) ]);
      ("%endifmore 8", [ Styled ("keyword", 6); Plain 5; Styled ("number", 1) ]);
      ("%ifarchrest 9", [ Styled ("keyword", 7); Plain 5; Styled ("number", 1) ]);
      ("%ifmore !", [ Styled ("keyword", 3); Plain 5; Styled ("operator", 1) ]);
      ("4", [ Styled ("number", 1) ]);
      ("noarch", [ Styled ("number", 6) ]);
      ("5", [ Plain 1 ]);
      ("%if 9", [ Styled ("keyword", 3); Plain 1; Styled ("number", 1) ]);
      ("%{defined fedora}", [ Styled ("def", 17) ]);
      ("6", [ Plain 1 ]);
      ("%if 0", [ Styled ("keyword", 3); Plain 1; Styled ("number", 1) ]);
      ("noarch ", [ Styled ("number", 6); Plain 1 ]);
      ("7", [ Styled ("number", 1) ]);
      ("%{defined fedora} ", [ Styled ("def", 17); Plain 1 ]);
      ("8", [ Styled ("number", 1) ]);
      ("x86_64", [ Styled ("number", 6) ]);
      ("1", [ Plain 1 ]);
    ];
    [
      ( "%make_install %attr(0775,root,root) 66",
        [
          Styled ("keyword", 13);
          Plain 1;
          Styled ("keyword", 6);
          Styled ("number", 4);
          Plain 10;
          Styled ("keyword", 1);
          Plain 3;
        ] );
      ("%_(1", [ Styled ("keyword", 3); Styled ("number", 1) ]);
      ("", []);
      ("# 99 )", [ Styled ("comment", 6) ]);
      ( "10 %foo 2",
        [
          Styled ("number", 2);
          Plain 1;
          Styled ("keyword", 4);
          Plain 1;
          Styled ("number", 1);
        ] );
      ( "3 ) 4",
        [ Styled ("number", 1); Plain 1; Styled ("keyword", 1); Plain 2 ] );
      ("%attr (5) 6", [ Styled ("keyword", 5); Plain 6 ]);
      ( "%if(1) 2",
        [
          Styled ("keyword", 3);
          Plain 1;
          Styled ("number", 1);
          Plain 2;
          Styled ("number", 1);
        ] );
      ("noarch", [ Styled ("number", 6) ]);
    ];
    [
      ("%if 0", [ Styled ("keyword", 3); Plain 1; Styled ("number", 1) ]);
      ("$foo 3", [ Styled ("def", 4); Plain 1; Styled ("number", 1) ]);
      ("%if", [ Styled ("keyword", 3) ]);
      ( "$!%? 4",
        [
          Plain 1;
          Styled ("operator", 1);
          Plain 1;
          Styled ("operator", 1);
          Plain 1;
          Styled ("number", 1);
        ] );
      ("%post(foo) 6", [ Styled ("atom", 5); Plain 6; Styled ("number", 1) ]);
      ("noarch", [ Styled ("number", 6) ]);
      ("%post(77)", [ Styled ("atom", 5); Plain 4 ]);
      ("1 😃 %q", [ Plain 5; Styled ("keyword", 2) ]);
    ];
  ]

let stream input = Stream.create ~tab_size:4 ~indent_unit:2 input

let check_step context (mode : _ Mode.t) state stream width style =
  let start = Stream.pos stream in
  Stream.set_start stream start;
  let actual_style = mode.token stream state in
  let actual_width = Stream.pos stream - start in
  if actual_style <> style || actual_width <> width then
    let describe_style = function
      | None -> "null"
      | Some value -> Printf.sprintf "%S" value
    in
    failwith
      (Printf.sprintf "%s at %d: expected %s/%d, got %s/%d" context start
         (describe_style style) width
         (describe_style actual_style)
         actual_width)

let check_tokens context (mode : _ Mode.t) state stream spans =
  List.iter
    (function
      | Styled (style, width) ->
          check_step context mode state stream width (Some style)
      | Plain count ->
          for _ = 1 to count do
            check_step context mode state stream 1 None
          done)
    spans;
  if not (Stream.eol stream) then failwith (context ^ ": unexpected remainder")

let check_line (mode : _ Mode.t) state (input, spans) =
  if input = "" then mode.blank_line state 2;
  check_tokens
    (mode.name ^ " " ^ input)
    mode state
    (stream (Mode.text input))
    spans

let check_defaults (mode : _ Mode.t) name =
  let state = mode.start_state 4 in
  if
    mode.name <> name || mode.language_data <> None || (not mode.merge_tokens)
    || mode.indent state (Mode.text "  )") ~unit_width:4 <> None
  then failwith (name ^ ": callback defaults")

let check_copy () =
  let mode = Rpm.rpm_spec in
  let original = mode.start_state 2 in
  check_line mode original
    ("%if %attr(", [ Styled ("keyword", 3); Plain 1; Styled ("keyword", 6) ]);
  let copy = mode.copy_state original in
  check_step "end-of-line call" mode original (stream Text.empty) 0 None;
  check_line mode original
    ( "1 ! ) 4",
      [ Styled ("number", 1); Plain 3; Styled ("keyword", 1); Plain 2 ] );
  check_line mode copy
    ( "3 ! ) 8",
      [
        Styled ("number", 1);
        Plain 1;
        Styled ("operator", 1);
        Plain 1;
        Styled ("keyword", 1);
        Plain 1;
        Styled ("number", 1);
      ] );
  check_line mode original ("1 ! ) 4", [ Plain 7 ]);
  let s = stream (Mode.text "x%attr(9)") in
  Stream.set_pos s (-8);
  check_step "negative macro cursor" mode original s 6 (Some "keyword");
  check_step "negative digit cursor" mode original s 1 (Some "number");
  check_step "negative closing cursor" mode original s 1 (Some "keyword")

let check_changes_cursors () =
  let mode = Rpm.rpm_changes in
  let state = mode.copy_state (mode.start_state 2) in
  let s = stream (Mode.text "good@a!invalid@") in
  Stream.set_pos s 7;
  check_step "invalid email" mode state s 1 None;
  Stream.set_pos s 0;
  check_step "rewind before cached miss" mode state s 6 (Some "string");
  Stream.set_pos s (-8);
  check_step "negative cursor inside cached miss" mode state s 1 None;
  Stream.set_string s (Mode.text "invalid@");
  Stream.set_pos s 0;
  check_step "cache miss at line start" mode state s 1 None;
  Stream.set_string s (Mode.text "candidate@example");
  Stream.set_pos s 0;
  check_tokens "replacement line" mode state s [ Styled ("string", 17) ];
  check_step "end-of-line call" mode state s 0 None;
  Stream.set_pos s (-9);
  check_step "negative email cursor" mode state s 9 (Some "string");
  let units =
    Result.get_ok (Text.of_code_units [| 0xd800; 97; 64; 98; 0xdc00 |])
  in
  check_tokens "surrogate units" mode state (stream units)
    [ Plain 1; Styled ("string", 3); Plain 1 ]

let () =
  let changes = Rpm.rpm_changes and spec = Rpm.rpm_spec in
  check_defaults changes "rpmchanges";
  check_defaults spec "rpmspec";
  List.iter (check_line changes (changes.start_state 2)) changes_cases;
  List.iter
    (fun group -> List.iter (check_line spec (spec.start_state 2)) group)
    spec_cases;
  check_copy ();
  check_changes_cursors ()
