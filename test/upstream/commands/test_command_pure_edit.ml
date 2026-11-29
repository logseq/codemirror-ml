(* Direct fixtures from CodeMirror @codemirror/commands 6.11.2,
   2d2511920a7201ba65e3a9d86e5bd941aef8dc25, test/test-commands.ts
   (MIT, see LICENSE). The numeric fixture ID is the upstream source line. *)

open Codemirror_ml_commands.Command_pure_edit

let cursor pos = { anchor = pos; head = pos; assoc = Neutral }
let span from to_ = { from; to_ }
let bounds r = span (min r.anchor r.head) (max r.anchor r.head)

module Fixture_text = struct
  type t = int array

  let length = Array.length
  let code_unit = Array.get
  let of_code_units units = units
  let empty = [||]
  let line_break = [| 10 |]
  let slice doc { from; to_ } = Array.sub doc from (to_ - from)
  let concat = Array.concat
  let ascii text = Array.init (String.length text) (fun i -> Char.code text.[i])

  let lines doc =
    let number = ref 1 and from = ref 0 and acc = ref [] in
    let append to_ =
      acc := { number = !number; line_span = span !from to_ } :: !acc;
      incr number;
      from := to_ + 1
    in
    Array.iteri (fun i code -> if code = 10 then append i) doc;
    append (length doc);
    List.rev !acc

  let line_count doc = List.length (lines doc)
  let line doc number = List.nth (lines doc) (number - 1)
  let line_at doc pos = List.find (fun line -> pos <= line.line_span.to_) (lines doc)
end

module Edit = Make (Fixture_text)

let indentation unit =
  match Edit.indentation ~tab_size:4 ~unit:(Fixture_text.ascii unit) with
  | Ok config -> config
  | Error _ -> failwith "invalid fixture indent unit"

let parse marked =
  let text = Buffer.create (String.length marked) in
  let ranges = ref [] and opened = ref None in
  String.iter
    (fun ch ->
      match ch with
      | '|' -> ranges := cursor (Buffer.length text) :: !ranges
      | '<' -> opened := Some (Buffer.length text)
      | '>' ->
          let anchor = Option.get !opened in
          ranges := { anchor; head = Buffer.length text; assoc = Before } :: !ranges;
          opened := None
      | _ -> Buffer.add_char text ch)
    marked;
  let ranges = match List.rev !ranges with [] -> [ cursor 0 ] | ranges -> ranges in
  (Fixture_text.ascii (Buffer.contents text), ranges)

let append_ascii buffer units from to_ =
  for pos = from to to_ - 1 do
    Buffer.add_char buffer (Char.chr units.(pos))
  done

let render doc ranges =
  let buffer = Buffer.create (Array.length doc) in
  let pos = ref 0 in
  List.iter
    (fun range ->
      let { from; to_ } = bounds range in
      append_ascii buffer doc !pos from;
      if from = to_ then Buffer.add_char buffer '|'
      else (
        Buffer.add_char buffer '<';
        append_ascii buffer doc from to_;
        Buffer.add_char buffer '>');
      pos := to_)
    ranges;
  append_ascii buffer doc !pos (Array.length doc);
  Buffer.contents buffer

let compare_changes a b =
  let by_start = Int.compare a.span.from b.span.from in
  if by_start <> 0 then by_start else Int.compare a.span.to_ b.span.to_

let apply doc changes =
  let before = ref 0 in
  let fragments =
    List.concat_map
      (fun edit ->
        if edit.span.from < !before then failwith "overlapping fixture changes";
        let prefix = Fixture_text.slice doc (span !before edit.span.from) in
        before := edit.span.to_;
        [ prefix; edit.insert ])
      (List.stable_sort compare_changes changes)
  in
  Array.concat (fragments @ [ Fixture_text.slice doc (span !before (Array.length doc)) ])

let map_pos changes assoc pos =
  let rec loop delta = function
    | [] -> delta + pos
    | edit :: rest ->
        let len = Array.length edit.insert in
        let { from; to_ } = edit.span in
        if pos < from then pos + delta
        else if pos < to_ || (pos = to_ && from = to_ && assoc = Before) then
          from + delta + (if pos = from || assoc = Before then 0 else len)
        else loop (delta + len - (to_ - from)) rest
  in
  loop 0 changes

