(* Adapted from @codemirror/state 6.7.6, test/test-text.ts, at upstream commit
   651084c8a322b3a19b2bb3e00eee7d4a61d641af.

   MIT License

   Copyright (C) 2018-2021 by Marijn Haverbeke <marijn@haverbeke.berlin> and others

   Permission is hereby granted, free of charge, to any person obtaining a copy
   of this software and associated documentation files (the "Software"), to deal
   in the Software without restriction, including without limitation the rights
   to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
   copies of the Software, and to permit persons to whom the Software is
   furnished to do so, subject to the following conditions:

   The above copyright notice and this permission notice shall be included in
   all copies or substantial portions of the Software.

   THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
   IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
   FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
   AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
   LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
   OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN
   THE SOFTWARE. *)

open Codemirror_ml_state

let u = Utf16.of_utf8
let of_lines lines = Text.of_lines (List.map u lines)
let of_line line = Text.of_lines [u line]
let string doc = Utf16.to_utf8 (Text.to_string doc)
let value cursor = Utf16.to_utf8 (Text.Cursor.value cursor)
let repeat count string = String.concat "" (List.init count (fun _ -> string))
let suffix string start = String.sub string start (String.length string - start)

let line_string = repeat 10 "1234567890"
let lines0 = List.init 200 (fun _ -> line_string)
let text0 = String.concat "\n" lines0
let doc0 = of_lines lines0

let rec depth doc =
  match Text.children doc with
  | None -> 1
  | Some children -> 1 + List.fold_left (fun max_depth child -> max max_depth (depth child)) 0 children

let must_raise prefix callback =
  match callback () with
  | _ -> failwith ("Expected Invalid_argument beginning with " ^ prefix)
  | exception Invalid_argument message ->
      assert (String.starts_with ~prefix message)

let collect cursor =
  List.of_seq (Text.Cursor.to_seq cursor) |> List.map Utf16.to_utf8

