(* CodeMirror view 6.44.2 test/webtest-draw-decoration.ts. Copyright (C)
   2018-2021 by Marijn Haverbeke and others, MIT license. *)

open Fixture

let cls name = mark ~class_name:name
let tagged tag = mark ~tag_name:tag
let edit_one e from to_ insert = update ~edits:[ edit from to_ insert ] e
let first = List.hd
let line_html e = html (first (lines e))
let widget_names tag e = List.map text (tags tag e)
let count_list n items = count n (List.length items)

let word_replacement ?inclusive ?block from to_ name =
  replace ?inclusive ?block ~widget:(Word.create name) from to_

let attributes_for name e =
  matching
    (fun node ->
      match node.content with
      | Some (Tile.Mark mark) ->
          List.mem_assoc name (Decoration.attributes mark)
      | _ -> false)
    e

let mark_cases () =
  let mark_tests =
    [
      ( "renders tag names",
        fun () ->
          let e = simple "one\ntwo" [ tagged "em" 2 5 ] in
          eq "<div>on<em>e</em></div><div><em>t</em>wo</div>" (html e.root) );
      ( "renders attributes",
        fun () ->
          let e =
            simple "foo bar"
              [
                mark ~attributes:[ ("title", "t") ] 0 3;
                mark ~attributes:[ ("lang", "nl") ] 4 7;
              ]
          in
          count_list 1 (attributes_for "title" e);
          let title = first (attributes_for "title" e) in
          (match title.content with
          | Some (Tile.Mark mark) ->
              eq "t" (List.assoc "title" (Decoration.attributes mark))
          | _ -> assert false);
          count_list 1 (attributes_for "lang" e) );
      ( "updates for added decorations",
        fun () ->
          let e = simple "hello\ngoodbye" [] in
          update_set e [ cls "c" 2 8 ];
          eq
            "<div>he<span class=\"c\">llo</span></div><div><span \
             class=\"c\">go</span>odbye</div>"
            (html e.root) );
      ( "updates for removed decorations",
        fun () ->
          let strong = tagged "strong" 4 7 in
          let e = simple "one\ntwo\nthree" [ cls "x" 1 12; strong ] in
          update_set e [ strong ];
          count_list 0 (classes "x" e);
          count_list 1 (tags "strong" e) );
      ( "doesn't update DOM that doesn't need to change",
        fun () ->
          let e = simple "one\ntwo" [ tagged "em" 0 3 ] in
          let second = List.nth e.root.children 1 in
          let leaf = first second.children in
          update_set e [];
          check "second line and its leaf are retained"
            ((List.nth e.root.children 1).id = second.id
            && (first second.children).id = leaf.id) );
      ( "nests decoration elements",
        fun () ->
          let e =
            create
              ~decorations:[ set [ cls "b" 2 6 ]; set [ cls "a" 0 4 ] ]
              (doc "abcdef")
          in
          let a = classes "a" e and b = classes "b" e in
          count_list 1 a;
          count_list 2 b;
          eq "abcd" (text (first a));
          eq "cd" (text (first b));
          check "nested mark" (is_child (first a) (first b));
          eq "ef" (text (List.nth b 1)) );
      ( "drops entirely deleted decorations",
        fun () ->
          let e =
            simple "abc"
              [
                mark ~inclusive_start:true ~inclusive_end:true
                  ~tag_name:"strong" 1 2;
              ]
          in
          edit_one e 0 3 (Some "a");
          count_list 0 (tags "strong" e) );
      ( "doesn't merge separate decorations",
        fun () ->
          let e = simple "abcd" [ cls "a" 0 2; cls "a" 2 4 ] in
          count_list 2 (classes "a" e);
          edit_one e 1 3 None;
          count_list 2 (classes "a" e) );
      ( "merges joined decorations",
        fun () ->
          let e = simple "ab cd" [ cls "a" 0 2; cls "a" 3 5 ] in
          update
            ~edits:[ edit 2 3 (Some "x") ]
            ~decorate:(fun _ -> sets [ cls "a" 0 5 ])
            e;
          count_list 1 (classes "a" e) );
      ( "properly joins decorations when partially reusing them",
        fun () ->
          let decorations doc =
            let len = State.Text.length doc in
            sets
              (cls "w" 0 len
              :: List.init (len / 2) (fun i -> cls "l" (2 * i) ((2 * i) + 1)))
          in
          let doc = doc "Start" in
          let e = create ~decorations:(decorations doc) doc in
          update ~edits:[ edit 3 3 (Some "x") ] ~decorate:decorations e;
          count_list 1 (classes "w" e) );
      ( "keeps identical but separate decorations separate",
        fun () ->
          let mark = Decoration.mark ~tag_name:"em" () in
          let r from to_ = Decoration.range mark ~from ~to_ in
          let e = simple "aaabbb" [ r 0 3; r 3 6 ] in
          edit_one e 6 6 (Some "!");
          eq "<div><em>aaa</em><em>bbb</em>!</div>" (line_html e) );
      ( "merges stacked decorations",
        fun () ->
          let a = set [ cls "a" 0 3 ] in
          let e = create ~decorations:[ Decoration.none; a ] (doc "one") in
          update ~decorate:(fun _ -> [ set [ cls "b" 1 2 ]; a ]) e;
          count_list 1 (classes "a" e) );
      ( "keeps decorations together when deleting inside of them",
        fun () ->
          let e = simple "one\ntwo" [ cls "a" 1 6 ] in
          count_list 2 (classes "a" e);
          edit_one e 2 5 None;
          count_list 1 (classes "a" e) );
      ( "does merge recreated decorations",
        fun () ->
          let e = simple "abcde" [ cls "c" 1 4 ] in
          update
            ~edits:[ edit 2 5 (Some "CDE") ]
            ~decorate:(fun _ -> sets [ cls "c" 1 4 ])
            e;
          let marks = classes "c" e in
          count_list 1 marks;
          eq "bCD" (text (first marks)) );
      ( "breaks high-precedence ranges for low-precedence wrappers",
        fun () ->
          let e =
            create
              ~decorations:[ set [ cls "b" 1 3 ]; set [ cls "a" 0 2 ] ]
              (doc "abc")
          in
          let a = classes "a" e and b = classes "b" e in
          count_list 1 a;
          count_list 2 b;
          check "overlap nested" (is_child (first a) (first b)) );
      ( "draws outer decorations around others",
        fun () ->
          let outer =
            Decoration.join
              [
                set [ tagged "strong" 1 4 ];
                set [ tagged "var" 0 5 ];
                set [ tagged "em" 2 3 ];
              ]
          in
          let e =
            create
              ~decorations:[ set [ cls "a" 1 2; cls "a" 3 4 ]; outer ]
              (doc "abcde")
          in
          eq
            "<div><var>a<strong><span class=\"a\">b</span><em>c</em><span \
             class=\"a\">d</span></strong>e</var></div>"
            (line_html e) );
      ( "properly updates the viewport gap when changes fall inside it",
        fun () ->
          (* Explicit windows model the active viewport and far selection endpoint. *)
          let e =
            create
              ~ranges:[ (0, 20); (1000, 1000) ]
              ~decorations:(sets [ mark ~attributes:[ ("x", "y") ] 600 601 ])
              (doc (Test_draw.repeat 500 "a\n"))
          in
          let gap = first (root_gaps e) in
          update
            ~ranges:[ (0, 20); (1002, 1002) ]
            ~edits:[ edit 500 500 (Some "  ") ]
            e;
          check "same gap handle after hidden edit" (has_node e gap);
          check "gap resized" (gap.content = Some (Tile.Gap 982)) );
      ( "reuses mark nodes",
        fun () ->
          let e =
            simple "one two three"
              [
                tagged "strong" 0 3;
                mark ~tag_name:"strong" ~inclusive:true 8 13;
              ]
          in
          let nodes = tags "strong" e in
          update ~edits:[ edit 0 1 None; edit 8 8 (Some "!") ] e;
          check "retained after first update" (List.for_all (has_node e) nodes);
          update ~edits:[ edit 1 3 None; edit 6 7 (Some "-") ] e;
          check "retained after second update" (List.for_all (has_node e) nodes)
      );
      ( "doesn't get confused by marked sections that don't draw anything",
        fun () ->
          let e =
            simple "abc\n\ndef\nghi\njkl\n\nmno\npqr\n"
              [ mark ~class_name:"c" ~inclusive_end:true 0 26 ]
          in
          let length = State.Text.length e.doc in
          update ~ranges:[ (0, 5); (17, length) ] e;
          update ~ranges:[ (0, length) ] e;
          let last = List.hd (List.rev (Doc_view.tiles e.view)) in
          count length (Tile.to_ last) );
    ]
  in
  List.iter (fun (title, run) -> case title run) mark_tests