let map_range changes range =
  let { from; to_ } = bounds range in
  if from = to_ then
    let pos = map_pos changes Before from in
    { range with anchor = pos; head = pos }
  else
    let left = map_pos changes After from and right = map_pos changes Before to_ in
    if range.anchor < range.head then { range with anchor = left; head = right }
    else { range with anchor = right; head = left }

(* The direct fixtures in this file generate independent range edits. In the
   editor, EditorState.changeByRange composes those edits and handles overlaps. *)
let apply_range_edits doc ranges edits =
  let indexed = List.mapi (fun index edit -> (index, edit)) edits in
  let selection =
    List.map2
      (fun original (index, edit) ->
        let others =
          List.concat_map
            (fun (other, entry) -> if other = index then [] else entry.changes)
            indexed
          |> List.stable_sort compare_changes
          |> List.map (fun change ->
                 let from = map_pos edit.changes After change.span.from in
                 let to_ = map_pos edit.changes Before change.span.to_ in
                 let to_ = if change.span.from = change.span.to_ then from else to_ in
                 { change with span = span from to_ })
        in
        map_range others (Option.value ~default:original edit.selection))
      ranges indexed
  in
  (apply doc (List.concat_map (fun edit -> edit.changes) edits), selection)

let ascii_group_services doc =
  {
    cluster_break = (fun ~line:_ ~pos -> function Forward -> pos + 1 | Backward -> pos - 1);
    categorize =
      (fun ~at:_ cluster ->
        match Char.chr doc.(cluster.from) with
        | ' ' | '\t' -> Space
        | 'a' .. 'z' | 'A' .. 'Z' | '0' .. '9' | '_' -> Word
        | _ -> Other);
    skip_atomic = (fun ~pos _ -> pos);
  }

type command =
  | Indent_more | Indent_less | Keep_indent | Newline_and_indent | Trailing_whitespace
  | Delete_forward | Delete_backward | Move_up | Move_down

let run command tab_unit doc ranges =
  let config = indentation (if tab_unit then "\t" else "  ") in
  let per_range plan = apply_range_edits doc ranges (List.map plan ranges) in
  let doc, selection =
    match command with
    | Indent_more -> apply_range_edits doc ranges (Edit.indent_more config doc ranges)
    | Indent_less -> apply_range_edits doc ranges (Edit.indent_less config doc ranges)
    | Keep_indent -> per_range (Edit.insert_newline_keep_indent doc)
    | Newline_and_indent ->
        per_range
          (Edit.newline_and_indent config ~at_line_end:false ~matching_brackets:(fun ~pos:_ -> None)
             ~indent_at_break:(fun _ -> None) doc)
    | Trailing_whitespace -> (apply doc (Edit.delete_trailing_whitespace doc), [])
    | Delete_forward | Delete_backward ->
        let direction = if command = Delete_forward then Forward else Backward in
        per_range (fun range -> fst (Edit.delete_group (ascii_group_services doc) direction doc range))
    | Move_up | Move_down ->
        let direction = if command = Move_down then Forward else Backward in
        match Edit.move_lines direction doc ranges with
        | None -> (doc, ranges)
        | Some plan -> (apply doc plan.move_changes, plan.selection_candidates)
  in
  render doc selection

