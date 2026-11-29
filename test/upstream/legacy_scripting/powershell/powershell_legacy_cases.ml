module Legacy = Codemirror_ml_legacy_modes
module Mode = Legacy.Mode
module Stream = Mode.Stream
module Data = Codemirror_ml_state.Editor_state.Language_data
module Key = Codemirror_ml_state.Typed_key

type style =
  | Space
  | Keyword
  | Number
  | Operator
  | Builtin
  | Punctuation
  | Variable
  | Comment
  | String
  | Invalid

let style_name = function
  | Space -> None
  | Keyword -> Some "keyword"
  | Number -> Some "number"
  | Operator -> Some "operator"
  | Builtin -> Some "builtin"
  | Punctuation -> Some "punctuation"
  | Variable -> Some "variable"
  | Comment -> Some "comment"
  | String -> Some "string"
  | Invalid -> Some "error"

let units values =
  match Mode.Text.of_code_units values with
  | Ok text -> text
  | Error _ -> failwith "Invalid code unit in fixture"

(* Expected token ends and styles from the pinned JavaScript tokenizer. *)

let tokenizer_cases =
  [
    ( "grammar precedence and boundaries",
      [
        ( Mode.text "\tIF elseif ForEach ForEach-Object if_like if-like if2 if.",
          [
            (1, Space);
            (3, Keyword);
            (4, Space);
            (10, Keyword);
            (11, Space);
            (18, Keyword);
            (19, Space);
            (33, Builtin);
            (34, Space);
            (41, Variable);
            (42, Space);
            (49, Variable);
            (50, Space);
            (53, Variable);
            (54, Space);
            (56, Keyword);
            (57, Punctuation);
          ] );
        ( Mode.text
            "Write-Host write-hostX Write-Host_ Get-ItemProperty \
             Set-StrictMode New-ItemProperty ImportSystemModules cd LS c: C:x \
             % ?",
          [
            (10, Builtin);
            (11, Space);
            (22, Variable);
            (23, Space);
            (34, Variable);
            (35, Space);
            (51, Builtin);
            (52, Space);
            (66, Builtin);
            (67, Space);
            (83, Builtin);
            (84, Space);
            (103, Builtin);
            (104, Space);
            (106, Builtin);
            (107, Space);
            (109, Builtin);
            (110, Space);
            (112, Builtin);
            (113, Space);
            (114, Variable);
            (115, Operator);
            (116, Variable);
            (117, Space);
            (118, Operator);
            (119, Space);
            (120, Builtin);
          ] );
        ( Mode.text
            "_name x- n-- a--b -parameter -eq -iNotMatch -Csplit -replace \
             -bxor -ge -join-more",
          [
            (5, Variable);
            (6, Space);
            (7, Variable);
            (8, Operator);
            (9, Space);
            (10, Variable);
            (12, Operator);
            (13, Space);
            (17, Variable);
            (18, Space);
            (19, Operator);
            (28, Variable);
            (29, Space);
            (32, Operator);
            (33, Space);
            (43, Operator);
            (44, Space);
            (51, Operator);
            (52, Space);
            (60, Operator);
            (61, Space);
            (66, Operator);
            (67, Space);
            (70, Operator);
            (71, Space);
            (76, Operator);
            (77, Operator);
            (81, Builtin);
          ] );
        ( Mode.text ".5 1. 1..2 12.3E-4D 0XAfLkb 3gb 4PB 17e+ 0xg",
          [
            (2, Number);
            (3, Space);
            (5, Number);
            (6, Space);
            (8, Number);
            (10, Number);
            (11, Space);
            (19, Number);
            (20, Space);
            (27, Number);
            (28, Space);
            (31, Number);
            (32, Space);
            (35, Number);
            (36, Space);
            (38, Number);
            (39, Variable);
            (40, Operator);
            (41, Space);
            (42, Number);
            (44, Variable);
          ] );
        ( Mode.text
            "() @() @{} [] {},;`\\ . .. += -= *= /= %= ++ -- + - * & ^ % : = ! \
             | / < >",
          [
            (1, Punctuation);
            (2, Punctuation);
            (3, Space);
            (5, Punctuation);
            (6, Punctuation);
            (7, Space);
            (9, Punctuation);
            (10, Punctuation);
            (11, Space);
            (12, Punctuation);
            (13, Punctuation);
            (14, Space);
            (15, Punctuation);
            (16, Punctuation);
            (17, Punctuation);
            (18, Punctuation);
            (19, Punctuation);
            (20, Punctuation);
            (21, Space);
            (22, Punctuation);
            (23, Space);
            (25, Operator);
            (26, Space);
            (28, Operator);
            (29, Space);
            (31, Operator);
            (32, Space);
            (34, Operator);
            (35, Space);
            (37, Operator);
            (38, Space);
            (40, Operator);
            (41, Space);
            (43, Operator);
            (44, Space);
            (46, Operator);
            (47, Space);
            (48, Operator);
            (49, Space);
            (50, Operator);
            (51, Space);
            (52, Operator);
            (53, Space);
            (54, Operator);
            (55, Space);
            (56, Operator);
            (57, Space);
            (58, Operator);
            (59, Space);
            (60, Operator);
            (61, Space);
            (62, Operator);
            (63, Space);
            (64, Operator);
            (65, Space);
            (66, Operator);
            (67, Space);
            (68, Operator);
            (69, Space);
            (70, Operator);
            (71, Space);
            (72, Operator);
          ] );
        ( Mode.text " ﻿≤🙂é",
          [ (2, Space); (3, Invalid); (4, Invalid); (5, Invalid); (6, Invalid) ]
        );
        ( units [| 0xd800; 0xdc00; 0xdfff |],
          [ (1, Invalid); (2, Invalid); (3, Invalid) ] );
      ] );
    ( "comments",
      [
        (Mode.text "# line comment", [ (14, Comment) ]);
        (Mode.text "<#> still a comment #", [ (21, Comment) ]);
        (Mode.text "", []);
        ( Mode.text "> still a comment <# nested #>break # tail",
          [ (30, Comment); (35, Keyword); (36, Space); (42, Comment) ] );
        ( Mode.text "<##>if < # non-block comment",
          [
            (4, Comment);
            (6, Keyword);
            (7, Space);
            (8, Operator);
            (9, Space);
            (28, Comment);
          ] );
      ] );
    ( "ordinary strings",
      [
        ( Mode.text "'it''s $literal' 'unterminated",
          [ (16, String); (17, Space); (30, Invalid) ] );
        ( Mode.text "\"a\"\"b`\"c`$d\" \"ends with escape `",
          [ (12, String); (13, Space); (32, Invalid) ] );
        ( Mode.text "\"$name/$scope:name/${long name}\"",
          [
            (1, String);
            (6, Variable);
            (7, String);
            (18, Variable);
            (19, String);
            (31, Variable);
            (32, String);
          ] );
        ( Mode.text "\"$ $\" $_ $?",
          [
            (1, String);
            (2, Invalid);
            (3, String);
            (4, Invalid);
            (5, String);
            (6, Space);
            (8, Builtin);
            (9, Space);
            (11, Builtin);
          ] );
        (Mode.text "\"$unterminated", [ (1, String); (14, Variable) ]);
        (Mode.text "tail\" after", [ (5, String); (6, Space); (11, Variable) ]);
        (Mode.text "\"unterminated", [ (13, Invalid) ]);
        (Mode.text "if", [ (2, Keyword) ]);
      ] );
    ( "variables and splats",
      [
        ( Mode.text
            "$true $null $$ $? $^ $_ $ErrorActionPreference $ErrorView \
             $PSVersionTable $trueMore $null-x $env:Path $- $ $:",
          [
            (5, Builtin);
            (6, Space);
            (11, Builtin);
            (12, Space);
            (14, Builtin);
            (15, Space);
            (17, Builtin);
            (18, Space);
            (20, Builtin);
            (21, Space);
            (23, Builtin);
            (24, Space);
            (46, Builtin);
            (47, Space);
            (57, Builtin);
            (58, Space);
            (73, Builtin);
            (74, Space);
            (83, Variable);
            (84, Space);
            (91, Variable);
            (92, Space);
            (101, Variable);
            (102, Space);
            (104, Variable);
            (105, Space);
            (106, Invalid);
            (107, Space);
            (109, Variable);
          ] );
        ( Mode.text "@args @: @- @ @' @\" @'args @'! @! ${two words",
          [
            (5, Variable);
            (6, Space);
            (8, Variable);
            (9, Space);
            (11, Variable);
            (12, Space);
            (13, Invalid);
            (14, Space);
            (16, Invalid);
            (17, Space);
            (19, Invalid);
            (20, Space);
            (26, Variable);
            (27, Space);
            (29, Invalid);
            (30, Operator);
            (31, Space);
            (32, Invalid);
            (33, Operator);
            (34, Space);
            (45, Variable);
          ] );
        (Mode.text "", []);
        ( Mode.text "continue} @args",
          [ (9, Variable); (10, Space); (15, Variable) ] );
      ] );
    ( "single quoted here-string",
      [
        (Mode.text "@'", [ (2, String) ]);
        (Mode.text "", []);
        (Mode.text "$literal \"$(not parsed)\"", [ (24, String) ]);
        (Mode.text " '@ still string", [ (16, String) ]);
        (Mode.text "\"@ still string", [ (15, String) ]);
        (Mode.text "'@if", [ (2, String); (4, Keyword) ]);
      ] );
    ( "double quoted here-string with nested state",
      [
        (Mode.text "@\"", [ (2, String) ]);
        (Mode.text "", []);
        ( Mode.text "$name ${open",
          [ (0, String); (5, Variable); (6, String); (12, Variable) ] );
        ( Mode.text "braces} $($(1) + \"nested $x\" + 2",
          [
            (7, Variable);
            (8, String);
            (10, Punctuation);
            (11, Invalid);
            (12, Punctuation);
            (13, Number);
            (14, Punctuation);
            (15, Space);
            (16, Operator);
            (17, Space);
            (25, String);
            (27, Variable);
            (28, String);
            (29, Space);
            (30, Operator);
            (31, Space);
            (32, Number);
          ] );
        (Mode.text "<# comment )", [ (12, Comment) ]);
        ( Mode.text "#> ) after `$escaped",
          [ (2, Comment); (3, Space); (4, Punctuation); (20, String) ] );
        (Mode.text "'@ still string", [ (15, String) ]);
        (Mode.text " \"@ still string", [ (16, String) ]);
        (Mode.text "\"@if", [ (2, String); (4, Keyword) ]);
      ] );
    ( "unbalanced parentheses and nested here-string return",
      [
        ( Mode.text ") \"$(@'",
          [
            (1, Punctuation);
            (2, Space);
            (3, String);
            (5, Punctuation);
            (7, String);
          ] );
        (Mode.text "literal $name", [ (13, String) ]);
        (Mode.text "'@)tail\"", [ (2, String); (3, Punctuation); (8, String) ]);
        (Mode.text "@\"", [ (2, String) ]);
        (Mode.text "$(@'", [ (0, String); (2, Punctuation); (4, String) ]);
        (Mode.text "inner", [ (5, String) ]);
        (Mode.text "'@) outer", [ (2, String); (3, Punctuation); (9, String) ]);
        (Mode.text "\"@if", [ (2, String); (4, Keyword) ]);
      ] );
  ]

