(* Source-derived cursor cases for CodeMirror regexp.ts at
   d1153bef3f36e9576108f928f0bc3251ff7ba4c9. *)

open Codemirror_ml_search
open Search_text

let span from to_ = { from; to_ }
let ascii text = of_code_units (Array.init (String.length text) (fun i -> Char.code text.[i]))

let expect name expected actual =
  if expected <> actual then failwith name

let assert_text name expected actual =
  if not (equal expected actual) then failwith name

let result from to_ =
  Some { Regexp_cursor.full_match = span from to_; captures = [||]; named_groups = [] }

let cursor ~pattern ?(from = 0) ?to_ ?(test = fun _ -> true) doc exec =
  let module Cursor =
    Regexp_cursor.Make (struct
      type compiled = unit
      type subject = Search_text.t
      type error = unit

      let compile ~pattern:_ ~ignore_case:_ = Ok ()
      let prepare = Fun.id
      let exec () subject ~from = exec subject from
    end)
  in
  let to_ = Option.value to_ ~default:(length doc) in
  let backend = Cursor.backend () in
  match backend.open_cursor ~pattern:(ascii pattern) ~ignore_case:false ~test ~from ~to_ doc with
  | Ok next -> next
  | Error () -> failwith "test pattern rejected"

let range_and_captures () =
  let group_name = ascii "letter" in
  let next =
    cursor ~pattern:"(?<letter>a)b" ~from:5 ~to_:8 (ascii "abc\nababc\nabc")
      (fun subject offset ->
        assert_text "right-clipped subject retains left context" (ascii "abab") subject;
        if offset = 1 then
          Some { Regexp_cursor.full_match = span 2 4; captures = [| Some (span 2 3); None |];
                 named_groups = [ group_name, Some (span 2 3) ] }
        else None)
  in
  let found = Option.get (next ()) in
  expect "absolute full range" (span 6 8) found.span;
  expect "absolute subject offset" 4 found.input_offset;
  assert_text "group zero" (ascii "ab") found.matched;
  let capture = Option.get found.captures.(0) in
  expect "absolute capture range" (Some (span 6 7)) capture.span;
  assert_text "group one" (ascii "a") capture.text;
  expect "unmatched group remains absent" None found.captures.(1);
  let key, named = List.hd found.named_captures in
  assert_text "named group key" group_name key;
  expect "named group absolute range" capture.span (Option.get named).span;
  expect "right bound stops cursor" None (next ())

let zero_width_line_progress () =
  let run test =
    let next =
      cursor ~pattern:"x|$" ~test (ascii "x\ny")
        (fun subject offset ->
          if equal subject (ascii "x") then
            if offset = 0 then result 0 1 else if offset = 1 then result 1 1 else None
          else if offset <= 1 then result 1 1 else None)
    in
    Seq.unfold (fun () -> Option.map (fun (found : Search_regexp.t) -> found.span, ()) (next ())) ()
    |> List.of_seq
  in
  expect "zero-width match after an accepted end is skipped" [ span 0 1; span 3 3 ]
    (run (fun _ -> true));
  expect "rejected result advances without updating accepted end" [ span 1 1; span 3 3 ]
    (run (fun found -> found.Search_regexp.span.from <> 0))

let surrogate_progress () =
  let next =
    cursor ~pattern:"x" ~from:1 (of_code_units [| 0xD83E; 0xDDEC; 0xDC00; Char.code 'x' |])
      (fun _ offset ->
        expect "skip consecutive low-surrogate units" 3 offset;
        result 3 4)
  in
  expect "astral units remain in position counts" (span 3 4) (Option.get (next ())).span

let grow_near_chunk_edge () =
  let doc =
    ascii (String.make 5000 'x' ^ "\n" ^ String.make 5000 'x' ^ "\n" ^ String.make 2000 'x')
  in
  let subjects = ref [] in
  let next =
    cursor ~pattern:"x\\sx" doc
      (fun subject offset ->
        expect "retry starts at the same position" 0 offset;
        subjects := length subject :: !subjects;
        if length subject = 5000 then result 4990 5000 else result 4990 5002)
  in
  expect "retry replaces a tentative near-edge match" (span 4990 5002) (Option.get (next ())).span;
  expect "chunk size doubles and aligns to physical line end" [ 5000; 10001 ] (List.rev !subjects)

let multiline_empty_and_right_bound () =
  let offsets = ref [] in
  let next =
    cursor ~pattern:"\\s*" (ascii "aa\nxy")
      (fun _ offset ->
        offsets := offset :: !offsets;
        result offset offset)
  in
  expect "initial zero-width match is retried" (span 1 1) (Option.get (next ())).span;
  expect "empty match retry advances engine offset" [ 0; 1 ] (List.rev !offsets);
  let document = ascii (String.make 5002 'a' ^ " z") in
  let search to_ =
    cursor ~pattern:"\\sz" ~to_ document
      (fun input _ -> if length input = 5004 then result 5002 5004 else None)
  in
  expect "line-aligned chunk may extend past the requested bound" (span 5002 5004)
    (Option.get (search 5001 ())).span;
  expect "chunk at the requested bound is clipped" None (search 5000 ())

let () =
  range_and_captures ();
  zero_width_line_progress ();
  surrogate_progress ();
  grow_near_chunk_edge ();
  multiline_empty_and_right_bound ();
  print_endline "Regexp cursor: 5 source-derived policy groups"
