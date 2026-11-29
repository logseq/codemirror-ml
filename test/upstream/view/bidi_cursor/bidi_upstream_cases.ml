(* From CodeMirror view 6.44.2, test/webtest-bidi.ts (MIT, Marijn Haverbeke
   and contributors). The motion cases exercise the same core functions. The
   isolate cases recreate the mark sweep from the mounted editor fixtures. *)

module State = Codemirror_ml_state
module Bidi = Codemirror_ml_view.Bidi
module Decoration = Codemirror_ml_view.Decoration
module Range = State.Selection_range
module Utf16 = State.Utf16

let line text = State.Text.line (State.Text.of_lines [ Utf16.of_utf8 text ]) 1

let motion direction forward text =
  let line = line text in
  let limit = State.Text.line_length line in
  let spans = Bidi.compute_order line.text direction [] in
  let seen = Hashtbl.create (limit + 1) in
  let rec scan pos =
    let head = Range.head pos and assoc = Range.assoc pos in
    let id = if assoc < 0 then -head else head in
    if Hashtbl.mem seen id then failwith "visited the same cursor twice";
    Hashtbl.add seen id ();
    match Bidi.move_visually line spans direction ~start:pos ~forward with
    | Some (next, _) -> scan next
    | None ->
        if
          (head <> if forward then limit else 0)
          || assoc <> if forward then 1 else -1
        then failwith "cursor did not stop on the outer side of the line";
        if Hashtbl.length seen <> limit + 1 then failwith "cursor count differs"
  in
  scan
    (if forward then Range.cursor ~assoc:(-1) 0 else Range.cursor ~assoc:1 limit)

let extending () =
  let line = line "aé̠őx 😎🙉 👨‍🎤💪🏽👩‍👩‍👧‍👦 🇩🇪🇫🇷" in
  let points = [ 0; 1; 4; 6; 7; 8; 10; 12; 13; 18; 22; 33; 34; 38; 42 ] in
  let order = Bidi.compute_order line.text Bidi.Ltr [] in
  let check from to_ forward =
    let start = Range.cursor ~assoc:0 ~bidi_level:0 from in
    match Bidi.move_visually line order Bidi.Ltr ~start ~forward with
    | Some (cursor, _) when Range.from cursor = to_ -> ()
    | _ ->
        failwith
          (Printf.sprintf "expected grapheme boundary at %d from %d" to_ from)
  in
  let rec scan = function
    | a :: (b :: _ as rest) ->
        check a b true;
        check b a false;
        scan rest
    | _ -> ()
  in
  scan points

let misplaced_non_joiner () =
  let line = line ("ءAB" ^ "\u{200c}" ^ "ء") in
  let spans = Bidi.compute_order line.text Bidi.Rtl [] in
  (* Upstream's loop condition starts with a falsy postfix increment. Running
     its movement directly gives six calls, including the final None. *)
  let rec scan position forward count =
    if count > 6 then
      failwith "cursor failed to leave the line within six calls";
    match Bidi.move_visually line spans Bidi.Rtl ~start:position ~forward with
    | None -> ()
    | Some (next, _) -> scan next forward (count + 1)
  in
  scan (Range.cursor 0) true 1;
  scan (Range.cursor (State.Text.line_length line)) false 1

(* Strip the title's fixed prefix and suffix to keep a single literal copy of
   each registered fixture, including any leading or trailing spaces. *)
let check_motion (direction : Bidi.direction) ~forward title =
  let prefix =
    match direction with Ltr -> "bidi LTR motion " | Rtl -> "bidi RTL motion "
  in
  let suffix = if forward then " forward" else " backward" in
  let start = String.length prefix in
  let length = String.length title - start - String.length suffix in
  motion direction forward (String.sub title start length)