let widget_cases () =
  let widget_tests =
    [
      ( "draws widgets",
        fun () ->
          (* Browser contentEditable is an adapter assertion. *)
          let e = simple "hello" [ w 4 "hi" ] in
          check "widget exists" (widget_names "strong" e = [ "hi" ]);
          eq "hellhio" (text e.root) );
      ( "supports editing around widgets",
        fun () ->
          let e = simple "hello" [ w 4 "hi" ] in
          edit_one e 3 4 None;
          edit_one e 3 4 None;
          count_list 1 (tags "strong" e) );
      ( "compares widgets with their eq method",
        fun () ->
          let e = simple "hello" [ w 4 "hi" ] in
          let widget = first (tags "strong" e) in
          update_set e [ w 4 "HI" ];
          check "equal widget reused" ((first (tags "strong" e)).id = widget.id)
      );
      ( "notices replaced replacement decorations",
        fun () ->
          let e = simple "abc" [ word_replacement 1 2 "X" ] in
          update_set e [ word_replacement 1 2 "Y" ];
          eq "aYc" (text e.root) );
      ( "allows replacements to shadow inner replacements",
        fun () ->
          let inner = word_replacement 5 12 "INNER" in
          let e = simple "one\ntwo\nthree\nfour" [ inner ] in
          update_set e [ inner; word_replacement 1 17 "OUTER" ];
          eq "oOUTERr" (text e.root) );
      ( "doesn't consider different widgets types equivalent",
        fun () ->
          let e = simple "hello" [ w 4 "hi" ] in
          let widget = first (tags "strong" e) in
          update_set e [ point (Other.create "hi") 4 ];
          check "different widget family replaced" (not (has_node e widget)) );
      ( "orders widgets by side",
        fun () ->
          let e =
            simple "hello" [ w ~side:(-1) 4 "A"; w 4 "B"; w ~side:10 4 "C" ]
          in
          check "side order" (widget_names "strong" e = [ "A"; "B"; "C" ]) );
      ( "preserves widgets alongside edits regardless of side",
        fun () ->
          let e =
            simple "abc"
              [
                w ~side:(-1) 1 "x";
                w ~side:1 1 "y";
                w ~side:(-1) 2 "z";
                w ~side:1 2 "q";
              ]
          in
          let before = tags "strong" e in
          edit_one e 1 2 (Some "B");
          eq "axyBzqc" (text e.root);
          check "each widget retained" (List.for_all (has_node e) before) );
      ( "reuses widgets on empty lines",
        fun () ->
          let e = simple "a\n\nb" [ w 2 "x" ] in
          let widget = first (tags "strong" e) in
          update_set e [ w 2 "x" ];
          check "widget reused" ((first (tags "strong" e)).id = widget.id) );
      ( "can update widgets in an empty document",
        fun () ->
          let e = simple "" [ w 0 "A" ] in
          update_set e [ w 0 "A"; w 0 "B" ];
          count_list 2 (tags "strong" e) );
      ( "doesn't duplicate widgets on line splitting",
        fun () ->
          let e = simple "a" [ w ~side:1 1 "W" ] in
          edit_one e 1 1 (Some "\n");
          count_list 1 (tags "strong" e) );
      ( "can remove widgets at the end of a line",
        fun () ->
          let e = simple "one\ntwo" [ w 3 "A" ] in
          update_set e [ w 5 "B" ];
          count_list 1 (tags "strong" e) );
      ( "can wrap widgets in marks",
        fun () ->
          let a = set [ cls "a" 0 4 ] and b = set [ cls "b" 1 3 ] in
          let e = create ~decorations:[ b; set [ w 2 "hi" ]; a ] (doc "abcd") in
          let outer = classes "a" e and inner = classes "b" e in
          count_list 1 outer;
          count_list 2 inner;
          check "widget is direct child of outer mark"
            (is_child (first outer) (first (tags "strong" e)));
          check "inner mark is direct child of outer mark"
            (is_child (first outer) (first inner));
          eq "b" (text (first inner));
          eq "c" (text (List.nth inner 1));
          update ~decorate:(fun _ -> [ b; Decoration.none; a ]) e;
          count_list 1 (classes "b" e) );
      ( "includes negative-side widgets in marks that end at their position",
        fun () ->
          let e =
            create
              ~decorations:
                [
                  set [ w ~side:(-1) 2 "x" ];
                  set [ mark ~tag_name:"em" ~inclusive:true 0 2 ];
                ]
              (doc "123")
          in
          eq "12x" (text (first (tags "em" e))) );
      ( "includes positive-side widgets in marks that start at their position",
        fun () ->
          let e =
            create
              ~decorations:
                [
                  set [ w ~side:1 1 "x" ];
                  set [ mark ~tag_name:"em" ~inclusive:true 1 3 ];
                ]
              (doc "123")
          in
          eq "x23" (text (first (tags "em" e))) );
      ( "wraps widgets even when the mark starts at the same offset",
        fun () ->
          let e =
            create
              ~decorations:
                [
                  set [ word_replacement ~inclusive:false 1 3 "X" ];
                  set [ mark ~class_name:"a" ~inclusive:true 1 3 ];
                ]
              (doc "abcd")
          in
          let a = classes "a" e and widgets = tags "strong" e in
          count_list 1 a;
          count_list 1 widgets;
          check "wrapped replacement" (is_child (first a) (first widgets)) );
      ( "merges text around a removed widget",
        fun () ->
          let e = simple "1234" [ w 2 "x" ] in
          update_set e [];
          let found = Option.get (Doc_view.resolve e.view ~pos:2 ~side:1) in
          eq "1234" (text (Tile.handle found.tile)) );
      ( "draws buffers around widgets",
        fun () ->
          let e = simple "1234" [ w ~side:1 1 "x"; w ~side:(-1) 3 "y" ] in
          eq "1#x23y#4" (text ~show_buffers:true e.root) );
      ( "doesn't draw unnecessary buffers between adjacent widgets",
        fun () ->
          let e =
            simple "1234"
              [
                w ~side:1 1 "x";
                w ~side:1 1 "x";
                w ~side:(-1) 3 "x";
                w ~side:(-1) 3 "x";
              ]
          in
          eq "1#xx23xx#4" (text ~show_buffers:true e.root) );
      ( "doesn't wrap buffers at the start of a mark in the mark",
        fun () ->
          let e =
            simple "abc" [ w 1 "x"; mark ~attributes:[ ("m", "y") ] 1 2 ]
          in
          count_list 1 (attributes_for "m" e) );
      ( "puts a buffer in front of widgets spanned by marks",
        fun () ->
          let e =
            create
              ~decorations:
                [
                  set [ mark ~attributes:[ ("m", "y") ] 0 4 ];
                  set [ w ~side:1 2 "Q" ];
                ]
              (doc "a\n\nc")
          in
          count_list 1 (buffers e) );
      ( "reuses buffers on redraw",
        fun () ->
          let e = simple "abcd" [ replace 1 2 ] in
          let before = buffers e in
          count_list 2 before;
          edit_one e 1 1 (Some "..");
          check "each buffer retained" (List.for_all (has_node e) before) );
      ( "calls the destroy method on destroyed widgets",
        fun () ->
          let b = Word.create "B" in
          let e = simple "abcde" [ w 1 "A"; point b 2; point b 4 ] in
          let destroyed () =
            List.filter (String.starts_with ~prefix:"destroy ") !(e.events)
            |> List.sort compare
          in
          edit_one e 0 3 None;
          check "two widgets destroyed"
            (destroyed () = [ "destroy A"; "destroy B" ]);
          edit_one e 0 2 None;
          check "last widget destroyed"
            (destroyed () = [ "destroy A"; "destroy B"; "destroy B" ]) );
      ( "calls the destroy method widgets when the editor is destroyed",
        fun () ->
          let e = simple "abcde" [ w 1 "A"; w 2 "B" ] in
          Doc_view.destroy e.view;
          let destroyed =
            List.filter (String.starts_with ~prefix:"destroy ") !(e.events)
            |> List.sort compare
          in
          check "cleanup callbacks" (destroyed = [ "destroy A"; "destroy B" ])
      );
      ( "calls destroy on updated widgets",
        fun () ->
          let e = simple "abcde" [ w 1 "A" ] in
          update_set e [ w 1 "B" ];
          let destroyed =
            List.filter (String.starts_with ~prefix:"destroy ") !(e.events)
          in
          check "previous widget destroyed" (destroyed = [ "destroy A" ]) );
    ]
  in
  List.iter (fun (title, run) -> case title run) widget_tests;
  let mixed side_a side_b side_c =
    let e =
      simple "xy"
        [
          w ~side:side_a 1 "A";
          bw ~side:side_b ~inline_order:true 1 "B";
          w ~side:side_c 1 "C";
        ]
    in
    let a, c =
      match tags "strong" e with [ a; c ] -> (a, c) | _ -> assert false
    in
    match e.root.children with
    | [ before; block; after ] ->
        check "between the two enclosing lines"
          (is_child before a && is_child after c
          && block.id = (first (tags "hr" e)).id)
    | _ -> failwith "expected two lines around the block"
  in
  let mixed_widget_tests =
    [
      ( "can show inline and block widgets next to each other after a position",
        fun () -> mixed 1 2 3 );
      ( "can show inline and block widgets next to each other before a position",
        fun () -> mixed (-3) (-2) (-2) );
      ( "updates widgets when appropriate",
        fun () ->
          let e = simple "ab" [ point (Updatable.create "red") 1 ] in
          let node = first (tags "em" e) in
          update_set e [ point (Updatable.create "blue") 1 ];
          check "same handle" (has_node e node);
          eq "blue" (text node) );
    ]
  in
  List.iter (fun (title, run) -> case title run) mixed_widget_tests