let before_copy =
  ( Mode.text "\"outer $(1 + \"inner ${name",
    [
      (7, String);
      (9, Punctuation);
      (10, Number);
      (11, Space);
      (12, Operator);
      (13, Space);
      (20, String);
      (26, Variable);
    ] )

let original_branch =
  ( Mode.text "} after\") finished\"",
    [ (1, Variable); (8, String); (9, Punctuation); (19, String) ] )

let copied_branch =
  ( Mode.text "continued } inner\" + (2)) outer\"",
    [
      (11, Variable);
      (18, String);
      (19, Space);
      (20, Operator);
      (21, Space);
      (22, Punctuation);
      (23, Number);
      (24, Punctuation);
      (25, Punctuation);
      (32, String);
    ] )

let mode = Legacy.Powershell.power_shell

let trace state (line, expected) =
  let stream = Stream.create ~tab_size:4 ~indent_unit:2 line in
  if Stream.eol stream then mode.blank_line state 2;
  let rec loop retries = function
    | [] -> if not (Stream.eol stream) then failwith "Unconsumed input"
    | (expected_stop, expected_style) :: rest ->
        if Stream.eol stream then failwith "Missing expected token";
        let start = Stream.pos stream in
        Stream.set_start stream start;
        let style = mode.token stream state in
        let stop = Stream.pos stream in
        let name = Option.value ~default:"none" in
        if stop <> expected_stop || style <> style_name expected_style then
          failwith
            (Printf.sprintf "At %d, expected (%d, %s), got (%d, %s)" start
               expected_stop
               (name (style_name expected_style))
               stop (name style));
        let retries = if stop = start then retries + 1 else 0 in
        if retries = 10 then failwith "No progress after ten callbacks";
        loop retries rest
  in
  loop 0 expected

