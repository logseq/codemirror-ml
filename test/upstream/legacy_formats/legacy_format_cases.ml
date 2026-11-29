module Legacy = Codemirror_ml_legacy_modes
module Mode = Legacy.Mode
module Stream = Mode.Stream
module Key = Codemirror_ml_state.Typed_key
module Data = Codemirror_ml_state.Editor_state.Language_data

let check case label expected actual =
  if actual <> expected then failwith (case ^ ": " ^ label)

let show_token (start, stop, style) =
  Printf.sprintf "%d-%d:%s" start stop
    (match style with None -> "_" | Some style -> style)

let tokenize_line (parser : _ Mode.t) state line =
  let stream = Stream.create ~tab_size:4 ~indent_unit:2 line in
  if Stream.eol stream then parser.blank_line state 2;
  let rec loop retries tokens =
    if Stream.eol stream then List.rev tokens
    else if retries = 10 then
      failwith (parser.name ^ ": tokenizer made no progress")
    else
      let start = Stream.pos stream in
      Stream.set_start stream start;
      let style = parser.token stream state in
      let stop = Stream.pos stream in
      if stop > start then loop 0 ((start, stop, style) :: tokens)
      else loop (retries + 1) tokens
  in
  loop 0 [] |> List.map show_token |> String.concat " "

let run_lines parser state label lines =
  List.iteri
    (fun i (line, expected) ->
      let actual = tokenize_line parser state line in
      if actual <> expected then
        failwith
          (Printf.sprintf "%s line %d: expected [%s], got [%s]" label (i + 1)
             expected actual))
    lines

let rec find_data : type a. a Key.t -> Data.value list -> a option =
 fun key -> function
  | [] -> None
  | Data.Value (candidate, value) :: rest -> (
      match Key.equal key candidate with
      | Some Key.Refl -> Some value
      | None -> find_data key rest)

let run parser fixture =
  let open Fixtures in
  let { name; prefix; main; fork; line_comment; autocomplete } = fixture in
  check name "mode name" name parser.Mode.Parser.name;
  check name "default token merging" true parser.merge_tokens;
  check name "language data presence"
    (Option.is_some line_comment || Option.is_some autocomplete)
    (Option.is_some parser.language_data);
  let data = Option.value ~default:[] parser.language_data in
  check name "no electric input" None (find_data Mode.electric_input data);
  check name "no indentation trigger" None (find_data Mode.indent_on_input data);
  check name "language data field count"
    (Option.fold ~none:0 ~some:(fun _ -> 1) line_comment
    + Option.fold ~none:0 ~some:(fun _ -> 1) autocomplete)
    (List.length data);
  check name "comment tokens"
    (Option.map
       (fun line -> { Mode.line = Some line; block = None })
       line_comment)
    (find_data Mode.comment_tokens data);
  check name "completion order" autocomplete (find_data Mode.autocomplete data);
  let state = parser.start_state 2 in
  run_lines parser state (name ^ " prefix") prefix;
  let copy = parser.copy_state state in
  run_lines parser state (name ^ " main") main;
  run_lines parser copy (name ^ " fork") fork;
  check name "no indent callback" None
    (parser.indent state (Mode.text "  example") ~unit_width:2)

let () =
  List.iter (run Legacy.Diff.diff) Fixtures.diff;
  List.iter (run Legacy.Asciiarmor.ascii_armor) Fixtures.asciiarmor;
  List.iter (run Legacy.Properties.properties) Fixtures.properties;
  List.iter (run Legacy.Protobuf.protobuf) Fixtures.protobuf;
  List.iter (run Legacy.Toml.toml) Fixtures.toml;
  List.iter (run Legacy.Yaml.yaml) Fixtures.yaml;
  List.iter (run Legacy.Http.http) Fixtures.http;
  List.iter (run Legacy.Mbox.mbox) Fixtures.mbox;
  let toml = Legacy.Toml.toml in
  run_lines toml (toml.start_state 2) "TOML line separator recovery"
    [
      (Mode.text "a=\"\u{2028}", "0-1:property 1-2:_ 2-4:string");
      (Mode.text "end\"", "0-4:string");
    ]