let motion_cases =
  [
    ("bidi LTR motion codemirror forward", check_motion Ltr ~forward:true);
    ("bidi LTR motion codemirror backward", check_motion Ltr ~forward:false);
    ("bidi LTR motion كودالمرآة forward", check_motion Ltr ~forward:true);
    ("bidi LTR motion كودالمرآة backward", check_motion Ltr ~forward:false);
    ("bidi LTR motion codeمرآة forward", check_motion Ltr ~forward:true);
    ("bidi LTR motion codeمرآة backward", check_motion Ltr ~forward:false);
    ("bidi LTR motion الشفرةmirror forward", check_motion Ltr ~forward:true);
    ("bidi LTR motion الشفرةmirror backward", check_motion Ltr ~forward:false);
    ("bidi LTR motion codeمرآةabc forward", check_motion Ltr ~forward:true);
    ("bidi LTR motion codeمرآةabc backward", check_motion Ltr ~forward:false);
    ("bidi LTR motion كود1234المرآة forward", check_motion Ltr ~forward:true);
    ("bidi LTR motion كود1234المرآة backward", check_motion Ltr ~forward:false);
    ("bidi LTR motion كودabcالمرآة forward", check_motion Ltr ~forward:true);
    ("bidi LTR motion كودabcالمرآة backward", check_motion Ltr ~forward:false);
    ("bidi LTR motion كو, forward", check_motion Ltr ~forward:true);
    ("bidi LTR motion كو, backward", check_motion Ltr ~forward:false);
    ("bidi LTR motion code123مرآة157abc forward", check_motion Ltr ~forward:true);
    ( "bidi LTR motion code123مرآة157abc backward",
      check_motion Ltr ~forward:false );
    ("bidi LTR motion   foo   forward", check_motion Ltr ~forward:true);
    ("bidi LTR motion   foo   backward", check_motion Ltr ~forward:false);
    ("bidi LTR motion   مرآة   forward", check_motion Ltr ~forward:true);
    ("bidi LTR motion   مرآة   backward", check_motion Ltr ~forward:false);
    ("bidi LTR motion ab12-34%م forward", check_motion Ltr ~forward:true);
    ("bidi LTR motion ab12-34%م backward", check_motion Ltr ~forward:false);
    ("bidi LTR motion م1234%bc forward", check_motion Ltr ~forward:true);
    ("bidi LTR motion م1234%bc backward", check_motion Ltr ~forward:false);
    ("bidi LTR motion ر12:34ر forward", check_motion Ltr ~forward:true);
    ("bidi LTR motion ر12:34ر backward", check_motion Ltr ~forward:false);
    ( "bidi LTR motion xyאהxyאהxyאהxyאהxyאהxyאהxyאה forward",
      check_motion Ltr ~forward:true );
    ( "bidi LTR motion xyאהxyאהxyאהxyאהxyאהxyאהxyאה backward",
      check_motion Ltr ~forward:false );
    ( "bidi LTR motion ab مرآة10 cde 20مرآة! forward",
      check_motion Ltr ~forward:true );
    ( "bidi LTR motion ab مرآة10 cde 20مرآة! backward",
      check_motion Ltr ~forward:false );
    ("bidi LTR motion (ء)و) forward", check_motion Ltr ~forward:true);
    ("bidi LTR motion (ء)و) backward", check_motion Ltr ~forward:false);
    ("bidi LTR motion (([^ء-ي]|^)و) forward", check_motion Ltr ~forward:true);
    ("bidi LTR motion (([^ء-ي]|^)و) backward", check_motion Ltr ~forward:false);
    ("bidi LTR motion ء(و) forward", check_motion Ltr ~forward:true);
    ("bidi LTR motion ء(و) backward", check_motion Ltr ~forward:false);
    ("bidi LTR motion [foo(barء)] forward", check_motion Ltr ~forward:true);
    ("bidi LTR motion [foo(barء)] backward", check_motion Ltr ~forward:false);
    ("bidi LTR motion handles extending characters", fun _ -> extending ());
    ( "bidi LTR motion handles a misplaced non-joiner without going in a loop",
      fun _ -> misplaced_non_joiner () );
    ("bidi RTL motion codemirror forward", check_motion Rtl ~forward:true);
    ("bidi RTL motion codemirror backward", check_motion Rtl ~forward:false);
    ("bidi RTL motion كودالمرآة forward", check_motion Rtl ~forward:true);
    ("bidi RTL motion كودالمرآة backward", check_motion Rtl ~forward:false);
    ("bidi RTL motion codeمرآة forward", check_motion Rtl ~forward:true);
    ("bidi RTL motion codeمرآة backward", check_motion Rtl ~forward:false);
    ("bidi RTL motion الشفرةmirror forward", check_motion Rtl ~forward:true);
    ("bidi RTL motion الشفرةmirror backward", check_motion Rtl ~forward:false);
    ("bidi RTL motion codeمرآةabc forward", check_motion Rtl ~forward:true);
    ("bidi RTL motion codeمرآةabc backward", check_motion Rtl ~forward:false);
    ("bidi RTL motion كود1234المرآة forward", check_motion Rtl ~forward:true);
    ("bidi RTL motion كود1234المرآة backward", check_motion Rtl ~forward:false);
    ("bidi RTL motion كودabcالمرآة forward", check_motion Rtl ~forward:true);
    ("bidi RTL motion كودabcالمرآة backward", check_motion Rtl ~forward:false);
    ("bidi RTL motion كو, forward", check_motion Rtl ~forward:true);
    ("bidi RTL motion كو, backward", check_motion Rtl ~forward:false);
    ("bidi RTL motion code123مرآة157abc forward", check_motion Rtl ~forward:true);
    ( "bidi RTL motion code123مرآة157abc backward",
      check_motion Rtl ~forward:false );
    ("bidi RTL motion   foo   forward", check_motion Rtl ~forward:true);
    ("bidi RTL motion   foo   backward", check_motion Rtl ~forward:false);
    ("bidi RTL motion   مرآة   forward", check_motion Rtl ~forward:true);
    ("bidi RTL motion   مرآة   backward", check_motion Rtl ~forward:false);
    ("bidi RTL motion ab12-34%م forward", check_motion Rtl ~forward:true);
    ("bidi RTL motion ab12-34%م backward", check_motion Rtl ~forward:false);
    ("bidi RTL motion م1234%bc forward", check_motion Rtl ~forward:true);
    ("bidi RTL motion م1234%bc backward", check_motion Rtl ~forward:false);
    ("bidi RTL motion ر12:34ر forward", check_motion Rtl ~forward:true);
    ("bidi RTL motion ر12:34ر backward", check_motion Rtl ~forward:false);
    ( "bidi RTL motion xyאהxyאהxyאהxyאהxyאהxyאהxyאה forward",
      check_motion Rtl ~forward:true );
    ( "bidi RTL motion xyאהxyאהxyאהxyאהxyאהxyאהxyאה backward",
      check_motion Rtl ~forward:false );
    ( "bidi RTL motion ab مرآة10 cde 20مرآة! forward",
      check_motion Rtl ~forward:true );
    ( "bidi RTL motion ab مرآة10 cde 20مرآة! backward",
      check_motion Rtl ~forward:false );
    ("bidi RTL motion (ء)و) forward", check_motion Rtl ~forward:true);
    ("bidi RTL motion (ء)و) backward", check_motion Rtl ~forward:false);
    ("bidi RTL motion (([^ء-ي]|^)و) forward", check_motion Rtl ~forward:true);
    ("bidi RTL motion (([^ء-ي]|^)و) backward", check_motion Rtl ~forward:false);
    ("bidi RTL motion ء(و) forward", check_motion Rtl ~forward:true);
    ("bidi RTL motion ء(و) backward", check_motion Rtl ~forward:false);
    ("bidi RTL motion [foo(barء)] forward", check_motion Rtl ~forward:true);
    ("bidi RTL motion [foo(barء)] backward", check_motion Rtl ~forward:false);
    ("bidi RTL motion handles extending characters", fun _ -> extending ());
    ( "bidi RTL motion handles a misplaced non-joiner without going in a loop",
      fun _ -> misplaced_non_joiner () );
  ]

