module Mode = Codemirror_ml_legacy_modes.Mode
module Stream = Mode.Stream
module Key = Codemirror_ml_state.Typed_key
module Data = Codemirror_ml_state.Editor_state.Language_data

let text = Mode.text
let units value = Result.get_ok (Mode.Text.of_code_units value)

let rec find : type a. a Key.t -> Mode.metadata -> a option =
 fun key -> function
  | [] -> None
  | Data.Value (other, value) :: rest -> (
      match Key.equal key other with
      | Some Key.Refl -> Some value
      | None -> find key rest)

let snapshots parser state line =
  let stream = Stream.create ~tab_size:4 ~indent_unit:2 line in
  let rec tokens stalled acc =
    if Stream.eol stream then String.concat " " (List.rev acc)
    else
      let start = Stream.pos stream in
      let style = parser.Mode.Parser.token stream state in
      let stop = Stream.pos stream in
      if stop <= start && stalled = 9 then
        failwith "Tokenizer failed to advance";
      let item = string_of_int stop ^ ":" ^ Option.value ~default:"-" style in
      if stop > start then Stream.set_start stream stop;
      tokens (if stop > start then 0 else stalled + 1) (item :: acc)
  in
  if Stream.eol stream then parser.Mode.Parser.blank_line state 2;
  tokens 0 []

let check_mode name parser ?line ?block ?brackets ?autocomplete
    ?(indent_on_input = []) ?(indent_probes = []) cases =
  let equal where expected actual =
    if expected <> actual then
      failwith (name ^ " differs from upstream: " ^ where)
  in
  equal "name" name parser.Mode.Parser.name;
  equal "merge_tokens" true parser.merge_tokens;
  let data = Option.value ~default:[] parser.language_data in
  let comments =
    match (line, block) with
    | None, None -> None
    | _ ->
        let block =
          Option.map (fun (open_, close) -> { Mode.open_; close }) block
        in
        Some { Mode.line; block }
  in
  equal "comment tokens" comments (find Mode.comment_tokens data);
  equal "close brackets" brackets (find Mode.close_brackets data);
  equal "autocomplete" autocomplete (find Mode.autocomplete data);
  equal "electric input" None (find Mode.electric_input data);
  (match (indent_on_input, find Mode.indent_on_input data) with
  | [], None -> ()
  | (_ :: _ as samples), Some matches ->
      List.iter
        (fun (line, expected) ->
          equal "indent on input" expected (matches line))
        samples
  | _ -> failwith (name ^ " differs from upstream: indent-on-input metadata"));
  let probes = List.map text indent_probes in
  List.iteri
    (fun case lines ->
      let state = parser.start_state 2 in
      List.iteri
        (fun index (line, expected, indent_expected) ->
          let where = Printf.sprintf "case %d line %d" (case + 1) (index + 1) in
          let check label state =
            let actual = snapshots parser state line in
            if expected <> actual then
              failwith
                (Printf.sprintf "%s %s (%s): expected %S, got %S" name where
                   label expected actual);
            List.iter2
              (fun probe indent ->
                equal
                  (where ^ " " ^ label ^ " indent")
                  indent
                  (parser.indent state probe ~unit_width:2))
              (if probes = [] then [ Mode.Text.empty ] else probes)
              indent_expected
          in
          check "copied state" (parser.copy_state state);
          check "original state" state)
        lines)
    cases
