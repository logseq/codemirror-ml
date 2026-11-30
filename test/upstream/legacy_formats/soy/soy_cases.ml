(* Styled spans compared to CodeMirror 5.65.18. Compound Soy token names
   and HTML brackets use this repository's native highlight vocabulary. *)

open Codemirror_ml_legacy_modes
open Mode.Parser
module Stream = Mode.Stream

let check state source expected =
  let stream = Stream.create ~tab_size:4 ~indent_unit:2 (Mode.text source) in
  let rec read spans =
    if Stream.eol stream then List.rev spans
    else
      let from_ = Stream.pos stream in
      Stream.set_start stream from_;
      let style = Soy.soy.token stream state in
      let to_ = Stream.pos stream in
      if to_ <= from_ then failwith "Soy tokenizer failed to advance";
      let spans =
        match style with None -> spans | Some tag -> (from_, to_, tag) :: spans
      in
      read spans
  in
  let actual = read [] in
  if actual <> expected then
    let describe spans =
      spans
      |> List.map (fun (from_, to_, style) -> Printf.sprintf "%d-%d %s" from_ to_ style)
      |> String.concat ", "
    in
    failwith
      (Printf.sprintf "%S\nExpected %s\nActual   %s" source (describe expected)
         (describe actual))

let () =
  let state = Soy.soy.start_state 2 in
  check state "{namespace demo.example}"
    [ (0, 10, "keyword"); (11, 23, "variable"); (23, 24, "keyword") ];
  check state "{template .hello}"
    [ (0, 9, "keyword"); (10, 16, "def"); (16, 17, "keyword") ];
  check state "{@param name: string}"
    [ (0, 7, "keyword"); (8, 12, "def"); (14, 20, "type"); (20, 21, "keyword") ];
  check state "<div title=\"Hi {$name}"
    [
      (0, 1, "angleBracket"); (1, 4, "tag"); (5, 10, "attribute");
      (11, 15, "string"); (15, 16, "keyword"); (16, 21, "variable-2");
      (21, 22, "keyword");
    ];
  let copied = Soy.soy.copy_state state in
  let continuation = " 🐚\">Hello {$name}!</div>" in
  let spans =
    [
      (1, 4, "string"); (4, 5, "angleBracket"); (11, 12, "keyword");
      (12, 17, "variable-2"); (17, 18, "keyword"); (19, 21, "angleBracket");
      (21, 24, "tag"); (24, 25, "angleBracket");
    ]
  in
  check state continuation spans;
  check copied continuation spans;
  check state "{for $n in range(2)}{if $n > 0}{$n}{else}{print \"x}\"}{/if}{/for}"
    [
      (0, 4, "keyword"); (5, 7, "def"); (8, 10, "keyword");
      (11, 16, "variableName.function"); (17, 18, "atom"); (19, 20, "keyword");
      (20, 23, "keyword"); (24, 26, "variable-2"); (27, 28, "operator");
      (29, 30, "atom"); (30, 31, "keyword"); (31, 32, "keyword");
      (32, 34, "variable-2"); (34, 35, "keyword"); (35, 40, "keyword");
      (40, 41, "keyword"); (41, 47, "keyword"); (48, 49, "string");
      (49, 52, "string"); (52, 53, "keyword"); (53, 57, "keyword");
      (57, 58, "keyword"); (58, 63, "keyword"); (63, 64, "keyword");
    ];
  check state "{$n} {/template}"
    [
      (0, 1, "keyword"); (1, 3, "variableName.special invalid");
      (3, 4, "keyword"); (5, 15, "keyword"); (15, 16, "keyword");
    ];
  check state "{template .x kind=\"text\"}"
    [
      (0, 9, "keyword"); (10, 12, "def"); (13, 17, "attribute");
      (18, 19, "string"); (19, 24, "string"); (24, 25, "keyword");
    ];
  check state "{literal}<b>{$shown}</b>{/literal}"
    [ (0, 9, "keyword"); (24, 33, "keyword"); (33, 34, "keyword") ];
  check state "/* c { print" [ (0, 2, "comment"); (2, 12, "comment") ];
  check state " */{$ij.foo}"
    [ (0, 3, "comment"); (3, 4, "keyword"); (4, 7, "variable-2"); (11, 12, "keyword") ];
  check state "{/template}" [ (0, 10, "keyword"); (10, 11, "keyword") ];
  check state "{template .x}" [ (0, 9, "keyword"); (10, 12, "def"); (12, 13, "keyword") ];
  check state "<script>const answer = {$ij.answer};</script>"
    [
      (0, 1, "angleBracket"); (1, 7, "tag"); (7, 8, "angleBracket");
      (8, 13, "keyword"); (14, 20, "def"); (21, 22, "operator");
      (23, 24, "keyword"); (24, 27, "variable-2"); (34, 35, "keyword");
      (36, 38, "angleBracket"); (38, 44, "tag"); (44, 45, "angleBracket");
    ];
  check state "{let $x: record(value: map('k': range(1))) /}"
    [
      (0, 4, "keyword"); (5, 7, "def"); (9, 15, "keyword"); (16, 21, "property");
      (23, 26, "keyword"); (27, 28, "string"); (28, 30, "string");
      (32, 37, "variableName.function"); (38, 39, "atom"); (43, 45, "keyword");
    ];
  check state "{call .entry}{param value: $x /}{/call}"
    [
      (0, 5, "keyword"); (6, 12, "variable-2"); (12, 13, "keyword");
      (13, 19, "keyword"); (20, 25, "property"); (27, 29, "variable-2");
      (30, 32, "keyword"); (32, 38, "keyword"); (38, 39, "keyword");
    ];
  check state "{/template}" [ (0, 10, "keyword"); (10, 11, "keyword") ]