let class_of_mark mark =
  match Decoration.bidi_isolate mark with
  | Some Ltr -> Bidi.Explicit Ltr
  | Some Rtl -> Bidi.Explicit Rtl
  | Some Auto | None -> Bidi.Auto

let marks ranges =
  let range (dir, from, to_) =
    let mark = Decoration.mark ~bidi_isolate:dir () in
    let value =
      State.Range_value.create
        ~start_side:(Decoration.start_side mark)
        ~end_side:(Decoration.end_side mark) mark
    in
    State.Range.create ~from ~to_ value
  in
  State.Range_set.of_ranges ~sort:true (List.map range ranges)

let isolates name text direction marks_by_source expected =
  let line = line text in
  let sets = List.map marks marks_by_source in
  let iter emit =
    ignore
      (State.Range_set.spans sets ~from:line.from ~to_:line.to_
         {
           span =
             (fun from to_ active open_count ->
               emit ~from ~to_
                 (List.map
                    (fun v -> class_of_mark (State.Range_value.payload v))
                    active)
                 ~open_count);
           point = (fun _ _ _ _ _ _ -> ());
         })
  in
  let isolates = Bidi.isolates_of_spans line ~iter in
  let got =
    Bidi.compute_order line.text direction isolates
    |> Array.to_list
    |> List.map (fun (span : Bidi.span) ->
        Printf.sprintf "%d-%d:%d" span.from span.to_ span.level)
    |> String.concat " "
  in
  if expected <> got then
    failwith (Printf.sprintf "%s: expected %s, got %s" name expected got)