let replace_cases () =
  let replacement_tests =
    [
      ( "omits replaced content",
        fun () ->
          let e = simple "foobar" [ replace 1 4 ] in
          eq "far" (text e.root) );
      ( "can replace across lines",
        fun () ->
          let e = simple "foo\nbar\nbaz\nbug" [ replace 1 14 ] in
          count_list 1 e.root.children;
          eq "fg" (text (first e.root.children)) );
      ( "draws replacement widgets",
        fun () ->
          let e = simple "foo\nbar\nbaz" [ word_replacement 6 9 "X" ] in
          eq "foobaXaz" (text e.root) );
      ( "can handle multiple overlapping replaced ranges",
        fun () ->
          let e =
            simple "foo\nbar\nbaz\nbug"
              [ replace 1 6; replace 6 9; replace 8 14 ]
          in
          count_list 1 e.root.children;
          eq "fg" (text (first e.root.children)) );
      ( "allows splitting a replaced range",
        fun () ->
          let e = simple "1234567890" [ replace 1 9 ] in
          update
            ~edits:[ edit 2 8 (Some "abcdef") ]
            ~decorate:(fun _ -> sets [ replace 1 3; replace 7 9 ])
            e;
          eq "1bcde0" (text (first e.root.children)) );
      ( "allows replacing a single replaced range with two adjacent ones",
        fun () ->
          let e = simple "1234567890" [ replace 1 9 ] in
          update
            ~edits:[ edit 2 8 (Some "cdefgh") ]
            ~decorate:(fun _ -> sets [ replace 1 5; replace 5 9 ])
            e;
          eq "10" (text (first e.root.children));
          let replacements =
            matching
              (fun node ->
                match node.content with
                | Some (Tile.Widget { value = None; block = false; _ }) -> true
                | _ -> false)
              e
          in
          count_list 2 replacements );
      ( "can handle changes inside replaced content",
        fun () ->
          let e = simple "abcdefghij" [ replace 2 8 ] in
          edit_one e 4 6 (Some "n");
          eq "abij" (text e.root) );
      ( "draws buffers around replacements",
        fun () ->
          let e =
            simple "12345"
              [
                word_replacement 0 1 "a";
                word_replacement 2 3 "b";
                word_replacement 4 5 "c";
              ]
          in
          eq "#a#2#b#4#c#" (text ~show_buffers:true e.root) );
      ( "properly handles marks growing to include replaced ranges",
        fun () ->
          let replacement = set [ word_replacement 4 5 "×" ] in
          let e =
            create
              ~decorations:[ replacement; Decoration.none ]
              (doc "1\n2\n3\n4")
          in
          update ~decorate:(fun _ -> [ replacement; set [ cls "a" 4 6 ] ]) e;
          update ~decorate:(fun _ -> [ replacement; set [ cls "a" 2 6 ] ]) e;
          count_list 1 (tags "strong" e) );
      ( "covers block ranges at the end of a replaced range",
        fun () ->
          let e =
            create
              ~decorations:
                [
                  set [ word_replacement ~block:true 4 5 "B" ];
                  set [ word_replacement 1 5 "F" ];
                ]
              (doc "1\n2\n3\n4")
          in
          count_list 1 (tags "strong" e) );
      ( "raises errors for replacing decorations from plugins if they cross \
         lines",
        fun () ->
          invalid
            "Decorations that replace line breaks may not be specified via \
             plugins" (fun () ->
              create
                ~allow_block:(fun _ -> false)
                ~decorations:(sets [ word_replacement 2 5 "ay" ])
                (doc "one\ntwo")) );
      ( "doesn't get confused by replaced ranges changing length",
        fun () ->
          let decorations doc =
            let len = State.Text.length doc in
            let mark = if len = 14 then 3 else 4 in
            sets [ replace 0 mark; replace (len - 3 - mark) (len - 3) ]
          in
          let doc = doc "## abc\n\n## abc" in
          let e = create ~decorations:(decorations doc) doc in
          update
            ~edits:[ edit 0 2 (Some "###"); edit 8 10 (Some "###") ]
            ~decorate:decorations e;
          count_list 3 (lines e) );
    ]
  in
  List.iter (fun (title, run) -> case title run) replacement_tests