let direct_cases =
  [
    (20, Indent_more, false, "adds indentation",
     "one\ntwo|\nthree", "one\n  two|\nthree");
    (23, Indent_more, false, "indents all lines in a range",
     "one\n<two\nthree>", "one\n  <two\n  three>");
    (26, Indent_more, false, "doesn't double-indent a given line",
     "on|e|\n<two\nth><ree\nfour>", "  on|e|\n  <two\n  th><ree\n  four>");
    (29, Indent_more, false, "ignores lines if a range selection ends directly at their start",
     "on<e\ntwo\n>three", "  on<e\n  two\n>three");
    (36, Indent_less, false, "removes indentation",
     "one\n  two|\nthree", "one\ntwo|\nthree");
    (39, Indent_less, false, "removes one unit of indentation",
     "one\n    two|\n     three|", "one\n  two|\n   three|");
    (42, Indent_less, false, "dedents all lines in a range",
     "one\n  <two\n  three>", "one\n<two\nthree>");
    (45, Indent_less, false, "takes tabs into account",
     "   \tone|\n  \ttwo|", "  one|\n  two|");
    (48, Indent_less, false, "can split tabs",
     "\tone|", "  one|");
    (75, Keep_indent, false, "keeps indentation",
     "  one|", "  one\n  |");
    (78, Keep_indent, false, "keeps zero indentation",
     "one|two", "one\n|two");
    (81, Keep_indent, false, "deletes the selection",
     "if x:\n  one<two\n  three>four", "if x:\n  one\n  |four");
    (121, Newline_and_indent, false, "doesn't indent when previous line lacks indentation",
     "foo|", "foo\n|");
    (124, Newline_and_indent, false, "indents when previous line uses two space indentation",
     "  foo|", "  foo\n  |");
    (127, Newline_and_indent, false, "indents when previous line uses four space indentation",
     "    foo|", "    foo\n    |");
    (130, Newline_and_indent, true, "indents when previous line uses tab indentation",
     "\tfoo|", "\tfoo\n\t|");
    (133, Newline_and_indent, true, "indents when previous line uses tab indentation and short alignment",
     "\t  foo|", "\t  foo\n\t  |");
    (142, Trailing_whitespace, false, "deletes trailing whitespace",
     "foo   ", "foo");
    (145, Trailing_whitespace, false, "checks multiple lines",
     "one\ntwo \nthree   \n   ", "one\ntwo\nthree\n");
    (148, Trailing_whitespace, false, "can handle empty lines",
     "one  \n\ntwo ", "one\n\ntwo");
    (157, Delete_forward, false, "deletes a word",
     "one |two three", "one | three");
    (160, Delete_forward, false, "deletes a word with leading space",
     "one| two three", "one| three");
    (163, Delete_forward, false, "deletes a group of punctuation",
     "one|...two", "one|two");
    (166, Delete_forward, false, "deletes a group of space",
     "one|  \ttwo", "one|two");
    (169, Delete_forward, false, "deletes a newline",
     "one|\ntwo", "one|two");
    (172, Delete_forward, false, "stops deleting at a newline",
     "one| \n two", "one|\n two");
    (175, Delete_forward, false, "stops deleting after a newline",
     "one|\n two", "one| two");
    (178, Delete_forward, false, "deletes up to the end of the doc",
     "one|two", "one|");
    (181, Delete_forward, false, "does nothing at the end of the doc",
     "one|", "one|");
    (190, Delete_backward, false, "deletes a word",
     "one two| three", "one | three");
    (193, Delete_backward, false, "deletes a word with trailing space",
     "one two |three", "one |three");
    (196, Delete_backward, false, "deletes a group of punctuation",
     "one...|two", "one|two");
    (199, Delete_backward, false, "deletes a group of space",
     "one \t |two", "one|two");
    (202, Delete_backward, false, "deletes a newline",
     "one\n|two", "one|two");
    (205, Delete_backward, false, "stops deleting at a newline",
     "one \n |two", "one \n|two");
    (208, Delete_backward, false, "stops deleting after a newline",
     "one \n|two", "one |two");
    (211, Delete_backward, false, "deletes up to the start of the doc",
     "one|two", "|two");
    (220, Move_up, false, "can move a line up",
     "one\ntwo|\nthree", "two|\none\nthree");
    (223, Move_up, false, "preserves multiple cursors on a single line",
     "one\nt|w|o|\n", "t|w|o|\none\n");
    (226, Move_up, false, "moves selected blocks as one",
     "one\ntwo\nthr<ee\nfour\nfive>\n", "one\nthr<ee\nfour\nfive>\ntwo\n");
    (229, Move_up, false, "moves blocks made of multiple ranges as one",
     "one\n<two\nth>ree\nfo|u<r\nfive>\n", "<two\nth>ree\nfo|u<r\nfive>\none\n");
    (232, Move_up, false, "does not include a trailing line after a range",
     "one\n<two\nthree\n>four", "<two\nthree\n>one\nfour");
    (241, Move_down, false, "can move a line own",
     "one\ntwo|\nthree", "one\nthree\ntwo|");
    (244, Move_down, false, "preserves multiple cursors on a single line",
     "one\nt|w|o|\nthree", "one\nthree\nt|w|o|");
    (247, Move_down, false, "moves selected blocks as one",
     "one\ntwo\nthr<ee\nfour\nfive>\nsix", "one\ntwo\nsix\nthr<ee\nfour\nfive>");
    (250, Move_down, false, "moves blocks made of multiple ranges as one",
     "one\n<two\nth>ree\nfo|u<r\nfive>\nsix\n", "one\nsix\n<two\nth>ree\nfo|u<r\nfive>\n");
    (253, Move_down, false, "does not include a trailing line after a range",
     "one\n<two\nthree\n>four\n", "one\nfour\n<two\nthree\n>");
    (256, Move_down, false, "clips the selection when moving to the end of the doc",
     "one\n<two\nthree\n>four", "one\nfour\n<two\nthree>");
  ]

