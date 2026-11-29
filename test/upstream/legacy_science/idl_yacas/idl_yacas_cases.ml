(* Fixtures from @codemirror/legacy-modes 6.5.5 and @codemirror/streamparser 6.0.0. *)

module Legacy = Codemirror_ml_legacy_modes
module Mode = Legacy.Mode
module Stream = Mode.Stream
module Parser = Mode.Parser
module Data = Codemirror_ml_state.Editor_state.Language_data
module Key = Codemirror_ml_state.Typed_key

let units values =
  match Mode.Text.of_code_units values with
  | Ok text -> text
  | Error _ -> failwith "Invalid UTF-16 fixture"

let check_tokens parser state line expected =
  let stream = Stream.create ~tab_size:4 ~indent_unit:2 line in
  let rec check = function
    | [] ->
        if not (Stream.eol stream) then
          failwith
            (Printf.sprintf "%s: unexpected token at %d" parser.Parser.name
               (Stream.pos stream))
    | (width, style) :: rest ->
        let start = Stream.pos stream in
        let expected_style = if style = "" then None else Some style in
        Stream.set_start stream start;
        let actual_style = parser.Parser.token stream state in
        let actual_width = Stream.pos stream - start in
        if actual_width <> width || actual_style <> expected_style then
          failwith
            (Printf.sprintf
               "%s at %d: expected %d units of %S, got %d units of %S"
               parser.name start width style actual_width
               (Option.value ~default:"<none>" actual_style));
        check rest
  in
  check expected

let data_value (type a) (key : a Key.t) : Mode.metadata -> a option =
  let find (Data.Value (candidate, value)) : a option =
    match Key.equal candidate key with
    | Some Key.Refl -> Some value
    | None -> None
  in
  List.find_map find

let autocomplete_hash =
  List.fold_left
    (fun hash name ->
      let with_name =
        String.fold_left
          (fun hash ch -> ((hash * 31) + Char.code ch) land 0xffffff)
          hash name
      in
      with_name * 31 land 0xffffff)
    0

let check_idl () =
  let parser = Legacy.Idl.idl in
  let state = parser.start_state 2 in
  assert (parser.name = "idl");
  assert parser.merge_tokens;
  parser.blank_line state 2;
  let copy = parser.copy_state state in
  assert (parser.indent copy (Mode.text "end") ~unit_width:2 = None);
  let data = Option.get parser.language_data in
  assert (List.length data = 1);
  let names = Option.get (data_value Mode.autocomplete data) in
  assert (List.length names = 926);
  assert (autocomplete_hash names = 1783003);
  List.iter
    (fun (line, expected) -> check_tokens parser copy line expected)
    [
      ( Mode.text " \tPrO name, NUM ; 😀 rest",
        [
          (2, "");
          (3, "keyword");
          (1, "");
          (4, "variable");
          (1, "");
          (1, "");
          (3, "variable");
          (1, "");
          (9, "comment");
        ] );
      ( Mode.text
          "if endif print PrInTé print_ PRINT2 pro😀 !pi query_* QuErY__ \
           QUERY_ASCII query_bogus",
        [
          (2, "keyword");
          (1, "");
          (5, "keyword");
          (1, "");
          (5, "builtin");
          (1, "");
          (5, "builtin");
          (1, "variable");
          (1, "");
          (6, "variable");
          (1, "");
          (6, "variable");
          (1, "");
          (3, "keyword");
          (2, "variable");
          (1, "");
          (1, "");
          (2, "variable");
          (1, "");
          (6, "builtin");
          (1, "operator");
          (1, "");
          (7, "builtin");
          (1, "");
          (11, "builtin");
          (1, "");
          (11, "variable");
        ] );
      ( Mode.text "AND or EQ lt lE GT ge ne NoT +-* &=<>/@#~$ ! : _foo café 😀x",
        [
          (3, "variable");
          (1, "");
          (2, "variable");
          (1, "");
          (2, "variable");
          (1, "");
          (2, "variable");
          (1, "");
          (2, "variable");
          (1, "");
          (2, "variable");
          (1, "");
          (2, "variable");
          (1, "");
          (2, "variable");
          (1, "");
          (3, "variable");
          (1, "");
          (1, "operator");
          (1, "operator");
          (1, "operator");
          (1, "");
          (1, "operator");
          (1, "operator");
          (1, "operator");
          (1, "operator");
          (1, "operator");
          (1, "operator");
          (1, "operator");
          (1, "operator");
          (1, "operator");
          (1, "");
          (1, "");
          (1, "");
          (1, "");
          (1, "");
          (4, "variable");
          (1, "");
          (4, "variable");
          (1, "");
          (3, "variable");
        ] );
      ( Mode.text
          "123 -4 +6 .5 -.5 1.25D-3 2e+5 9D4 123. 0xAF +0x1 -0xf 0XAF 0x . ..4 \
           6e+ 4.d2",
        [
          (3, "number");
          (1, "");
          (2, "number");
          (1, "");
          (2, "number");
          (1, "");
          (2, "number");
          (1, "");
          (3, "number");
          (1, "");
          (7, "number");
          (1, "");
          (4, "number");
          (1, "");
          (3, "number");
          (1, "");
          (3, "number");
          (1, "");
          (1, "");
          (4, "number");
          (1, "");
          (4, "number");
          (1, "");
          (4, "number");
          (1, "");
          (1, "number");
          (3, "variable");
          (1, "");
          (1, "number");
          (1, "variable");
          (1, "");
          (1, "");
          (1, "");
          (1, "");
          (2, "number");
          (1, "");
          (1, "number");
          (1, "variable");
          (1, "operator");
          (1, "");
          (1, "number");
          (1, "");
          (2, "variable");
        ] );
      ( Mode.text "\"a\"\"b\" 'it''s' \"\" '' \"😀\" \"unterminated",
        [
          (6, "string");
          (1, "");
          (7, "string");
          (1, "");
          (2, "string");
          (1, "");
          (2, "string");
          (1, "");
          (4, "string");
          (1, "");
          (1, "");
          (12, "variable");
        ] );
      ( Mode.text "\"a\"\"rest + still 'a''rest",
        [
          (3, "string");
          (1, "");
          (4, "variable");
          (1, "");
          (1, "operator");
          (1, "");
          (5, "variable");
          (1, "");
          (3, "string");
          (1, "");
          (4, "variable");
        ] );
      ( Mode.text "x y x y  HELp Keyword_set ſin ;ignored",
        [
          (1, "variable");
          (1, "");
          (1, "variable");
          (1, "");
          (3, "variable");
          (2, "");
          (4, "builtin");
          (1, "");
          (11, "variable");
          (1, "");
          (3, "variable");
          (1, "");
          (8, "comment");
        ] );
      ( units [| 0xd800; 0x78; 0x20; 0xdc00; 0x20; 0xa1; 0x20; 0xa0 |],
        [
          (2, "variable");
          (1, "");
          (1, "variable");
          (1, "");
          (1, "variable");
          (2, "");
        ] );
      (Mode.text "", []);
    ]

let () =
  check_idl ();
  print_endline "IDL legacy mode passed"