let line_cases () =
  let l name = line ~attributes:[ ("class", name) ] in
  let expect e expected = check "line attributes" (line_classes e = expected) in
  let line_tests =
    [
      ( "adds line attributes",
        fun () ->
          let e =
            simple "abc\ndef\nghi" [ l "a" 0; l "b" 0; l "c" 1; l "d" 8 ]
          in
          expect e [ "a b"; ""; "d" ] );
      ( "updates when line attributes are added",
        fun () ->
          let a = l "a" 0 in
          let e = simple "foo\nbar" [ a ] in
          let identities () = List.map (fun n -> n.id) e.root.children in
          let old = identities () in
          update_set e [ a; l "b" 0; l "c" 4 ];
          expect e [ "a b"; "c" ];
          check "line handles retained" (old = identities ()) );
      ( "updates when line attributes are removed",
        fun () ->
          let a = l "a" 0 in
          let e = simple "foo\nbar" [ a; l "b" 0; l "c" 4 ] in
          update_set e [ a ];
          expect e [ "a"; "" ] );
      ( "handles line joining properly",
        fun () ->
          let e = simple "x\ny\nz" [ l "a" 0; l "b" 2; l "c" 4 ] in
          edit_one e 1 4 None;
          expect e [ "a" ] );
      ( "handles line splitting properly",
        fun () ->
          let e = simple "abc" [ l "a" 0 ] in
          edit_one e 1 2 (Some "\n");
          expect e [ "a"; "" ] );
      ( "can handle insertion",
        fun () ->
          let e = simple "x\ny\nz" [ l "a" 2; l "b" 4 ] in
          edit_one e 2 2 (Some "hi");
          expect e [ ""; "a"; "b" ] );
    ]
  in
  List.iter (fun (title, run) -> case title run) line_tests