let check label condition = if not condition then failwith label

let supplemental () =
  let doc = [| 0xD83D; 0xDE00; 0x2003; 10; 0xD800; 32 |] in
  let trims = Edit.delete_trailing_whitespace doc in
  check "whitespace spans use UTF-16 positions"
    (List.map (fun edit -> edit.span) trims = [ span 2 3; span 5 6 ]);
  check "whitespace deletion preserves surrogate pairs and lone surrogates"
    (apply doc trims = [| 0xD83D; 0xDE00; 10; 0xD800 |]);
  let services =
    { cluster_break = (fun ~line:_ ~pos _ -> if pos = 0 then 2 else pos + 1);
      categorize = (fun ~at cluster ->
          check "category uses the originating caret" (at = 0);
          if cluster.from = 2 then Space else Other);
      skip_atomic = (fun ~pos _ -> pos) }
  in
  let edit, direction = Edit.delete_group services Forward doc (cursor 0) in
  check "group deletion can use a two-unit cluster"
    (direction = Some Forward && List.map (fun change -> change.span) edit.changes = [ span 0 2 ]);
  let doc, ranges = parse "<{\n{\n}\n}>" in
  let indent_from_previous ~line ~previous =
    match line.number with
    | 1 -> Some 0
    | 2 -> Some 2
    | 3 -> Option.map (fun columns -> columns - 2) (previous ~line_start:2)
    | _ -> Some 0
  in
  check "auto-indent exposes previous updates and maps selected endpoints"
    (let edits = Edit.indent_selection (indentation "  ") indent_from_previous doc ranges in
     let doc, ranges = apply_range_edits doc ranges edits in
     render doc ranges = "<{\n  {\n}\n}>");
  let doc, ranges = parse "foo( | )" in
  let edit =
    Edit.newline_and_indent (indentation "  ") ~at_line_end:false
      ~matching_brackets:(fun ~pos -> if pos = 5 then Some (span 4 6) else None)
      ~indent_at_break:(fun request -> if request = { pos = 5; double = true } then Some 2 else None)
      doc (List.hd ranges)
  in
  let doc, ranges = apply_range_edits doc ranges [ edit ] in
  check "language-provided bracket gap triggers a simulated double break"
    (render doc ranges = "foo(\n  |\n)")

let () =
  List.iter
    (fun (line, command, tab_unit, label, input, expected) ->
      let doc, ranges = parse input in
      let actual = run command tab_unit doc ranges in
      if actual <> expected then
        failwith
          (Printf.sprintf "test-commands.ts:%d %s\nexpected %S\nactual   %S" line label expected actual))
    direct_cases;
  supplemental ();
  Printf.printf "%d direct upstream command fixtures and supplemental contracts passed\n"
    (List.length direct_cases)
