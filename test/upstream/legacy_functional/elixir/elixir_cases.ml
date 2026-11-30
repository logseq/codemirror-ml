open Codemirror_ml_legacy_modes
module Stream = Mode.Stream
module Text = Mode.Text

let () =
  let mode = Elixir.elixir in
  let state = mode.start_state 2 in
  let check line expected =
    let text = Mode.text line in
    let stream = Stream.create ~tab_size:4 ~indent_unit:2 text in
    let rec scan acc =
      if Stream.eol stream then List.rev acc
      else
        let from = Stream.pos stream in
        Stream.set_start stream from;
        let style = mode.token stream state in
        let to_ = Stream.pos stream in
        if to_ <= from then failwith "Elixir tokenizer did not advance";
        let acc =
          match (style, acc) with
          | Some tag, (start, stop, previous) :: tail
            when previous = tag && stop = from ->
              (start, to_, tag) :: tail
          | Some tag, _ -> (from, to_, tag) :: acc
          | None, _ -> acc
        in
        scan acc
    in
    let actual =
      scan []
      |> List.map (fun (from, to_, tag) ->
             (from, Result.get_ok (Text.to_utf8 (Text.sub text from (to_ - from))), tag))
    in
    if actual <> expected then (
      List.iter (fun (from, value, tag) -> Printf.eprintf "%d %S %s\n" from value tag)
        actual;
      failwith ("Unexpected Elixir highlighting for " ^ line))
  in
  check "defmodule Demo do"
    [(0, "defmodule", "definitionKeyword"); (10, "Demo", "typeName"); (15, "do", "controlKeyword")];
  check "  @doc \"\"\""
    [(2, "@doc", "attributeName"); (7, "\"\"\"", "string")];
  check {|  🚀 #{if true do %{state: :"o#{2}k"} else :back end}|}
    [
      (0, "  🚀 ", "string");
      (5, "#{", "punctuation");
      (7, "if", "controlKeyword");
      (10, "true", "atom");
      (15, "do", "controlKeyword");
      (18, "%", "operator");
      (19, "{", "brace");
      (20, "state:", "atom");
      (27, {|:"o|}, "atom");
      (30, "#{", "punctuation");
      (32, "2", "number");
      (33, "}", "punctuation");
      (34, {|k"|}, "atom");
      (36, "}", "brace");
      (38, "else", "controlKeyword");
      (43, ":back", "atom");
      (49, "end", "controlKeyword");
      (52, "}", "punctuation");
    ];
  check {|  \#{literal}|} [(0, {|  \#{literal}|}, "string")];
  check {|  """|} [(0, {|  """|}, "string")];
  check "  def n, do: 0xfeed + 1_000.5e-2 |> foo() # end"
    [
      (2, "def", "definitionKeyword");
      (7, ",", "separator");
      (9, "do:", "atom");
      (13, "0xfeed", "number");
      (20, "+", "operator");
      (22, "1_000.5e-2", "number");
      (33, "|>", "operator");
      (39, "()", "paren");
      (42, "# end", "lineComment");
    ];
  check {|  ~r(a#{3})i ~S"|}
    [
      (2, "~r(a", "regexp");
      (6, "#{", "punctuation");
      (8, "3", "number");
      (9, "}", "punctuation");
      (10, ")i", "regexp");
      (13, {|~S"|}, "string");
    ];
  check {|#{raw}" end|} [(0, {|#{raw}"|}, "string"); (8, "end", "controlKeyword")]