let block_cases () =
  let expect e groups =
    let show groups = String.concat "|" (List.map (String.concat ",") groups) in
    eq (show groups) (show (widget_groups e))
  in
  let block_tests =
    [
      ( "draws block widgets in the right place",
        fun () ->
          let e =
            simple "foo\nbar"
              [
                bw 0 "A";
                bw ~side:1 3 "B";
                bw ~side:2 3 "C";
                bw ~side:(-2) 4 "D";
                bw 4 "E";
                bw ~side:1 7 "F";
              ]
          in
          expect e [ [ "A" ]; [ "B"; "C"; "D"; "E" ]; [ "F" ] ] );
      ( "adds widgets when they appear",
        fun () ->
          let y = bw ~side:1 7 "Y" in
          let e = simple "foo\nbar" [ y ] in
          update_set e [ bw 0 "X"; y; bw ~side:2 7 "Z" ];
          expect e [ [ "X" ]; []; [ "Y"; "Z" ] ] );
      ( "removes widgets when they vanish",
        fun () ->
          let a = bw 0 "A" and c = bw 4 "C" in
          let e =
            simple "foo\nbar" [ a; bw ~side:1 3 "B"; c; bw ~side:1 7 "D" ]
          in
          expect e [ [ "A" ]; [ "B"; "C" ]; [ "D" ] ];
          update_set e [ a; c ];
          expect e [ [ "A" ]; [ "C" ]; [] ] );
      ( "draws block ranges",
        fun () ->
          let e = simple "one\ntwo\nthr\nfou" [ br 4 11 "A" ] in
          expect e [ []; [ "A" ]; [] ] );
      ( "can add widgets at the end and start of the doc",
        fun () ->
          let e = simple "one\ntwo" [] in
          update_set e [ bw 0 "X"; bw ~side:1 7 "Y" ];
          expect e [ [ "X" ]; []; [ "Y" ] ] );
      ( "can add widgets around inner lines",
        fun () ->
          let e = simple "one\ntwo" [] in
          update_set e [ bw ~side:1 3 "X"; bw 4 "Y" ];
          expect e [ []; [ "X"; "Y" ]; [] ] );
      ( "can replace an empty line with a range",
        fun () ->
          let e = simple "one\n\ntwo" [ br 4 4 "A" ] in
          expect e [ []; [ "A" ]; [] ] );
      ( "can put a block range in the middle of a line",
        fun () ->
          let x = br 2 3 "X" in
          let e = simple "hello" [ x ] in
          expect e [ []; [ "X" ]; [] ];
          let add pos text =
            update
              ~edits:[ edit pos (pos + 1) (Some text) ]
              ~decorate:(fun _ -> sets [ x; x ])
              e;
            expect e [ []; [ "X" ]; [] ]
          in
          add 1 "u";
          add 3 "i" );
      ( "can draw a block range that partially overlaps with a collapsed range",
        fun () ->
          let e = simple "hello" [ word_replacement 0 3 "X"; br 1 4 "Y" ] in
          expect e [ []; [ "Y" ]; [] ];
          check "visible inline replacement" (tags "strong" e <> []) );
      ( "doesn't redraw unchanged widgets",
        fun () ->
          let a = bw 0 "A" in
          let e = simple "foo\nbar" [ a; bw ~side:1 7 "B" ] in
          let previous = List.map (fun n -> n.id) (tags "hr" e) in
          update_set e [ a; bw ~side:1 7 "B" ];
          expect e [ [ "A" ]; []; [ "B" ] ];
          check "handle identity"
            (previous = List.map (fun n -> n.id) (tags "hr" e)) );
      ( "does redraw changed widgets",
        fun () ->
          let a = bw 0 "A" in
          let e = simple "foo\nbar" [ a; bw ~side:1 7 "B" ] in
          update_set e [ a; bw ~side:1 7 "C" ];
          expect e [ [ "A" ]; []; [ "C" ] ] );
      ( "allows splitting a block widget",
        fun () ->
          let e = simple "1234567890" [ br 1 9 "X" ] in
          update
            ~edits:[ edit 2 8 (Some "abcdef") ]
            ~decorate:(fun _ -> sets [ br 1 3 "X"; br 7 9 "X" ])
            e;
          expect e [ []; [ "X" ]; [ "X" ]; [] ] );
      ( "block replacements cover inline widgets but not block widgets on \
         their sides",
        fun () ->
          let e =
            simple "1\n2\n3"
              [
                br 2 3 "X";
                w ~side:(-1) 2 "I1";
                w ~side:1 3 "I1";
                bw 2 "B1";
                bw ~side:1 3 "B2";
              ]
          in
          count_list 0 (tags "strong" e);
          expect e [ []; [ "B1"; "X"; "B2" ]; [] ] );
      ( "block replacements cover inline replacements at their sides",
        fun () ->
          let e =
            simple "1\n234\n5"
              [
                br 2 5 "X";
                word_replacement ~inclusive:true 2 3 "I1";
                word_replacement ~inclusive:true 4 5 "I1";
              ]
          in
          count_list 0 (tags "strong" e) );
      ( "doesn't draw replaced lines even when decorated",
        fun () ->
          let e =
            simple "1\n234\n5" [ br 2 5 "X"; line ~class_name:"line" 2 ]
          in
          check "no decorated line" (not (List.mem "line" (line_classes e))) );
      ( "draws lines around non-inclusive block widgets",
        fun () ->
          let e =
            simple "1\n23\n4"
              [
                br ~inclusive:false 0 1 "X";
                br ~inclusive:false 2 4 "Y";
                br ~inclusive:false 5 6 "Z";
              ]
          in
          count_list 6 (lines e) );
      ( "raises an error when providing block widgets from plugins",
        fun () ->
          invalid "Block decorations may not be specified via plugins"
            (fun () ->
              create
                ~allow_block:(fun _ -> false)
                ~decorations:(sets [ br 1 2 "oh" ])
                (doc "abc")) );
    ]
  in
  List.iter (fun (title, run) -> case title run) block_tests

