open Codemirror_ml_legacy_modes
module Editor = Codemirror_ml_state.Editor_state
module Key = Codemirror_ml_state.Typed_key
module Stream = Mode.Stream
module Fixtures = Xquery_fixtures

let parser = Xquery.x_query

let text = function
  | Fixtures.Text source -> Mode.text source
  | Fixtures.Code_units units -> (
      match Mode.Text.of_code_units (Array.of_list units) with
      | Ok source -> source
      | Error _ -> failwith "invalid UTF-16 oracle fixture")

let show_tokens tokens =
  let show (stop, style) =
    Printf.sprintf "%d:%s" stop (Option.value ~default:"-" style)
  in
  String.concat " " (List.map show tokens)

let check_line state label (input, indent, expected) =
  let input = text input in
  if parser.indent state input ~unit_width:2 <> indent then
    failwith (label ^ ": indentation differs from upstream");
  if Mode.Text.length input = 0 then parser.blank_line state 4;
  let stream = Stream.create ~tab_size:4 ~indent_unit:2 input in
  let rec collect tokens =
    if Stream.eol stream then List.rev tokens
    else
      let start = Stream.pos stream in
      Stream.set_start stream start;
      let style = parser.token stream state in
      let stop = Stream.pos stream in
      if stop <= start then failwith (label ^ ": tokenizer did not advance");
      collect ((stop, style) :: tokens)
  in
  let actual = collect [] in
  if actual <> expected then
    failwith
      (Printf.sprintf "%s: expected [%s], got [%s]" label (show_tokens expected)
         (show_tokens actual))

let check_lines label state =
  List.iteri (fun line ->
      check_line state (Printf.sprintf "%s, line %d" label (line + 1)))

let check_metadata () =
  if
    parser.name <> Fixtures.name || parser.merge_tokens <> Fixtures.merge_tokens
  then failwith "XQuery name or default token merging differs from upstream";
  match parser.language_data with
  | Some [ Editor.Language_data.Value (key, comments) ] -> (
      match Key.equal key Mode.comment_tokens with
      | Some Key.Refl ->
          let open_, close = Fixtures.block_comment in
          if comments <> { Mode.line = None; block = Some { open_; close } }
          then failwith "XQuery comment tokens differ from upstream"
      | None -> failwith "XQuery comment token key differs from upstream")
  | _ -> failwith "XQuery language data differs from upstream"

let () =
  check_metadata ();
  List.iter
    (fun (label, lines) -> check_lines label (parser.start_state 2) lines)
    Fixtures.cases;
  List.iter
    (fun (label, prefix, original, copied) ->
      let state = parser.start_state 2 in
      check_lines (label ^ " prefix") state prefix;
      let snapshot = parser.copy_state state in
      check_lines (label ^ " original") state original;
      check_lines (label ^ " copy") snapshot copied)
    Fixtures.forks;
  (* The upstream scanner loops on EOF in this particular unfinished EQName. *)
  check_lines "unterminated quoted variable" (parser.start_state 2)
    [
      (Fixtures.Text "$\"unclosed", None, [ (10, Some "variable") ]);
      (Fixtures.Text "return", None, [ (6, Some "keyword") ]);
    ]
