(* Token endpoints, nullish styles, and indentation observed with
   @codemirror/legacy-modes@6.5.5 and @codemirror/streamparser@6.0.0. *)
open Codemirror_ml_legacy_modes
module Stream = Mode.Stream
module Text = Mode.Text
module Key = Codemirror_ml_state.Typed_key
module Data = Codemirror_ml_state.Editor_state.Language_data

let text = Mode.text
let units input = Result.get_ok (Text.of_code_units input)
let mode = Nginx.nginx

let scenarios =
  [
    ( "directives",
      [
        ( text "break return rewrite set",
          "5:keyword 6:- 12:keyword 13:- 20:keyword 21:- 24:keyword",
          0,
          -3 );
        ( text
            "include root server server_name listen internal proxy_pass \
             memcached_pass fastcgi_pass try_files",
          "7:controlKeyword 8:- 12:controlKeyword 13:- 19:controlKeyword 20:- \
           31:controlKeyword 32:- 38:controlKeyword 39:- 47:controlKeyword \
           48:- 58:controlKeyword 59:- 73:controlKeyword 74:- \
           86:controlKeyword 87:- 96:controlKeyword",
          0,
          -3 );
        ( text
            "http mail events types location upstream charset_map limit_except \
             if geo map",
          "4:controlKeyword 5:- 9:controlKeyword 10:- 16:controlKeyword 17:- \
           22:controlKeyword 23:- 31:controlKeyword 32:- 40:controlKeyword \
           41:- 52:controlKeyword 53:- 65:controlKeyword 66:- \
           68:controlKeyword 69:- 72:controlKeyword 73:- 76:controlKeyword",
          0,
          -3 );
        ( text "gzip GZIP proxy_passenger add_header xslt_typesdrew@li229-23",
          "4:keyword 5:- 25:tag 26:- 36:keyword 37:- 60:meta",
          0,
          -3 );
        ( text "constructor toString __proto__ propertyIsEnumerable",
          "20:tag 21:- 51:tag",
          0,
          -3 );
      ] );
    ( "word boundaries",
      [
        ( text "foo foo; foo= foo: foo// foo$ foo-bar bar\\baz $_dyn foo",
          "7:tag 8:- 9:- 13:- 14:- 18:- 19:- 23:- 24:- 25:- 37:tag 38:- 45:tag \
           46:- 55:tag",
          0,
          -3 );
        ( text "123 123ms $host 1.25 3% -10 001=27 4_8",
          "9:tag 10:- 17:tag 18:- 22:tag 23:tag 24:- 27:tag 28:- 32:- 38:tag",
          0,
          -3 );
        ( text "= ~= |= ~ | . , + > * / : [ ] ;",
          "1:- 2:- 4:- 5:- 7:- 8:- 9:tag 10:- 11:tag 12:- 13:- 14:- 15:- 16:- \
           17:- 18:- 19:- 20:- 21:- 22:- 23:- 24:- 25:- 26:- 27:- 28:- 29:- \
           30:- 31:-",
          0,
          -3 );
        ( text "@mediax @-prefix @m\\edia ! \u{a0}force !$$",
          "7:meta 8:- 16:meta 17:- 24:meta 25:- 33:keyword 34:- 35:keyword \
           37:tag",
          0,
          -3 );
        ( units
            [|
              0xd83d;
              0xde00;
              0x61;
              0x6c;
              0x70;
              0x68;
              0x61;
              0x20;
              0xe9;
              0x77;
              0x6f;
              0x72;
              0x64;
              0x20;
              0xd800;
              0x58;
              0x20;
              0xdc00;
            |],
          "1:tag 7:tag 8:- 13:tag 14:- 16:tag 17:- 18:tag",
          0,
          -3 );
      ] );
    ( "block and rule transitions",
      [
        (text "http{", "4:controlKeyword 5:-", 3, 0);
        (text "# ignored", "9:comment", 3, 0);
        (text "/* ignored */", "13:comment", 3, 0);
        (text "listen 123ms;", "6:controlKeyword 7:- 13:-", 3, 0);
        (text "unknown raw 7.5%~=", "11:variable 12:- 14:- 16:number 18:-", 6, 0);
        (text "}", "1:-", 0, -3);
        (text "}", "1:-", 0, -3);
        (text "unknown{", "8:-", 3, 0);
        (text "rule {", "5:variable 6:-", 6, 3);
        (text "foo; bar} ;", "4:- 5:- 9:- 10:- 11:-", 6, 0);
      ] );
    ( "at-rules",
      [
        (text "@media", "6:meta", 3, 0);
        (text "condition", "9:variable", 3, 0);
        (text "{", "1:-", 3, 0);
        (text "foo bar", "7:tag", 3, 0);
        (text "@other {", "6:meta 7:- 8:-", 6, 3);
        (text "!flag value", "5:keyword 6:- 11:number", 9, 3);
        (text "}", "1:-", 3, 0);
        (text "}", "1:-", 0, -3);
        (text "name@media {", "10:meta 11:- 12:-", 3, 0);
        (text "}", "1:-", 0, -3);
      ] );
    ( "comment delimiters",
      [
        (text "value/* c *", "11:comment", 0, -3);
        (text "", "", 0, -3);
        ( text " / still c **/gzip # trailing",
          "1:- 14:comment 18:keyword 19:- 29:comment",
          0,
          -3 );
        (text "<!SGML--", "8:comment", 0, -3);
        (text "> still sgml-", "13:comment", 0, -3);
        ( text "-> still sgml--- > -->root",
          "22:comment 26:controlKeyword",
          0,
          -3 );
        (text "a#! hidden", "10:comment", 0, -3);
      ] );
    ( "strings",
      [
        (text "name\"one\\\"two\" 'a\\'b'", "14:string 15:- 21:string", 0, -3);
        (text "'ordinary unterminated", "22:string", 0, -3);
        (text "gzip", "4:keyword", 0, -3);
        (text "\"continued\\", "11:string", 0, -3);
        (text "", "", 0, -3);
        (text "\t\u{a0}\u{feff}", "3:-", 0, -3);
        (text "  close\"root", "2:- 8:string 12:controlKeyword", 0, -3);
        (text "'escaped trailing \\\\", "20:string", 0, -3);
        (text "server", "6:controlKeyword", 0, -3);
        (text "'single continued\\", "18:string", 0, -3);
        (text "'gzip", "1:string 5:keyword", 0, -3);
      ] );
  ]