let wrapper_cases () =
  let module Wrapper = Tile.Block_wrapper in
  let wrapper tag_name = Wrapper.create ~tag_name () in
  let section = wrapper "section" and navigation = wrapper "navigation" in
  let range wrap from to_ = Wrapper.range wrap ~from ~to_ () in
  let with_wrappers input ranges =
    create ~wrappers:[ Wrapper.set ~sort:true ranges ] (doc input)
  in
  let expect e markup = eq markup (html e.root) in
  let wrapper_tests =
    [
      ( "can wrap a line",
        fun () ->
          let e = with_wrappers "a\nb\nc" [ range section 2 2 ] in
          expect e "<div>a</div><section><div>b</div></section><div>c</div>" );
      ( "can wrap multiple lines",
        fun () ->
          let e = with_wrappers "a\nb\nc" [ range section 0 2 ] in
          expect e "<section><div>a</div><div>b</div></section><div>c</div>" );
      ( "only takes effect at the start of a line",
        fun () ->
          let e = with_wrappers "ab\ncd" [ range section 1 1 ] in
          count_list 0 (tags "section" e) );
      ( "can nest wrappers",
        fun () ->
          let e =
            with_wrappers "a\nb\nc" [ range navigation 0 5; range section 2 2 ]
          in
          expect e
            "<navigation><div>a</div><section><div>b</div></section><div>c</div></navigation>";
          edit_one e 2 2 (Some "?");
          expect e
            "<navigation><div>a</div><section><div>?b</div></section><div>c</div></navigation>"
      );
      ( "uses precedence to determine nesting order",
        fun () ->
          let e =
            create
              ~wrappers:
                [
                  Wrapper.set [ range navigation 0 8 ];
                  Wrapper.set [ range section 3 5 ];
                ]
              (doc "ab\ncd\nef")
          in
          expect e
            "<navigation><div>ab</div></navigation><section><navigation><div>cd</div></navigation></section><navigation><div>ef</div></navigation>"
      );
      ( "uses rank to determine nesting order within a source",
        fun () ->
          let named rank tag_name =
            range (Wrapper.create ~rank ~tag_name ()) 2 3
          in
          let e =
            with_wrappers "a\nb\nc"
              [ named 2 "wrap-a"; named 1 "wrap-b"; named 3 "wrap-c" ]
          in
          expect e
            "<div>a</div><wrap-c><wrap-a><wrap-b><div>b</div></wrap-b></wrap-a></wrap-c><div>c</div>"
      );
      ( "doesn't join individual wrappers",
        fun () ->
          let e =
            with_wrappers "a\nb\nc" [ range navigation 0 5; range section 2 2 ]
          in
          expect e
            "<navigation><div>a</div><section><div>b</div></section><div>c</div></navigation>"
      );
      ( "can handle changes in wrappers",
        fun () ->
          let e =
            with_wrappers "ab\ncd\nef"
              [ range navigation 0 8; range section 3 5 ]
          in
          update ~edits:[ edit 0 1 None; edit 3 3 (Some "."); edit 4 7 None ] e;
          expect e
            "<navigation><div>b</div><section><div>.cf</div></section></navigation>"
      );
      ( "can handle replacements at end of wrappers",
        fun () ->
          let e = with_wrappers "ab\ncd\nef" [ range section 0 5 ] in
          edit_one e 4 7 None;
          expect e "<section><div>ab</div><div>cf</div></section>" );
      ( "can skip large distances correctly",
        fun () ->
          let e =
            create
              ~wrappers:[ Wrapper.set [ range section 0 24000 ] ]
              ~decorations:(sets [ replace 1 23999 ])
              (doc (Test_draw.repeat 12000 "-\n"))
          in
          expect e "<section><div>-<span></span></div><div><br></div></section>"
      );
    ]
  in
  List.iter (fun (title, run) -> case title run) wrapper_tests

