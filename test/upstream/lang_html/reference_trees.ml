(* Syntax snapshots from @codemirror/lang-html 6.4.12,
   @lezer/html 1.3.13 and @lezer/common 1.5.7. Node spans are UTF-16. *)

type node = N of int * string * int * int * node list

let node id name from to_ children = N (id, name, from, to_, children)
let leaf id name from to_ = node id name from to_ []

let snapshots =
  [
    ("<", node 16 "Document" 0 1 [ leaf 14 "IncompleteTag" 0 1 ]);
    ("", node 16 "Document" 0 0 [ leaf 0 "⚠" 0 0 ]);
    ( "<body>",
      node 16 "Document" 0 6
        [
          node 21 "Element" 0 6
            [
              node 37 "OpenTag" 0 6
                [
                  leaf 6 "StartTag" 0 1;
                  leaf 23 "TagName" 1 5;
                  leaf 4 "EndTag" 5 6;
                ];
            ];
        ] );
    ( "<body f",
      node 16 "Document" 0 7
        [
          node 21 "Element" 0 7
            [
              node 37 "OpenTag" 0 7
                [
                  leaf 6 "StartTag" 0 1;
                  leaf 23 "TagName" 1 5;
                  node 24 "Attribute" 6 7 [ leaf 25 "AttributeName" 6 7 ];
                  leaf 0 "⚠" 7 7;
                ];
            ];
        ] );
    ( "<body ",
      node 16 "Document" 0 6
        [
          node 21 "Element" 0 6
            [
              node 37 "OpenTag" 0 6
                [ leaf 6 "StartTag" 0 1; leaf 23 "TagName" 1 5; leaf 0 "⚠" 6 6 ];
            ];
        ] );
    ( "<form method=",
      node 16 "Document" 0 13
        [
          node 21 "Element" 0 13
            [
              node 37 "OpenTag" 0 13
                [
                  leaf 6 "StartTag" 0 1;
                  leaf 23 "TagName" 1 5;
                  node 24 "Attribute" 6 13
                    [
                      leaf 25 "AttributeName" 6 12;
                      leaf 26 "Is" 12 13;
                      leaf 0 "⚠" 13 13;
                    ];
                  leaf 0 "⚠" 13 13;
                ];
            ];
        ] );
    ( "<form lang=en method=",
      node 16 "Document" 0 21
        [
          node 21 "Element" 0 21
            [
              node 37 "OpenTag" 0 21
                [
                  leaf 6 "StartTag" 0 1;
                  leaf 23 "TagName" 1 5;
                  node 24 "Attribute" 6 13
                    [
                      leaf 25 "AttributeName" 6 10;
                      leaf 26 "Is" 10 11;
                      leaf 28 "UnquotedAttributeValue" 11 13;
                    ];
                  node 24 "Attribute" 14 21
                    [
                      leaf 25 "AttributeName" 14 20;
                      leaf 26 "Is" 20 21;
                      leaf 0 "⚠" 21 21;
                    ];
                  leaf 0 "⚠" 21 21;
                ];
            ];
        ] );
    ( "<form method=\"",
      node 16 "Document" 0 14
        [
          node 21 "Element" 0 14
            [
              node 37 "OpenTag" 0 14
                [
                  leaf 6 "StartTag" 0 1;
                  leaf 23 "TagName" 1 5;
                  node 24 "Attribute" 6 14
                    [
                      leaf 25 "AttributeName" 6 12;
                      leaf 26 "Is" 12 13;
                      node 27 "AttributeValue" 13 14 [ leaf 0 "⚠" 14 14 ];
                    ];
                  leaf 0 "⚠" 14 14;
                ];
            ];
        ] );
    ( "<form method=\"\"",
      node 16 "Document" 0 15
        [
          node 21 "Element" 0 15
            [
              node 37 "OpenTag" 0 15
                [
                  leaf 6 "StartTag" 0 1;
                  leaf 23 "TagName" 1 5;
                  node 24 "Attribute" 6 15
                    [
                      leaf 25 "AttributeName" 6 12;
                      leaf 26 "Is" 12 13;
                      leaf 27 "AttributeValue" 13 15;
                    ];
                  leaf 0 "⚠" 15 15;
                ];
            ];
        ] );
    ( "<form method=''",
      node 16 "Document" 0 15
        [
          node 21 "Element" 0 15
            [
              node 37 "OpenTag" 0 15
                [
                  leaf 6 "StartTag" 0 1;
                  leaf 23 "TagName" 1 5;
                  node 24 "Attribute" 6 15
                    [
                      leaf 25 "AttributeName" 6 12;
                      leaf 26 "Is" 12 13;
                      leaf 27 "AttributeValue" 13 15;
                    ];
                  leaf 0 "⚠" 15 15;
                ];
            ];
        ] );
    ( "<body></",
      node 16 "Document" 0 8
        [
          node 21 "Element" 0 8
            [
              node 37 "OpenTag" 0 6
                [
                  leaf 6 "StartTag" 0 1;
                  leaf 23 "TagName" 1 5;
                  leaf 4 "EndTag" 5 6;
                ];
              leaf 15 "IncompleteCloseTag" 6 8;
            ];
        ] );
    ( "<body></b",
      node 16 "Document" 0 9
        [
          node 21 "Element" 0 9
            [
              node 37 "OpenTag" 0 6
                [
                  leaf 6 "StartTag" 0 1;
                  leaf 23 "TagName" 1 5;
                  leaf 4 "EndTag" 5 6;
                ];
              node 42 "MismatchedCloseTag" 6 9
                [
                  leaf 13 "StartCloseTag" 6 8;
                  leaf 23 "TagName" 8 9;
                  leaf 0 "⚠" 9 9;
                ];
            ];
        ] );
    ( "<html><body><div><p></</body></html>",
      node 16 "Document" 0 36
        [
          node 21 "Element" 0 36
            [
              node 37 "OpenTag" 0 6
                [
                  leaf 6 "StartTag" 0 1;
                  leaf 23 "TagName" 1 5;
                  leaf 4 "EndTag" 5 6;
                ];
              node 21 "Element" 6 29
                [
                  node 37 "OpenTag" 6 12
                    [
                      leaf 6 "StartTag" 6 7;
                      leaf 23 "TagName" 7 11;
                      leaf 4 "EndTag" 11 12;
                    ];
                  node 21 "Element" 12 22
                    [
                      node 37 "OpenTag" 12 17
                        [
                          leaf 6 "StartTag" 12 13;
                          leaf 23 "TagName" 13 16;
                          leaf 4 "EndTag" 16 17;
                        ];
                      node 21 "Element" 17 22
                        [
                          node 37 "OpenTag" 17 20
                            [
                              leaf 6 "StartTag" 17 18;
                              leaf 23 "TagName" 18 19;
                              leaf 4 "EndTag" 19 20;
                            ];
                          leaf 15 "IncompleteCloseTag" 20 22;
                        ];
                      leaf 0 "⚠" 22 22;
                    ];
                  node 38 "CloseTag" 22 29
                    [
                      leaf 11 "StartCloseTag" 22 24;
                      leaf 23 "TagName" 24 28;
                      leaf 4 "EndTag" 28 29;
                    ];
                ];
              node 38 "CloseTag" 29 36
                [
                  leaf 11 "StartCloseTag" 29 31;
                  leaf 23 "TagName" 31 35;
                  leaf 4 "EndTag" 35 36;
                ];
            ];
        ] );
    ( "<html><",
      node 16 "Document" 0 7
        [
          node 21 "Element" 0 7
            [
              node 37 "OpenTag" 0 6
                [
                  leaf 6 "StartTag" 0 1;
                  leaf 23 "TagName" 1 5;
                  leaf 4 "EndTag" 5 6;
                ];
              leaf 14 "IncompleteTag" 6 7;
            ];
        ] );
    ( "<head></head>",
      node 16 "Document" 0 13
        [
          node 21 "Element" 0 13
            [
              node 37 "OpenTag" 0 6
                [
                  leaf 6 "StartTag" 0 1;
                  leaf 23 "TagName" 1 5;
                  leaf 4 "EndTag" 5 6;
                ];
              node 38 "CloseTag" 6 13
                [
                  leaf 11 "StartCloseTag" 6 8;
                  leaf 23 "TagName" 8 12;
                  leaf 4 "EndTag" 12 13;
                ];
            ];
        ] );
    ( "<head><</head>",
      node 16 "Document" 0 14
        [
          node 21 "Element" 0 14
            [
              node 37 "OpenTag" 0 6
                [
                  leaf 6 "StartTag" 0 1;
                  leaf 23 "TagName" 1 5;
                  leaf 4 "EndTag" 5 6;
                ];
              leaf 14 "IncompleteTag" 6 7;
              node 38 "CloseTag" 7 14
                [
                  leaf 11 "StartCloseTag" 7 9;
                  leaf 23 "TagName" 9 13;
                  leaf 4 "EndTag" 13 14;
                ];
            ];
        ] );
    ( "<body x",
      node 16 "Document" 0 7
        [
          node 21 "Element" 0 7
            [
              node 37 "OpenTag" 0 7
                [
                  leaf 6 "StartTag" 0 1;
                  leaf 23 "TagName" 1 5;
                  node 24 "Attribute" 6 7 [ leaf 25 "AttributeName" 6 7 ];
                  leaf 0 "⚠" 7 7;
                ];
            ];
        ] );
    ( "<body method=",
      node 16 "Document" 0 13
        [
          node 21 "Element" 0 13
            [
              node 37 "OpenTag" 0 13
                [
                  leaf 6 "StartTag" 0 1;
                  leaf 23 "TagName" 1 5;
                  node 24 "Attribute" 6 13
                    [
                      leaf 25 "AttributeName" 6 12;
                      leaf 26 "Is" 12 13;
                      leaf 0 "⚠" 13 13;
                    ];
                  leaf 0 "⚠" 13 13;
                ];
            ];
        ] );
    ( "<x-box kind=",
      node 16 "Document" 0 12
        [
          node 21 "Element" 0 12
            [
              node 37 "OpenTag" 0 12
                [
                  leaf 6 "StartTag" 0 1;
                  leaf 23 "TagName" 1 6;
                  node 24 "Attribute" 7 12
                    [
                      leaf 25 "AttributeName" 7 11;
                      leaf 26 "Is" 11 12;
                      leaf 0 "⚠" 12 12;
                    ];
                  leaf 0 "⚠" 12 12;
                ];
            ];
        ] );
    ( "<x-box r",
      node 16 "Document" 0 8
        [
          node 21 "Element" 0 8
            [
              node 37 "OpenTag" 0 8
                [
                  leaf 6 "StartTag" 0 1;
                  leaf 23 "TagName" 1 6;
                  node 24 "Attribute" 7 8 [ leaf 25 "AttributeName" 7 8 ];
                  leaf 0 "⚠" 8 8;
                ];
            ];
        ] );
    ( "<x-box role=",
      node 16 "Document" 0 12
        [
          node 21 "Element" 0 12
            [
              node 37 "OpenTag" 0 12
                [
                  leaf 6 "StartTag" 0 1;
                  leaf 23 "TagName" 1 6;
                  node 24 "Attribute" 7 12
                    [
                      leaf 25 "AttributeName" 7 11;
                      leaf 26 "Is" 11 12;
                      leaf 0 "⚠" 12 12;
                    ];
                  leaf 0 "⚠" 12 12;
                ];
            ];
        ] );
    ( "💡<x-box><p></</x-box>",
      node 16 "Document" 0 22
        [
          leaf 17 "Text" 0 2;
          node 21 "Element" 2 22
            [
              node 37 "OpenTag" 2 9
                [
                  leaf 6 "StartTag" 2 3;
                  leaf 23 "TagName" 3 8;
                  leaf 4 "EndTag" 8 9;
                ];
              node 21 "Element" 9 14
                [
                  node 37 "OpenTag" 9 12
                    [
                      leaf 6 "StartTag" 9 10;
                      leaf 23 "TagName" 10 11;
                      leaf 4 "EndTag" 11 12;
                    ];
                  leaf 15 "IncompleteCloseTag" 12 14;
                ];
              node 38 "CloseTag" 14 22
                [
                  leaf 11 "StartCloseTag" 14 16;
                  leaf 23 "TagName" 16 21;
                  leaf 4 "EndTag" 21 22;
                ];
            ];
        ] );
    ( "💡<x-box><p></p></x-box>",
      node 16 "Document" 0 24
        [
          leaf 17 "Text" 0 2;
          node 21 "Element" 2 24
            [
              node 37 "OpenTag" 2 9
                [
                  leaf 6 "StartTag" 2 3;
                  leaf 23 "TagName" 3 8;
                  leaf 4 "EndTag" 8 9;
                ];
              node 21 "Element" 9 16
                [
                  node 37 "OpenTag" 9 12
                    [
                      leaf 6 "StartTag" 9 10;
                      leaf 23 "TagName" 10 11;
                      leaf 4 "EndTag" 11 12;
                    ];
                  node 38 "CloseTag" 12 16
                    [
                      leaf 11 "StartCloseTag" 12 14;
                      leaf 23 "TagName" 14 15;
                      leaf 4 "EndTag" 15 16;
                    ];
                ];
              node 38 "CloseTag" 16 24
                [
                  leaf 11 "StartCloseTag" 16 18;
                  leaf 23 "TagName" 18 23;
                  leaf 4 "EndTag" 23 24;
                ];
            ];
        ] );
    ( "<em",
      node 16 "Document" 0 3
        [
          node 21 "Element" 0 3
            [
              node 37 "OpenTag" 0 3
                [ leaf 6 "StartTag" 0 1; leaf 23 "TagName" 1 3; leaf 0 "⚠" 3 3 ];
            ];
        ] );
    ( "<em>",
      node 16 "Document" 0 4
        [
          node 21 "Element" 0 4
            [
              node 37 "OpenTag" 0 4
                [
                  leaf 6 "StartTag" 0 1;
                  leaf 23 "TagName" 1 3;
                  leaf 4 "EndTag" 3 4;
                ];
            ];
        ] );
    ( "<em></em>",
      node 16 "Document" 0 9
        [
          node 21 "Element" 0 9
            [
              node 37 "OpenTag" 0 4
                [
                  leaf 6 "StartTag" 0 1;
                  leaf 23 "TagName" 1 3;
                  leaf 4 "EndTag" 3 4;
                ];
              node 38 "CloseTag" 4 9
                [
                  leaf 11 "StartCloseTag" 4 6;
                  leaf 23 "TagName" 6 8;
                  leaf 4 "EndTag" 8 9;
                ];
            ];
        ] );
    ( "<em><",
      node 16 "Document" 0 5
        [
          node 21 "Element" 0 5
            [
              node 37 "OpenTag" 0 4
                [
                  leaf 6 "StartTag" 0 1;
                  leaf 23 "TagName" 1 3;
                  leaf 4 "EndTag" 3 4;
                ];
              leaf 14 "IncompleteTag" 4 5;
            ];
        ] );
    ( "<em></",
      node 16 "Document" 0 6
        [
          node 21 "Element" 0 6
            [
              node 37 "OpenTag" 0 4
                [
                  leaf 6 "StartTag" 0 1;
                  leaf 23 "TagName" 1 3;
                  leaf 4 "EndTag" 3 4;
                ];
              leaf 15 "IncompleteCloseTag" 4 6;
            ];
        ] );
    ( "<p>",
      node 16 "Document" 0 3
        [
          node 21 "Element" 0 3
            [
              node 37 "OpenTag" 0 3
                [
                  leaf 6 "StartTag" 0 1;
                  leaf 23 "TagName" 1 2;
                  leaf 4 "EndTag" 2 3;
                ];
            ];
        ] );
    ( "<p>>",
      node 16 "Document" 0 4
        [
          node 21 "Element" 0 4
            [
              node 37 "OpenTag" 0 3
                [
                  leaf 6 "StartTag" 0 1;
                  leaf 23 "TagName" 1 2;
                  leaf 4 "EndTag" 2 3;
                ];
              leaf 17 "Text" 3 4;
            ];
        ] );
    ( "<p></p>",
      node 16 "Document" 0 7
        [
          node 21 "Element" 0 7
            [
              node 37 "OpenTag" 0 3
                [
                  leaf 6 "StartTag" 0 1;
                  leaf 23 "TagName" 1 2;
                  leaf 4 "EndTag" 2 3;
                ];
              node 38 "CloseTag" 3 7
                [
                  leaf 11 "StartCloseTag" 3 5;
                  leaf 23 "TagName" 5 6;
                  leaf 4 "EndTag" 6 7;
                ];
            ];
        ] );
    ( "<div><div</div>",
      node 16 "Document" 0 15
        [
          node 21 "Element" 0 15
            [
              node 37 "OpenTag" 0 5
                [
                  leaf 6 "StartTag" 0 1;
                  leaf 23 "TagName" 1 4;
                  leaf 4 "EndTag" 4 5;
                ];
              node 21 "Element" 5 15
                [
                  node 37 "OpenTag" 5 9
                    [
                      leaf 6 "StartTag" 5 6;
                      leaf 23 "TagName" 6 9;
                      leaf 0 "⚠" 9 9;
                    ];
                  node 38 "CloseTag" 9 15
                    [
                      leaf 11 "StartCloseTag" 9 11;
                      leaf 23 "TagName" 11 14;
                      leaf 4 "EndTag" 14 15;
                    ];
                ];
            ];
        ] );
    ( "<div><div></div>",
      node 16 "Document" 0 16
        [
          node 21 "Element" 0 16
            [
              node 37 "OpenTag" 0 5
                [
                  leaf 6 "StartTag" 0 1;
                  leaf 23 "TagName" 1 4;
                  leaf 4 "EndTag" 4 5;
                ];
              node 21 "Element" 5 16
                [
                  node 37 "OpenTag" 5 10
                    [
                      leaf 6 "StartTag" 5 6;
                      leaf 23 "TagName" 6 9;
                      leaf 4 "EndTag" 9 10;
                    ];
                  node 38 "CloseTag" 10 16
                    [
                      leaf 11 "StartCloseTag" 10 12;
                      leaf 23 "TagName" 12 15;
                      leaf 4 "EndTag" 15 16;
                    ];
                ];
            ];
        ] );
    ( "<div><div></div></div>",
      node 16 "Document" 0 22
        [
          node 21 "Element" 0 22
            [
              node 37 "OpenTag" 0 5
                [
                  leaf 6 "StartTag" 0 1;
                  leaf 23 "TagName" 1 4;
                  leaf 4 "EndTag" 4 5;
                ];
              node 21 "Element" 5 16
                [
                  node 37 "OpenTag" 5 10
                    [
                      leaf 6 "StartTag" 5 6;
                      leaf 23 "TagName" 6 9;
                      leaf 4 "EndTag" 9 10;
                    ];
                  node 38 "CloseTag" 10 16
                    [
                      leaf 11 "StartCloseTag" 10 12;
                      leaf 23 "TagName" 12 15;
                      leaf 4 "EndTag" 15 16;
                    ];
                ];
              node 38 "CloseTag" 16 22
                [
                  leaf 11 "StartCloseTag" 16 18;
                  leaf 23 "TagName" 18 21;
                  leaf 4 "EndTag" 21 22;
                ];
            ];
        ] );
    ( "<em</em>",
      node 16 "Document" 0 8
        [
          node 21 "Element" 0 8
            [
              node 37 "OpenTag" 0 3
                [ leaf 6 "StartTag" 0 1; leaf 23 "TagName" 1 3; leaf 0 "⚠" 3 3 ];
              node 38 "CloseTag" 3 8
                [
                  leaf 11 "StartCloseTag" 3 5;
                  leaf 23 "TagName" 5 7;
                  leaf 4 "EndTag" 7 8;
                ];
            ];
        ] );
    ( "<br",
      node 16 "Document" 0 3
        [
          node 21 "Element" 0 3
            [
              node 39 "SelfClosingTag" 0 3
                [
                  leaf 10 "StartTag" 0 1; leaf 23 "TagName" 1 3; leaf 0 "⚠" 3 3;
                ];
            ];
        ] );
    ( "<br>",
      node 16 "Document" 0 4
        [
          node 21 "Element" 0 4
            [
              node 39 "SelfClosingTag" 0 4
                [
                  leaf 10 "StartTag" 0 1;
                  leaf 23 "TagName" 1 3;
                  leaf 4 "EndTag" 3 4;
                ];
            ];
        ] );
  ]