let forks =
  [
    ( ( text "http { \"continued\\",
        "4:controlKeyword 5:- 6:- 7:- 18:string",
        6,
        0 ),
      (text "end\" }", "4:string 5:- 6:-", 0, -3),
      (text "still\\", "6:string", 6, 0),
      (text "end\" value", "4:string 5:- 10:number", 6, 0),
      0 );
    ( (text "@media { /* comment", "6:meta 7:- 8:- 9:- 19:comment", 3, 0),
      (text "*/ }", "2:comment 3:- 4:-", 0, -3),
      (text "more *", "6:comment", 3, 0),
      (text "/ still */ value", "10:comment 11:- 16:tag", 3, 0),
      0 );
    ( ( text "http { listen",
        "4:controlKeyword 5:- 6:- 7:- 13:controlKeyword",
        6,
        0 ),
      (text "; }", "1:- 2:- 3:-", 0, -3),
      (text "name", "4:number", 6, 0),
      (text "}", "1:-", 0, -3),
      0 );
  ]

let trace_line state input =
  let stream = Stream.create ~tab_size:8 ~indent_unit:99 input in
  let rec loop acc =
    if Stream.eol stream then String.concat " " (List.rev acc)
    else
      let start = Stream.pos stream in
      Stream.set_start stream start;
      let style = mode.token stream state in
      let stop = Stream.pos stream in
      if stop <= start || stop > Text.length input then
        failwith (Printf.sprintf "nginx token cursor %d -> %d" start stop);
      let token =
        Printf.sprintf "%d:%s" stop (Option.value style ~default:"-")
      in
      loop (token :: acc)
  in
  if Text.length input = 0 then mode.blank_line state 8;
  loop []

let check_indent state label input ~unit_width expected =
  match mode.indent state (text input) ~unit_width with
  | Some actual when actual = expected -> ()
  | Some actual ->
      failwith
        (Printf.sprintf "%s: indent %S expected %d, got %d" label input expected
           actual)
  | None -> failwith (label ^ ": missing nginx indentation")

let check_line state label (input, expected, normal, closer) =
  let actual = trace_line state input in
  if actual <> expected then
    failwith (Printf.sprintf "%s: expected %S, got %S" label expected actual);
  check_indent state label "" ~unit_width:3 normal;
  check_indent state label "" ~unit_width:5 (normal / 3 * 5);
  check_indent state label "}tail" ~unit_width:3 closer;
  check_indent state label " }" ~unit_width:3 normal

let check_metadata () =
  assert (mode.name = "nginx");
  assert mode.merge_tokens;
  match mode.language_data with
  | Some [ Data.Value (key, value) ] -> (
      match Key.equal Mode.indent_on_input key with
      | Some Key.Refl ->
          List.iter
            (fun (input, expected) ->
              if value (text input) <> expected then
                failwith
                  (Printf.sprintf "nginx indentOnInput mismatch for %S" input))
            [
              ("}", true);
              ("\t \u{00a0}\u{1680}\u{200a}\u{2028}\u{2029}\u{feff}}", true);
              ("", false);
              (" ", false);
              ("}\n", false);
              ("} ", false);
              ("}}", false);
              ("x}", false);
              ("\u{0085}}", false);
              ("\u{180e}}", false);
            ]
      | None -> failwith "nginx metadata must be keyed by indent_on_input")
  | _ -> failwith "nginx must expose exactly one language datum"

let () =
  check_metadata ();
  List.iter
    (fun (label, lines) ->
      let state = mode.start_state 99 in
      check_indent state label "}" ~unit_width:3 (-3);
      List.iteri
        (fun index line ->
          check_line state (Printf.sprintf "%s line %d" label (index + 1)) line)
        lines)
    scenarios;
  List.iter
    (fun (prefix, left, right, next, left_indent) ->
      let state = mode.start_state 99 in
      check_line state "before copying" prefix;
      let copy = mode.copy_state state in
      check_line state "original after copying" left;
      check_line copy "copy after changing original" right;
      check_line copy "advance copy" next;
      check_indent state "original after advancing copy" "" ~unit_width:3
        left_indent)
    forks;
  Printf.printf "nginx: %d upstream-derived lines and %d copy forks passed\n"
    (List.fold_left
       (fun count (_, lines) -> count + List.length lines)
       0 scenarios)
    (List.length forks)