let check name f =
  try f () with Failure detail -> failwith (name ^ ": " ^ detail)

let check_info () =
  if mode.name <> "powershell" then failwith "Incorrect mode name";
  if not mode.merge_tokens then failwith "Incorrect token merge default";
  let state = mode.start_state 2 in
  trace state (Mode.text "if (", [ (2, Keyword); (3, Space); (4, Punctuation) ]);
  if mode.indent state (Mode.text ")") ~unit_width:2 <> None then
    failwith "Unexpected indentation";
  let comments : Mode.comment_tokens =
    match mode.language_data with
    | Some [ Data.Value (key, value) ] -> (
        match Key.equal key Mode.comment_tokens with
        | Some Key.Refl -> value
        | None -> failwith "Unexpected language data key")
    | _ -> failwith "Expected only comment metadata"
  in
  if
    comments <> { line = Some "#"; block = Some { open_ = "<#"; close = "#>" } }
  then failwith "Incorrect comment tokens"

let () =
  List.iter
    (fun (name, fixtures) ->
      check name (fun () -> List.iter (trace (mode.start_state 2)) fixtures))
    tokenizer_cases;
  check "copy with pending interpolation" (fun () ->
      let state = mode.start_state 2 in
      trace state before_copy;
      let copy = mode.copy_state state in
      trace state original_branch;
      trace copy copied_branch);
  check "mode configuration" check_info
