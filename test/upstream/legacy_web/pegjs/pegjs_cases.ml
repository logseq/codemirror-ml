(* Upstream-derived cases from @codemirror/legacy-modes 6.5.5. *)
open Codemirror_ml_legacy_modes
module S = Mode.Stream

let mode = Pegjs.pegjs
let stream source = S.create ~tab_size:4 ~indent_unit:2 (Mode.text source)

let tokens state source =
  let stream = stream source in
  let rec read retries tokens =
    if S.eol stream then List.rev tokens |> String.concat " "
    else
      let start = S.pos stream in
      S.set_start stream start;
      let style = mode.token stream state in
      let stop = S.pos stream in
      if stop > start then
        let token =
          Printf.sprintf "%d-%d%s" start stop
            (match style with None -> "" | Some style -> ":" ^ style)
        in
        read 0 (token :: tokens)
      else if retries < 9 then read (retries + 1) tokens
      else failwith ("stalled on " ^ source)
  in
  read 0 []

let check label examples =
  let state = mode.start_state 2 in
  List.iter
    (fun (line, expected) ->
      let actual = tokens state line in
      if expected <> actual then
        failwith
          (Printf.sprintf "%s line %S\nexpected %s\n     got %s" label line
             expected actual))
    examples

let check_empty_class () =
  let state = mode.start_state 2 in
  let input = stream "[]" in
  assert (mode.token input state = Some "bracket");
  S.set_start input 1;
  assert (mode.token input state = None && S.pos input = 1);
  assert (mode.token input state = Some "bracket" && S.pos input = 2)

let check_copy () =
  let state = mode.start_state 2 in
  ignore (tokens state "{let word = `continue");
  let copy = mode.copy_state state in
  assert (tokens state "`;" = "0-1:string.special 1-2");
  assert (tokens copy "next" = "0-4:variable")

let check_malformed_line_separators () =
  let separator = "\226\128\168" in
  let state = mode.start_state 2 in
  assert (tokens state ("'" ^ separator ^ "'") = "0-3:property string");
  assert (tokens state ("/*" ^ separator ^ "*/") = "0-5:comment")

let () =
  assert (mode.name = "pegjs" && mode.merge_tokens);
  assert (mode.language_data = None);
  assert (mode.indent (mode.start_state 2) (Mode.text "}") ~unit_width:2 = None);
  check_empty_class ();
  check_copy ();
  check_malformed_line_separators ();
  check "grammar"
    [
      ( "Start = label:Rule (\"!\" / '?')? end:[a-z\\]🧡]+ // trailing",
        "0-5:variable-2 5-6 6-7 7-8 8-13:variable 13-14 14-18:variable-2 18-19 \
         19-20:bracket 20-23:property string 23-24 24-25 25-26 26-29:property \
         string 29-30:bracket 30-31 31-32 32-35:variable 35-36 36-37:bracket \
         37-44 44-45:bracket 45-46 46-47 47-58:comment" );
      ( "Rule = name:(Identifier / '.') !EOF",
        "0-4:variable-2 4-5 5-6 6-7 7-11:variable 11-12 12-13:bracket \
         13-23:variable-2 23-24 24-25 25-26 26-29:property string \
         29-30:bracket 30-31 31-32 32-35:variable-2" );
      ( "Identifier = [A-Za-z_] [a-z0-9_]*",
        "0-10:variable-2 10-11 11-12 12-13 13-14:bracket 14-21 21-22:bracket \
         22-23 23-24:bracket 24-31 31-32:bracket 32-33" );
      ("another = [abc", "0-7:variable-2 7-8 8-9 9-10 10-11:bracket 11-14");
      ( "def] [\\]x] [] [a\\",
        "0-3 3-4:bracket 4-5 5-6:bracket 6-9 9-10:bracket 10-11 11-12:bracket \
         12-13:bracket 13-14 14-15:bracket 15-16 16-17" );
      ( "xyz] EOF = !.",
        "0-3:variable-2 3-4:bracket 4-5 5-8:variable-2 8-9 9-10 10-11 11-12 \
         12-13" );
    ];
  check "strings and comments"
    [
      ("/* opening comment", "0-18:comment");
      ("  ** / still in comment", "0-23:comment");
      ( "  **/ Rule = 'single\\'quoted' / \"double\\\"quoted\"",
        "0-5:comment 5-6 6-10:variable-2 10-11 11-12 12-13 13-29:property \
         string 29-30 30-31 31-32 32-48:property string" );
      ("\"multiline\\", "0-11:property string");
      ( "  \\\" continued\" / '\\\\'",
        "0-15:property string 15-16 16-17 17-18 18-22:property string" );
      ( "'a\"b' \"a'b\" /* text */ // tail",
        "0-5:property string 5-6 6-11:property string 11-12 12-22:comment \
         22-23 23-30:comment" );
      ( "r = ['x'/*comment*/a] ]",
        "0-1:variable-2 1-2 2-3 3-4 4-5:bracket 5-8:property string \
         8-19:comment 19-20 20-21:bracket 21-22 22-23:bracket" );
      ("q = [", "0-1:variable-2 1-2 2-3 3-4 4-5:bracket");
      ("  \"x\" z]", "0-7 7-8:bracket");
    ];
  check "embedded JavaScript"
    [
      ( "{ function helper(arg) { return { nested: arg, str: \"}\" }; } }",
        "0-1 1-2 2-10:keyword 10-11 11-17:def 17-18 18-21:def 21-22 22-23 \
         23-24 24-25 25-31:keyword 31-32 32-33 33-34 34-40:property 40-41 \
         41-42 42-45:variableName.local 45-46 46-47 47-50:property 50-51 51-52 \
         52-55:property string 55-56 56-57 57-58 58-59 59-60 60-61 61-62" );
      ( "Start = (&{ return helper(\"a\").nested; } value:Name) {",
        "0-5:variable-2 5-6 6-7 7-8 8-9:bracket 9-10 10-11 11-12 12-18:keyword \
         18-19 19-25:variableName.local 25-26 26-29:property string 29-30 \
         30-31 31-37:property 37-38 38-39 39-40 40-41 41-46:variable 46-47 \
         47-51:variable-2 51-52:bracket 52-53 53-54" );
      ( "  const r = /[{}]/g;",
        "0-2 2-7:keyword 7-8 8-9:def 9-10 10-11:operator 11-12 \
         12-19:string.special 19-20" );
      ( "  const t = `x${value}`;",
        "0-2 2-7:keyword 7-8 8-9:def 9-10 10-11:operator 11-12 \
         12-16:string.special 16-21:variable 21-22:string.special \
         22-23:string.special 23-24" );
      ("  /* comment with brace {", "0-2 2-25:comment");
      ( "  } */ return [{value: t}];",
        "0-6:comment 6-7 7-13:keyword 13-14 14-15:bracket 15-25 25-26 26-27" );
      ("}", "0-1");
      ( "Name = [a-z]+",
        "0-4:variable-2 4-5 5-6 6-7 7-8:bracket 8-11 11-12:bracket 12-13" );
      ( "R = {return 3} [a] 'b' /* comment */ // line",
        "0-1:variable-2 1-2 2-3 3-4 4-5 5-11:keyword 11-12 12-13:number 13-14 \
         14-15 15-16:bracket 16-17 17-18:bracket 18-19 19-22:property string \
         22-23 23-36:comment 36-37 37-44:comment" );
    ];
  ()
