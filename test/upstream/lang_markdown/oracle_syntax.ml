(* Tree shapes and UTF-16 spans from @codemirror/lang-markdown 6.5.3
   (7c1d1986d689b603d4e65e2b578a008321e764b4), @lezer/markdown 1.8.2, and
   @codemirror/lang-html 6.4.12. Only the editing test inputs are included.
   The HTML fixture preserves the overlay mount and its language-data facet. *)

module Language = Codemirror_ml_language.Language
open Lezer_common

type language = Markdown | Foreign

let markdown_data = Language.define_language_facet ()
let foreign_data = Language.define_language_facet ()
let node_types = Hashtbl.create 24

let node_type language name =
  match Hashtbl.find_opt node_types (language, name) with
  | Some node_type -> node_type
  | None ->
      let props =
        match language with
        | None -> []
        | Some language ->
            let data =
              match language with
              | Markdown -> markdown_data
              | Foreign -> foreign_data
            in
            [
              Node_type.Binding
                (Node_prop.bind Language.language_data_prop data);
            ]
      in
      let node_type =
        Node_type.define ~name ~top:(Option.is_some language) ~props
          (Hashtbl.length node_types + 1)
      in
      Hashtbl.add node_types (language, name) node_type;
      node_type

let shape language name from to_ children =
  let children =
    Array.of_list
      (List.map (fun (pos, child) -> (pos - from, Tree.Node child)) children)
  in
  (from, Tree.make (node_type language name) children ~length:(to_ - from))

let leaf name from to_ = shape None name from to_ []
let branch = shape None
let top language = shape (Some language)
let foreign_parser = Parser_id.create ()

let mount (from, tree) (_, nested) overlay bracketed =
  let overlay =
    Option.map (List.map (fun (from, to_) -> Range.make ~from ~to_)) overlay
  in
  ( from,
    Tree.with_prop tree Tree.mounted
      { tree = nested; overlay; parser = foreign_parser; bracketed } )