let random_marks () =
  let next = Test_draw.random 0x1ac7 in
  let initial = "abcd efgh ijkl mnopq rstu vwxy z" in
  let e = simple initial [] in
  let expected input ranges =
    let out = Buffer.create (String.length input * 2) in
    let open_tag (_, _, tag) = Buffer.add_string out ("<" ^ tag ^ ">") in
    let close_tag (_, _, tag) = Buffer.add_string out ("</" ^ tag ^ ">") in
    let rec change before after =
      match (before, after) with
      | a :: before, b :: after when a = b -> change before after
      | _ ->
          List.iter close_tag (List.rev before);
          List.iter open_tag after
    in
    let active = ref [] in
    for pos = 0 to String.length input do
      let now =
        List.filter (fun (from, to_, _) -> from <= pos && pos < to_) ranges
        |> List.sort (fun (from_a, to_a, _) (from_b, to_b, _) ->
            let ends = Int.compare to_b to_a in
            if ends = 0 then Int.compare from_a from_b else ends)
      in
      change !active now;
      active := now;
      if pos < String.length input then Buffer.add_char out input.[pos]
    done;
    "<div>" ^ Buffer.contents out ^ "</div>"
  in
  let input = ref initial in
  for _ = 1 to 50 do
    let edits =
      if next 5 >= 3 then []
      else
        let len = String.length !input in
        let from = next (len - 3) in
        let to_ = from + next (min 3 (len - from)) in
        let insert = String.make (next 4) '#' in
        input :=
          String.sub !input 0 from ^ insert ^ String.sub !input to_ (len - to_);
        [ edit from to_ (Some insert) ]
    in
    let len = String.length !input in
    let ranges =
      List.init (next 3) (fun index ->
          let from = next (len - 3) in
          let to_ = from + 1 + next (len - 1 - from) in
          (from, to_, String.make 1 (Char.chr (97 + index))))
      |> List.fold_left
           (fun ranges ((from, to_, _) as range) ->
             if
               List.exists
                 (fun (start, stop, _) -> start = from && stop = to_)
                 ranges
             then ranges
             else range :: ranges)
           []
    in
    update ~edits
      ~decorate:(fun _ ->
        sets (List.map (fun (from, to_, tag) -> tagged tag from to_) ranges))
      e;
    eq (expected !input ranges) (line_html e)
  done

let run () =
  mark_cases ();
  let random_mark_tests =
    [ ("properly handles random decorations and changes", random_marks) ]
  in
  List.iter (fun (title, run) -> case title run) random_mark_tests;
  widget_cases ();
  replace_cases ();
  line_cases ();
  block_cases ();
  wrapper_cases ()
