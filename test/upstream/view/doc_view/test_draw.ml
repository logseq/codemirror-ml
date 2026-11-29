(* CodeMirror view 6.44.2 test/webtest-draw.ts. Copyright (C) 2018-2021
   by Marijn Haverbeke and others, MIT license. *)

open Fixture

let repeat count text = List.init count (fun _ -> text) |> String.concat ""

let change editor from to_ insert =
  update ~edits:[ edit from to_ insert ] editor

let expect_document editor =
  eq (State.Text.to_string editor.doc |> Utf16.to_utf8) (displayed_text editor)

let random seed =
  let state = ref seed in
  fun n ->
    state := ((!state * 25173) + 13849) land 0xffff;
    !state mod n

let drawing_tests =
  [
    ( "follows updates to the document",
      fun () ->
        let editor = simple "one\ntwo" [] in
        eq "one\ntwo" (displayed_text editor);
        change editor 1 2 (Some "x");
        eq "oxe\ntwo" (displayed_text editor);
        change editor 2 5 (Some "1\n2\n3");
        eq "ox1\n2\n3wo" (displayed_text editor);
        change editor 1 8 None;
        eq "oo" (displayed_text editor) );
    ( "works in multiple lines",
      fun () ->
        let editor = simple "" [] in
        let original = repeat 10 "abcdefghijklmnopqrstuvwxyz\n" in
        change editor 0 0 (Some original);
        eq original (displayed_text editor);
        change editor 0 0 (Some "/");
        let content = "/" ^ original in
        eq content (displayed_text editor);
        change editor 100 104 (Some "$");
        let content =
          String.sub content 0 100 ^ "$"
          ^ String.sub content 104 (String.length content - 104)
        in
        eq content (displayed_text editor);
        change editor 200 268 None;
        eq (String.sub content 0 200) (displayed_text editor) );
    ( "can split a line",
      fun () ->
        let editor = simple "abc\ndef\nghi" [] in
        change editor 4 4 (Some "xyz\nk");
        eq "abc\nxyz\nkdef\nghi" (displayed_text editor) );
    ( "redraws lazily",
      fun () ->
        let editor = simple "one\ntwo\nthree" [] in
        let before = lines editor in
        let first = List.hd before and last = List.nth before 2 in
        let first_text = List.hd first.children
        and last_text = List.hd last.children in
        change editor 5 5 (Some "x");
        check "retained three line nodes"
          (List.for_all (has_node editor) before);
        check "unchanged text children"
          (is_child first first_text && is_child last last_text) );
    ( "notices the doc needs to be redrawn when only inserting empty lines",
      fun () ->
        let editor = simple "" [] in
        change editor 0 0 (Some "\n\n\n");
        eq "\n\n\n" (displayed_text editor) );
    ( "draws BR nodes on empty lines",
      fun () ->
        let editor = simple "one\n\ntwo" [] in
        let empty = List.nth (lines editor) 1 in
        check "empty line contains only the synthetic break"
          (List.map (fun node -> node.content) empty.children
          = [ Some Tile.Break ]);
        change editor 4 4 (Some "x");
        let filled = List.nth (lines editor) 1 in
        check "filled line has no break child"
          (List.for_all
             (fun node -> node.content <> Some Tile.Break)
             filled.children) );
    ( "only draws visible content",
      fun () ->
        (* The viewport is supplied directly; scroll height requires a real host. *)
        let input = repeat 500 "a\n" ^ repeat 500 "b\n" in
        let editor = create ~ranges:[ (260, 322) ] (doc input) in
        check "bounded child count" (List.length editor.root.children < 500);
        check "offscreen text excluded"
          (not (String.contains (text editor.root) 'b'));
        let trailing = List.nth (root_gaps editor) 1 in
        update
          ~ranges:[ (260, 322) ]
          ~edits:[ edit 2000 2000 (Some "\n\n") ]
          editor;
        check "resized trailing gap kept its node" (has_node editor trailing) );
    ( "can handle replace-all like events",
      fun () ->
        let next = random 0x523c in
        let chars = "abcdefghijklmn    \n" in
        let input =
          String.init 5000 (fun _ -> chars.[next (String.length chars)])
        in
        let editor = simple input [] in
        let edits =
          List.init 51 (fun _ ->
              let from = next (String.length input - 10) in
              edit from (from + next 10) (Some "XYZ"))
        in
        update ~edits editor;
        expect_document editor );
    ( "can replace across line boundaries",
      fun () ->
        let editor = simple "ab\ncd\nef" [] in
        change editor 1 4 (Some "XYZ");
        expect_document editor );
    ( "can handle deleting a line's content",
      fun () ->
        let editor = simple "foo\nbaz" [] in
        change editor 4 7 None;
        eq "foo\n" (displayed_text editor) );
    ( "can insert blank lines at the end of the document",
      fun () ->
        let editor = simple "foo" [] in
        change editor 3 3 (Some "\n\nx");
        eq "foo\n\nx" (displayed_text editor) );
    ( "can handle deleting the end of a line",
      fun () ->
        let editor = simple "a\nbc\n" [] in
        change editor 3 4 None;
        change editor 3 3 (Some "d");
        eq "a\nbd\n" (displayed_text editor) );
    ( "correctly handles very complicated transactions",
      fun () ->
        let next = random 0x60a9 in
        let editor = simple "foo\nbar\nbaz" [] in
        let chars = "abcdef  \n" in
        for _ = 1 to 10 do
          let len = State.Text.length editor.doc in
          let pos = min 20 len and choice = next 100 in
          (if choice < 15 then update editor
           else if choice < 50 then
             change editor (max 0 (pos - next 2)) (min len (pos + next 4)) None
           else
             let inserted =
               String.init
                 (1 + next 6)
                 (fun _ -> chars.[next (String.length chars)])
             in
             change editor pos pos (Some inserted));
          expect_document editor
        done );
    ( "reuses line nodes",
      fun () ->
        let editor = simple "ab\ncd" [] in
        let first = List.hd editor.root.children
        and last = List.nth editor.root.children 1 in
        update ~edits:[ edit 0 0 (Some "!"); edit 5 5 (Some "?") ] editor;
        check "first line survives insertions"
          ((List.hd editor.root.children).id = first.id);
        check "last line survives insertions"
          ((List.nth editor.root.children 1).id = last.id);
        change editor 0 3 None;
        check "first line survives clearing contents"
          ((List.hd editor.root.children).id = first.id);
        change editor 0 1 None;
        check "first line survives joining"
          ((List.hd editor.root.children).id = first.id) );
    ( "splits long stretches of text into chunks",
      fun () ->
        let editor =
          simple (String.make 800 'a') [ mark ~class_name:"x" 0 800 ]
        in
        let spans = tags "span" editor in
        count 1 (List.length spans);
        count 2 (List.length (List.hd spans).children) );
  ]

let run () = List.iter (fun (title, run) -> case title run) drawing_tests