let fixture_trees =
  [
    ( "A **🧪word** tail",
      top Markdown "Document" 0 17
        [
          branch "Paragraph" 0 17
            [
              branch "StrongEmphasis" 2 12
                [ leaf "EmphasisMark" 2 4; leaf "EmphasisMark" 10 12 ];
            ];
        ] );
    ( "A [word](https://example.org) tail",
      top Markdown "Document" 0 34
        [
          branch "Paragraph" 0 34
            [
              branch "Link" 2 29
                [
                  leaf "LinkMark" 2 3;
                  leaf "LinkMark" 7 8;
                  leaf "LinkMark" 8 9;
                  leaf "URL" 9 28;
                  leaf "LinkMark" 28 29;
                ];
            ];
        ] );
    ("one", top Markdown "Document" 0 3 [ leaf "Paragraph" 0 3 ]);
    ( "- <div>",
      top Markdown "Document" 0 7
        [
          branch "BulletList" 0 7
            [
              branch "ListItem" 0 7
                [
                  leaf "ListMark" 0 1;
                  mount (leaf "HTMLBlock" 2 7)
                    (top Foreign "Document" 0 5
                       [
                         branch "Element" 0 5
                           [
                             branch "OpenTag" 0 5
                               [
                                 leaf "StartTag" 0 1;
                                 leaf "TagName" 1 4;
                                 leaf "EndTag" 4 5;
                               ];
                           ];
                       ])
                    (Some [ (0, 5) ])
                    false;
                ];
            ];
        ] );
    ( "> one",
      top Markdown "Document" 0 5
        [
          branch "Blockquote" 0 5 [ leaf "QuoteMark" 0 1; leaf "Paragraph" 2 5 ];
        ] );
    ( "> one\n>\n> ",
      top Markdown "Document" 0 10
        [
          branch "Blockquote" 0 10
            [
              leaf "QuoteMark" 0 1;
              leaf "Paragraph" 2 5;
              leaf "QuoteMark" 6 7;
              leaf "QuoteMark" 8 9;
            ];
        ] );
    ( "> > one\n> >\n> > ",
      top Markdown "Document" 0 16
        [
          branch "Blockquote" 0 16
            [
              leaf "QuoteMark" 0 1;
              branch "Blockquote" 2 16
                [
                  leaf "QuoteMark" 2 3;
                  leaf "Paragraph" 4 7;
                  leaf "QuoteMark" 8 9;
                  leaf "QuoteMark" 10 11;
                  leaf "QuoteMark" 12 13;
                  leaf "QuoteMark" 14 15;
                ];
            ];
        ] );
    ( "> > one",
      top Markdown "Document" 0 7
        [
          branch "Blockquote" 0 7
            [
              leaf "QuoteMark" 0 1;
              branch "Blockquote" 2 7
                [ leaf "QuoteMark" 2 3; leaf "Paragraph" 4 7 ];
            ];
        ] );
    ( ">>one",
      top Markdown "Document" 0 5
        [
          branch "Blockquote" 0 5
            [
              leaf "QuoteMark" 0 1;
              branch "Blockquote" 1 5
                [ leaf "QuoteMark" 1 2; leaf "Paragraph" 2 5 ];
            ];
        ] );
    ( " - one",
      top Markdown "Document" 0 6
        [
          branch "BulletList" 0 6
            [
              branch "ListItem" 0 6
                [ leaf "ListMark" 1 2; leaf "Paragraph" 3 6 ];
            ];
        ] );
    ( " *  one",
      top Markdown "Document" 0 7
        [
          branch "BulletList" 0 7
            [
              branch "ListItem" 0 7
                [ leaf "ListMark" 1 2; leaf "Paragraph" 4 7 ];
            ];
        ] );
    ( "+ one",
      top Markdown "Document" 0 5
        [
          branch "BulletList" 0 5
            [
              branch "ListItem" 0 5
                [ leaf "ListMark" 0 1; leaf "Paragraph" 2 5 ];
            ];
        ] );
    ( " 1. one",
      top Markdown "Document" 0 7
        [
          branch "OrderedList" 0 7
            [
              branch "ListItem" 0 7
                [ leaf "ListMark" 1 3; leaf "Paragraph" 4 7 ];
            ];
        ] );
    ( "2)  one",
      top Markdown "Document" 0 7
        [
          branch "OrderedList" 0 7
            [
              branch "ListItem" 0 7
                [ leaf "ListMark" 0 2; leaf "Paragraph" 4 7 ];
            ];
        ] );
    ( "> - one",
      top Markdown "Document" 0 7
        [
          branch "Blockquote" 0 7
            [
              leaf "QuoteMark" 0 1;
              branch "BulletList" 2 7
                [
                  branch "ListItem" 2 7
                    [ leaf "ListMark" 2 3; leaf "Paragraph" 4 7 ];
                ];
            ];
        ] );
    ( "> one\n\n- two",
      top Markdown "Document" 0 12
        [
          branch "Blockquote" 0 5 [ leaf "QuoteMark" 0 1; leaf "Paragraph" 2 5 ];
          branch "BulletList" 7 12
            [
              branch "ListItem" 7 12
                [ leaf "ListMark" 7 8; leaf "Paragraph" 9 12 ];
            ];
        ] );
    ( " - one\n    1. two",
      top Markdown "Document" 0 17
        [
          branch "BulletList" 0 17
            [
              branch "ListItem" 0 17
                [
                  leaf "ListMark" 1 2;
                  leaf "Paragraph" 3 6;
                  branch "OrderedList" 10 17
                    [
                      branch "ListItem" 10 17
                        [ leaf "ListMark" 11 13; leaf "Paragraph" 14 17 ];
                    ];
                ];
            ];
        ] );
    ( " - one\n   > quoted",
      top Markdown "Document" 0 18
        [
          branch "BulletList" 0 18
            [
              branch "ListItem" 0 18
                [
                  leaf "ListMark" 1 2;
                  leaf "Paragraph" 3 6;
                  branch "Blockquote" 10 18
                    [ leaf "QuoteMark" 10 11; leaf "Paragraph" 12 18 ];
                ];
            ];
        ] );
    ( ">  ",
      top Markdown "Document" 0 3
        [ branch "Blockquote" 0 3 [ leaf "QuoteMark" 0 1 ] ] );
    ( " - one\n - ",
      top Markdown "Document" 0 10
        [
          branch "BulletList" 0 10
            [
              branch "ListItem" 0 6
                [ leaf "ListMark" 1 2; leaf "Paragraph" 3 6 ];
              branch "ListItem" 7 10 [ leaf "ListMark" 8 9 ];
            ];
        ] );
    ( " - one\n\n - two",
      top Markdown "Document" 0 14
        [
          branch "BulletList" 0 14
            [
              branch "ListItem" 0 6
                [ leaf "ListMark" 1 2; leaf "Paragraph" 3 6 ];
              branch "ListItem" 8 14
                [ leaf "ListMark" 9 10; leaf "Paragraph" 11 14 ];
            ];
        ] );
    ( " - one\n - two",
      top Markdown "Document" 0 13
        [
          branch "BulletList" 0 13
            [
              branch "ListItem" 0 6
                [ leaf "ListMark" 1 2; leaf "Paragraph" 3 6 ];
              branch "ListItem" 7 13
                [ leaf "ListMark" 8 9; leaf "Paragraph" 10 13 ];
            ];
        ] );
    ( " - one\n - two\n - ",
      top Markdown "Document" 0 17
        [
          branch "BulletList" 0 17
            [
              branch "ListItem" 0 6
                [ leaf "ListMark" 1 2; leaf "Paragraph" 3 6 ];
              branch "ListItem" 7 13
                [ leaf "ListMark" 8 9; leaf "Paragraph" 10 13 ];
              branch "ListItem" 14 17 [ leaf "ListMark" 15 16 ];
            ];
        ] );
    ( " - one\n\n - ",
      top Markdown "Document" 0 11
        [
          branch "BulletList" 0 11
            [
              branch "ListItem" 0 6
                [ leaf "ListMark" 1 2; leaf "Paragraph" 3 6 ];
              branch "ListItem" 8 11 [ leaf "ListMark" 9 10 ];
            ];
        ] );
    ( " - ",
      top Markdown "Document" 0 3
        [
          branch "BulletList" 0 3
            [ branch "ListItem" 0 3 [ leaf "ListMark" 1 2 ] ];
        ] );
    ( " 1. one\n 2. ",
      top Markdown "Document" 0 12
        [
          branch "OrderedList" 0 12
            [
              branch "ListItem" 0 7
                [ leaf "ListMark" 1 3; leaf "Paragraph" 4 7 ];
              branch "ListItem" 8 12 [ leaf "ListMark" 9 11 ];
            ];
        ] );
    ( "> 1. one\n> 2. ",
      top Markdown "Document" 0 14
        [
          branch "Blockquote" 0 14
            [
              leaf "QuoteMark" 0 1;
              branch "OrderedList" 2 14
                [
                  branch "ListItem" 2 8
                    [ leaf "ListMark" 2 4; leaf "Paragraph" 5 8 ];
                  leaf "QuoteMark" 9 10;
                  branch "ListItem" 11 14 [ leaf "ListMark" 11 13 ];
                ];
            ];
        ] );
    ( "> 1. one\n>\n> 2. two",
      top Markdown "Document" 0 19
        [
          branch "Blockquote" 0 19
            [
              leaf "QuoteMark" 0 1;
              branch "OrderedList" 2 19
                [
                  branch "ListItem" 2 10
                    [
                      leaf "ListMark" 2 4;
                      leaf "Paragraph" 5 8;
                      leaf "QuoteMark" 9 10;
                    ];
                  leaf "QuoteMark" 11 12;
                  branch "ListItem" 13 19
                    [ leaf "ListMark" 13 15; leaf "Paragraph" 16 19 ];
                ];
            ];
        ] );
    ( "1. one\n2. two",
      top Markdown "Document" 0 13
        [
          branch "OrderedList" 0 13
            [
              branch "ListItem" 0 6
                [ leaf "ListMark" 0 2; leaf "Paragraph" 3 6 ];
              branch "ListItem" 7 13
                [ leaf "ListMark" 7 9; leaf "Paragraph" 10 13 ];
            ];
        ] );
    ( "1. one\n\n2. \n\n3. three",
      top Markdown "Document" 0 21
        [
          branch "OrderedList" 0 21
            [
              branch "ListItem" 0 6
                [ leaf "ListMark" 0 2; leaf "Paragraph" 3 6 ];
              branch "ListItem" 8 11 [ leaf "ListMark" 8 10 ];
              branch "ListItem" 13 21
                [ leaf "ListMark" 13 15; leaf "Paragraph" 16 21 ];
            ];
        ] );
    ( "1. one\n2. two\n3. three\n1. four",
      top Markdown "Document" 0 30
        [
          branch "OrderedList" 0 30
            [
              branch "ListItem" 0 6
                [ leaf "ListMark" 0 2; leaf "Paragraph" 3 6 ];
              branch "ListItem" 7 13
                [ leaf "ListMark" 7 9; leaf "Paragraph" 10 13 ];
              branch "ListItem" 14 22
                [ leaf "ListMark" 14 16; leaf "Paragraph" 17 22 ];
              branch "ListItem" 23 30
                [ leaf "ListMark" 23 25; leaf "Paragraph" 26 30 ];
            ];
        ] );
    ( "- a\nbc",
      top Markdown "Document" 0 6
        [
          branch "BulletList" 0 6
            [
              branch "ListItem" 0 6
                [ leaf "ListMark" 0 1; leaf "Paragraph" 2 6 ];
            ];
        ] );
    ( "1. a\nb c",
      top Markdown "Document" 0 8
        [
          branch "OrderedList" 0 8
            [
              branch "ListItem" 0 8
                [ leaf "ListMark" 0 2; leaf "Paragraph" 3 8 ];
            ];
        ] );
    ( "- a\n  b",
      top Markdown "Document" 0 7
        [
          branch "BulletList" 0 7
            [
              branch "ListItem" 0 7
                [ leaf "ListMark" 0 1; leaf "Paragraph" 2 7 ];
            ];
        ] );
    ( "- hello\nhello",
      top Markdown "Document" 0 13
        [
          branch "BulletList" 0 13
            [
              branch "ListItem" 0 13
                [ leaf "ListMark" 0 1; leaf "Paragraph" 2 13 ];
            ];
        ] );
    ( "1. a\n\n   1. b\n\n   2. ",
      top Markdown "Document" 0 21
        [
          branch "OrderedList" 0 21
            [
              branch "ListItem" 0 21
                [
                  leaf "ListMark" 0 2;
                  leaf "Paragraph" 3 4;
                  branch "OrderedList" 9 21
                    [
                      branch "ListItem" 9 13
                        [ leaf "ListMark" 9 11; leaf "Paragraph" 12 13 ];
                      branch "ListItem" 18 21 [ leaf "ListMark" 18 20 ];
                    ];
                ];
            ];
        ] );
    ( "1. a\n\n   1. b\n\n   2. \n\n2. d",
      top Markdown "Document" 0 27
        [
          branch "OrderedList" 0 27
            [
              branch "ListItem" 0 21
                [
                  leaf "ListMark" 0 2;
                  leaf "Paragraph" 3 4;
                  branch "OrderedList" 9 21
                    [
                      branch "ListItem" 9 13
                        [ leaf "ListMark" 9 11; leaf "Paragraph" 12 13 ];
                      branch "ListItem" 18 21 [ leaf "ListMark" 18 20 ];
                    ];
                ];
              branch "ListItem" 23 27
                [ leaf "ListMark" 23 25; leaf "Paragraph" 26 27 ];
            ];
        ] );
    ( "1. x\n2. y",
      top Markdown "Document" 0 9
        [
          branch "OrderedList" 0 9
            [
              branch "ListItem" 0 4
                [ leaf "ListMark" 0 2; leaf "Paragraph" 3 4 ];
              branch "ListItem" 5 9
                [ leaf "ListMark" 5 7; leaf "Paragraph" 8 9 ];
            ];
        ] );
    ( "- ```foo",
      top Markdown "Document" 0 8
        [
          branch "BulletList" 0 8
            [
              branch "ListItem" 0 8
                [
                  leaf "ListMark" 0 1;
                  branch "FencedCode" 2 8
                    [ leaf "CodeMark" 2 5; leaf "CodeInfo" 5 8 ];
                ];
            ];
        ] );
    ( "> - ```foo",
      top Markdown "Document" 0 10
        [
          branch "Blockquote" 0 10
            [
              leaf "QuoteMark" 0 1;
              branch "BulletList" 2 10
                [
                  branch "ListItem" 2 10
                    [
                      leaf "ListMark" 2 3;
                      branch "FencedCode" 4 10
                        [ leaf "CodeMark" 4 7; leaf "CodeInfo" 7 10 ];
                    ];
                ];
            ];
        ] );
    ( "- [ ] item 1\n  - [ ] item 1.1",
      top Markdown "Document" 0 29
        [
          branch "BulletList" 0 29
            [
              branch "ListItem" 0 29
                [
                  leaf "ListMark" 0 1;
                  leaf "Paragraph" 2 12;
                  branch "BulletList" 15 29
                    [
                      branch "ListItem" 15 29
                        [ leaf "ListMark" 15 16; leaf "Paragraph" 17 29 ];
                    ];
                ];
            ];
        ] );
    ( "- [ ] item 1\n  - [ ] item 1.1\n    - [ ] item 1.1.1",
      top Markdown "Document" 0 50
        [
          branch "BulletList" 0 50
            [
              branch "ListItem" 0 50
                [
                  leaf "ListMark" 0 1;
                  leaf "Paragraph" 2 12;
                  branch "BulletList" 15 50
                    [
                      branch "ListItem" 15 50
                        [
                          leaf "ListMark" 15 16;
                          leaf "Paragraph" 17 29;
                          branch "BulletList" 34 50
                            [
                              branch "ListItem" 34 50
                                [
                                  leaf "ListMark" 34 35; leaf "Paragraph" 36 50;
                                ];
                            ];
                        ];
                    ];
                ];
            ];
        ] );
    ( " - one\n\t- two",
      top Markdown "Document" 0 13
        [
          branch "BulletList" 0 13
            [
              branch "ListItem" 0 13
                [
                  leaf "ListMark" 1 2;
                  leaf "Paragraph" 3 6;
                  branch "BulletList" 8 13
                    [
                      branch "ListItem" 8 13
                        [ leaf "ListMark" 8 9; leaf "Paragraph" 10 13 ];
                    ];
                ];
            ];
        ] );
    ("one\n", top Markdown "Document" 0 4 [ leaf "Paragraph" 0 3 ]);
    ( "> ",
      top Markdown "Document" 0 2
        [ branch "Blockquote" 0 2 [ leaf "QuoteMark" 0 1 ] ] );
    ( "> > ",
      top Markdown "Document" 0 4
        [
          branch "Blockquote" 0 4
            [
              leaf "QuoteMark" 0 1;
              branch "Blockquote" 2 4 [ leaf "QuoteMark" 2 3 ];
            ];
        ] );
    ( ">   ",
      top Markdown "Document" 0 4
        [ branch "Blockquote" 0 4 [ leaf "QuoteMark" 0 1 ] ] );
    ( "> - one\n> -    ",
      top Markdown "Document" 0 15
        [
          branch "Blockquote" 0 15
            [
              leaf "QuoteMark" 0 1;
              branch "BulletList" 2 15
                [
                  branch "ListItem" 2 7
                    [ leaf "ListMark" 2 3; leaf "Paragraph" 4 7 ];
                  leaf "QuoteMark" 8 9;
                  branch "ListItem" 10 15 [ leaf "ListMark" 10 11 ];
                ];
            ];
        ] );
    ( " - one\n   ",
      top Markdown "Document" 0 10
        [
          branch "BulletList" 0 6
            [
              branch "ListItem" 0 6
                [ leaf "ListMark" 1 2; leaf "Paragraph" 3 6 ];
            ];
        ] );
    ( "- one\n    - two\n      ",
      top Markdown "Document" 0 22
        [
          branch "BulletList" 0 15
            [
              branch "ListItem" 0 15
                [
                  leaf "ListMark" 0 1;
                  leaf "Paragraph" 2 5;
                  branch "BulletList" 8 15
                    [
                      branch "ListItem" 8 15
                        [ leaf "ListMark" 10 11; leaf "Paragraph" 12 15 ];
                    ];
                ];
            ];
        ] );
    ( "1. one\n2. ",
      top Markdown "Document" 0 10
        [
          branch "OrderedList" 0 10
            [
              branch "ListItem" 0 6
                [ leaf "ListMark" 0 2; leaf "Paragraph" 3 6 ];
              branch "ListItem" 7 10 [ leaf "ListMark" 7 9 ];
            ];
        ] );
    ( " > - ",
      top Markdown "Document" 0 5
        [
          branch "Blockquote" 1 5
            [
              leaf "QuoteMark" 1 2;
              branch "BulletList" 3 5
                [ branch "ListItem" 3 5 [ leaf "ListMark" 3 4 ] ];
            ];
        ] );
    ( "> \n> \n> ",
      top Markdown "Document" 0 8
        [
          branch "Blockquote" 0 8
            [ leaf "QuoteMark" 0 1; leaf "QuoteMark" 3 4; leaf "QuoteMark" 6 7 ];
        ] );
    ( "- Foo\n-\n  Welcome",
      top Markdown "Document" 0 17
        [
          branch "BulletList" 0 17
            [
              branch "ListItem" 0 5
                [ leaf "ListMark" 0 1; leaf "Paragraph" 2 5 ];
              branch "ListItem" 6 17
                [ leaf "ListMark" 6 7; leaf "Paragraph" 10 17 ];
            ];
        ] );
    ( "- \na b",
      top Markdown "Document" 0 6
        [
          branch "BulletList" 0 2
            [ branch "ListItem" 0 2 [ leaf "ListMark" 0 1 ] ];
          leaf "Paragraph" 3 6;
        ] );
    ( "  - one\n  - ",
      top Markdown "Document" 0 12
        [
          branch "BulletList" 0 12
            [
              branch "ListItem" 0 7
                [ leaf "ListMark" 2 3; leaf "Paragraph" 4 7 ];
              branch "ListItem" 8 12 [ leaf "ListMark" 10 11 ];
            ];
        ] );
    ( "> q\nrst",
      top Markdown "Document" 0 7
        [
          branch "Blockquote" 0 7 [ leaf "QuoteMark" 0 1; leaf "Paragraph" 2 7 ];
        ] );
  ]

let language doc =
  let doc = Input.Text.to_wtf8 doc in
  let _, tree =
    match List.assoc_opt doc fixture_trees with
    | Some shape -> shape
    | None -> failwith (Printf.sprintf "Missing pinned syntax for %S" doc)
  in
  let parser =
    Parser.create (fun input _fragments _ranges ->
        let length = Input.length input in
        let actual =
          Input.read input ~from:0 ~to_:length |> Input.Text.to_wtf8
        in
        if actual <> doc then
          failwith
            (Printf.sprintf "Unexpected parser input %S, expected %S" actual doc);
        Partial_parse.create
          ~advance:(fun () -> Partial_parse.Done tree)
          ~parsed_pos:(fun () -> length)
          ~stop_at:(fun _ -> ()))
  in
  Language.create ~name:"markdown" markdown_data parser