let cases : (string * (unit -> unit)) list =
  [
    "Text handles basic replacement", (fun () ->
      let doc = of_lines ["one"; "two"; "three"] in
      assert (string (Text.replace doc ~from:2 ~to_:5 (of_lines ["foo"; "bar"]))
              = "onfoo\nbarwo\nthree"));
    "Text can append documents", (fun () ->
      assert (string (Text.append (of_lines ["one"; "two"; "three"]) (of_lines ["!"; "ok"]))
              = "one\ntwo\nthree!\nok"));
    "Text preserves length", (fun () ->
      assert (Text.length doc0 = String.length text0));
    "Text creates a balanced tree when loading a document", (fun () ->
      let doc = of_lines (List.init 2000 (fun _ -> line_string)) in
      assert (depth doc <= 2));
    "Text rebalances on insert", (fun () ->
      let doc = ref doc0 in
      let insert = of_line (repeat 200 "abc") in
      let at = Text.length !doc / 2 in
      for _ = 1 to 10 do
        doc := Text.replace !doc ~from:at ~to_:at insert
      done;
      assert (depth !doc <= 2);
      assert (string !doc = String.sub text0 0 at ^ repeat 2000 "abc" ^ suffix text0 at));
    "Text collapses on delete", (fun () ->
      let doc = Text.replace doc0 ~from:10 ~to_:(String.length text0 - 10) Text.empty in
      assert (depth doc = 1);
      assert (Text.length doc = 20);
      assert (string doc = String.sub line_string 0 20));
    "Text handles deleting at start", (fun () ->
      let doc = of_lines (List.init 200 (fun i -> if i = 199 then line_string ^ "!" else line_string)) in
      assert (string (Text.replace doc ~from:0 ~to_:9500 Text.empty) = suffix text0 9500 ^ "!"));
    "Text handles deleting at end", (fun () ->
      let doc = of_lines (("?" ^ line_string) :: List.tl lines0) in
      assert (string (Text.replace doc ~from:9500 ~to_:(String.length text0 + 1) Text.empty)
              = "?" ^ String.sub text0 0 9499));
    "Text can handle deleting the entire document", (fun () ->
      assert (string (Text.replace doc0 ~from:0 ~to_:(Text.length doc0) Text.empty) = ""));
    "Text can insert on node boundaries", (fun () ->
      let pos =
        match Text.children doc0 with
        | Some (first :: _) -> Text.length first
        | _ -> failwith "Expected a branch"
      in
      let doc = Text.replace doc0 ~from:pos ~to_:pos (of_line "abc") in
      assert (string (Text.slice doc ~from:pos ~to_:(pos + 3) ()) = "abc"));
    "Text can build up a doc by repeated appending", (fun () ->
      let doc = ref (of_line "") and str = Buffer.create 12000 in
      for i = 1 to 999 do
        let add = "newtext" ^ string_of_int i ^ " " in
        let pos = Text.length !doc in
        doc := Text.replace !doc ~from:pos ~to_:pos (of_line add);
        Buffer.add_string str add
      done;
      assert (string !doc = Buffer.contents str));
    "Text properly maintains content during editing", (fun () ->
      let random = Random.State.make [| 0x1c51 |] in
      let doc = ref doc0 and str = ref text0 in
      for _ = 1 to 200 do
        let ins_pos = Random.State.int random (Text.length !doc) in
        let char = Stdlib.Char.chr (Stdlib.Char.code 'A' + Random.State.int random 26) in
        let insert = String.make 1 char in
        str := String.sub !str 0 ins_pos ^ insert ^ suffix !str ins_pos;
        doc := Text.replace !doc ~from:ins_pos ~to_:ins_pos (of_line insert);
        let del_from = Random.State.int random (Text.length !doc) in
        let del_to = min (Text.length !doc) (del_from + Random.State.int random 20) in
        str := String.sub !str 0 del_from ^ suffix !str del_to;
        doc := Text.replace !doc ~from:del_from ~to_:del_to Text.empty
      done;
      assert (string !doc = !str));
    "Text returns the correct strings for slice", (fun () ->
      let lines = List.init 1000 (Printf.sprintf "%04d") in
      let doc = of_lines lines and str = String.concat "\n" lines in
      (* Upstream overwrites both random endpoints with these fixed values. *)
      for _ = 1 to 400 do
        assert (string (Text.slice doc ~from:4150 ~to_:4160 ()) = String.sub str 4150 10)
      done);
    "Text can be compared", (fun () ->
      let doc = doc0 and doc2 = of_lines lines0 in
      let y = of_line "y" in
      assert (Text.equal doc doc);
      assert (Text.equal doc doc2);
      assert (Text.equal doc2 doc);
      assert (not (Text.equal doc (Text.replace doc2 ~from:5000 ~to_:5000 y)));
      assert (not (Text.equal doc (Text.replace doc2 ~from:5000 ~to_:5001 y)));
      assert (Text.equal doc
                (Text.replace doc ~from:5000 ~to_:5001 (Text.slice doc ~from:5000 ~to_:5001 ())));
      assert (not (Text.equal doc (Text.replace doc ~from:5000 ~to_:5001 y))));
    "Text can be compared despite different tree shape", (fun () ->
      assert (Text.equal (Text.replace doc0 ~from:100 ~to_:201 (of_line "abc"))
                (of_lines ((line_string ^ "abc") :: List.tl (List.tl lines0)))));
    "Text can compare small documents", (fun () ->
      assert (Text.equal (of_lines ["foo"; "bar"]) (of_lines ["foo"; "bar"]));
      assert (not (Text.equal (of_lines ["foo"; "bar"]) (of_lines ["foo"; "baz"]))));
    "Text is iterable", (fun () ->
      let cursor = Text.iter doc0 and build = Buffer.create (Text.length doc0) in
      let rec advance () =
        let cursor = Text.Cursor.next cursor in
        if Text.Cursor.done_ cursor then assert (Buffer.contents build = text0)
        else (
          if Text.Cursor.line_break cursor then Buffer.add_char build '\n'
          else (
            let item = value cursor in
            assert (not (String.contains item '\n'));
            Buffer.add_string build item);
          advance ())
      in
      advance ());
    "Text is iterable in reverse", (fun () ->
      assert (String.concat "" (List.rev (collect (Text.iter ~direction:Text.Backward doc0))) = text0));
    "Text allows negative skip values in iteration", (fun () ->
      let cursor = Text.iter (of_lines ["one"; "two"; "three"; "four"]) in
      assert (value (Text.Cursor.next ~skip:12 cursor) = "e");
      assert (value (Text.Cursor.next ~skip:(-12) cursor) = "ne");
      assert (value (Text.Cursor.next ~skip:12 cursor) = "our");
      assert (value (Text.Cursor.next ~skip:(-1000) cursor) = "one"));
    "Text is partially iterable", (fun () ->
      let found = String.concat "" (collect (Text.iter_range doc0 ~from:500 ~to_:(Text.length doc0 - 500) ())) in
      assert (found = String.sub text0 500 (Text.length doc0 - 1000)));
    "Text is partially iterable in reverse", (fun () ->
      let cursor = Text.iter_range doc0 ~from:(Text.length doc0 - 500) ~to_:500 () in
      assert (String.concat "" (List.rev (collect cursor)) = String.sub text0 500 (Text.length doc0 - 1000)));
    "Text can partially iter over subsections at the start and end", (fun () ->
      let length = Text.length doc0 in
      let first from to_ = value (Text.Cursor.next (Text.iter_range doc0 ~from ~to_ ())) in
      assert (first 0 1 = "1");
      assert (first 1 2 = "2");
      assert (first (length - 1) length = "0");
      assert (first (length - 2) (length - 1) = "9"));
    "Text can iterate over lines", (fun () ->
      let doc = of_lines ["ab"; "cde"; ""; ""; "f"; ""; "g"] in
      let get ?from ?to_ () = String.concat "\n" (collect (Text.iter_lines doc ?from ?to_ ())) in
      assert (get () = "ab\ncde\n\n\nf\n\ng");
      assert (get ~from:1 ~to_:(Text.lines doc + 1) () = "ab\ncde\n\n\nf\n\ng");
      assert (get ~from:2 ~to_:3 () = "cde");
      assert (get ~from:2 ~to_:3 () = "cde");
      assert (get ~from:1 ~to_:5 () = "ab\ncde\n\n");
      assert (get ~from:2 ~to_:1 () = "");
      assert (get ~from:3 () = "\n\nf\n\ng"));
    "Text can convert to JSON", (fun () ->
      let text = of_lines (lines0 @ List.init 200 (fun i -> "line " ^ string_of_int i)) in
      assert (Text.equal (Text.of_lines (Text.to_json text)) text));
    "Text can get line info by line number", (fun () ->
      must_raise "Invalid line" (fun () -> Text.line doc0 0);
      must_raise "Invalid line" (fun () -> Text.line doc0 (Text.lines doc0 + 1));
      let rec check i =
        if i < Text.lines doc0 then (
          let line = Text.line doc0 i in
          assert (line.from = (i - 1) * 101);
          assert (line.to_ = i * 101 - 1);
          assert (line.number = i);
          assert (Utf16.equal line.text (u line_string));
          check (i + 5))
      in
      check 1);
    "Text can get line info by position", (fun () ->
      must_raise "Invalid position" (fun () -> Text.line_at doc0 (-10));
      must_raise "Invalid position" (fun () -> Text.line_at doc0 (Text.length doc0 + 1));
      let rec check i =
        if i < Text.length doc0 then (
          let line = Text.line_at doc0 i in
          assert (line.from = i - (i mod 101));
          assert (line.to_ = i - (i mod 101) + 100);
          assert (line.number = (i / 101) + 1);
          assert (Utf16.equal line.text (u line_string));
          check (i + 5))
      in
      check 0);
    "Text can delete a range at the start of a child node", (fun () ->
      assert (string (Text.replace doc0 ~from:0 ~to_:100 (of_line "x")) = "x" ^ suffix text0 100));
    "Text can retrieve pieces of text", (fun () ->
      let random = Random.State.make [| 0x90c5 |] in
      for _ = 1 to 500 do
        let from = Random.State.int random (Text.length doc0 - 1) in
        let to_ =
          if Random.State.bool random then from + 2
          else from + Random.State.int random (Text.length doc0 - 1 - from) + 1
        in
        let expected = String.sub text0 from (to_ - from) in
        assert (Utf16.equal (Text.slice_string doc0 ~from ~to_ ()) (u expected));
        assert (string (Text.slice doc0 ~from ~to_ ()) = expected)
      done);
    "Text clips out-of-range boundaries", (fun () ->
      assert (Text.length (Text.slice doc0 ~from:0 ~to_:(-10) ()) = 0);
      assert (Text.length (Text.slice Text.empty ~from:0 ~to_:10 ()) = 0);
      assert (Text.length (Text.slice Text.empty ~from:1000 ~to_:1100 ()) = 0);
      assert (Text.length (Text.slice doc0 ~from:5 ~to_:0 ()) = 0);
      assert (Text.length (Text.slice doc0 ~from:(-5) ~to_:0 ()) = 0));
    "Supplemental Text preserves UTF-16 boundaries and lone surrogates", (fun () ->
      let units = Utf16.of_code_units in
      let input = units [| 0xd83d; 0xde00; 0x0d; 0x0a; 0xdc00 |] in
      let doc = Text.of_string input in
      assert (Text.length doc = 4);
      assert ((Text.line_at doc 2).number = 1);
      assert ((Text.line_at doc 3).number = 2);
      assert (Utf16.equal (Text.slice_string doc ~from:0 ~to_:1 ()) (units [| 0xd83d |]));
      assert (Utf16.equal (Text.slice_string doc ~from:1 ~to_:2 ()) (units [| 0xde00 |]));
      let cursor = Text.iter_range doc ~from:4 ~to_:3 () in
      assert (Utf16.equal (Text.Cursor.value (Text.Cursor.next cursor)) (units [| 0xdc00 |]));
      let edited = Text.replace doc ~from:1 ~to_:2 (of_line "x") in
      assert (Utf16.equal (Text.to_string edited) (units [| 0xd83d; 0x78; 0x0a; 0xdc00 |]));
      let separator = units [| 0xde00; 0x0d; 0x0a |] in
      let custom = Text.of_string ~line_separator:separator input in
      assert (Text.length custom = 3);
      assert (Utf16.equal (Text.slice_string custom ~line_separator:separator ()) input));
    "Supplemental Text shares unaffected subtrees after a localized edit", (fun () ->
      let physical_line = u "line" in
      let doc = Text.of_lines (List.init 4096 (fun _ -> physical_line)) in
      let pos = (Text.line doc 2047).from + 2 in
      let edited = Text.replace doc ~from:pos ~to_:(pos + 1) (of_line "X") in
      assert (Utf16.equal (Text.line doc 2047).text physical_line);
      assert (Utf16.equal (Text.line edited 2047).text (u "liXe"));
      let rec check_path before after from =
        assert (before != after);
        match Text.children before, Text.children after with
        | None, None -> 0
        | Some before, Some after ->
            let child_from = ref from and changed_depth = ref None in
            List.iter2 (fun before after ->
              let child_to = !child_from + Text.length before in
              if !child_from <= pos && pos <= child_to then
                changed_depth := Some (check_path before after !child_from)
              else assert (before == after);
              child_from := child_to + 1
            ) before after;
            (match !changed_depth with
             | Some depth -> 1 + depth
             | None -> failwith "Edit must affect one child")
        | _ -> failwith "A same-length local edit changed the tree shape"
      in
      assert (check_path doc edited 0 >= 2));
    "Supplemental Text queries line bounds in UTF-16 without requiring text", (fun () ->
      let check (bounds : Text.line_bounds) ~from ~to_ ~number =
        assert (bounds.from = from && bounds.to_ = to_ && bounds.number = number)
      in
      let check_line doc ~from ~to_ ~number =
        check (Text.line_bounds doc number) ~from ~to_ ~number;
        for pos = from to to_ do
          check (Text.line_bounds_at doc pos) ~from ~to_ ~number
        done
      in
      let rejects f =
        match f () with
        | _ -> assert false
        | exception Invalid_argument _ -> ()
      in
      let surrogate_units = Utf16.of_code_units [| 0xd83d; 0xde00; 0xdc00 |] in
      let doc =
        Text.of_lines (List.init 65 (fun index ->
          if index = 64 then Utf16.empty else surrogate_units))
      in
      for number = 1 to 64 do
        let from = (number - 1) * 4 in
        check_line doc ~from ~to_:(from + 3) ~number
      done;
      check_line doc ~from:256 ~to_:256 ~number:65;
      check_line Text.empty ~from:0 ~to_:0 ~number:1;
      let custom = Text.of_string ~line_separator:(u "<>") (u "<>a<>") in
      check_line custom ~from:0 ~to_:0 ~number:1;
      check_line custom ~from:1 ~to_:2 ~number:2;
      check_line custom ~from:3 ~to_:3 ~number:3;
      rejects (fun () -> Text.line_bounds doc 0);
      rejects (fun () -> Text.line_bounds doc 66);
      rejects (fun () -> Text.line_bounds_at doc (-1));
      rejects (fun () -> Text.line_bounds_at doc 257));
  ]