let isolate_cases :
    (string
    * string
    * Bidi.direction
    * (Decoration.bidi_isolate * int * int) list list
    * string)
    list =
  [
    ( "properly handles isolates in RTL",
      "אחת -hello- שתיים",
      Rtl,
      [ [ (Ltr, 4, 11) ] ],
      "0-4:1 4-11:2 11-17:1" );
    ( "properly handles isolates in LTR",
      "one -שלום- two",
      Ltr,
      [ [ (Rtl, 4, 10) ] ],
      "0-4:0 4-10:1 10-14:0" );
    ( "properly handles isolates in RTL text in LTR context",
      "אחת -hello- שתיים",
      Ltr,
      [ [ (Ltr, 4, 11) ] ],
      "11-17:1 4-11:2 0-4:1" );
    ( "handles LTR isolates in nested numerals",
      "كود12ab34المرآة",
      Rtl,
      [ [ (Ltr, 5, 7) ] ],
      "0-3:1 3-5:2 5-7:2 7-9:2 9-15:1" );
    ( "handles RTL isolates in nested numerals",
      "كود12مر34المرآة",
      Rtl,
      [ [ (Rtl, 5, 7) ] ],
      "0-3:1 3-5:2 5-7:1 7-9:2 9-15:1" );
    ( "works for multiple isolates",
      "one -שלום- two .אחת. three",
      Ltr,
      [ [ (Rtl, 4, 10); (Rtl, 15, 20) ] ],
      "0-4:0 4-10:1 10-15:0 15-20:1 20-26:0" );
    ( "handles multiple isolates in a row",
      "one -שלום- two",
      Ltr,
      [ [ (Rtl, 4, 7); (Rtl, 7, 10) ] ],
      "0-4:0 4-7:1 7-10:1 10-14:0" );
    ( "supports nested isolates",
      "one -אחת .two. שתיים- three",
      Ltr,
      [ [ (Ltr, 9, 14) ]; [ (Rtl, 4, 21) ] ],
      "0-4:0 14-21:1 9-14:2 4-9:1 21-27:0" );
    ( "includes isolates at the end of spans in the base direction",
      "oneאחת -",
      Ltr,
      [ [ (Ltr, 6, 7); (Ltr, 7, 8) ] ],
      "0-3:0 3-6:1 6-7:0 7-8:0" );
    ( "normalizes neutrals between isolates",
      "שלa-bום",
      Ltr,
      [ [ (Ltr, 2, 3); (Ltr, 4, 5) ] ],
      "5-7:1 4-5:2 3-4:1 2-3:2 0-2:1" );
    ( "matches brackets across isolates",
      "one(אחת)שתיים",
      Ltr,
      [ [ (Rtl, 4, 5) ] ],
      "0-4:0 4-5:1 5-7:1 7-8:0 8-13:1" );
    ( "resolves auto isolates as a whole",
      " abc,אחת.",
      Ltr,
      [ [ (Ltr, 1, 4) ]; [ (Auto, 0, 9) ] ],
      "4-9:1 1-4:2 0-1:1" );
  ]

let test name f = try f () with Failure error -> failwith (name ^ ": " ^ error)

let run () =
  List.iter
    (fun (title, check) -> test title (fun () -> check title))
    motion_cases;
  List.iter
    (fun (name, text, direction, marks, expected) ->
      isolates name text direction marks expected)
    isolate_cases;
  Printf.printf "bidi: 84 motion cases and 12 isolate assertions passed\n%!"
