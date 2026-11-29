(* Recorded with @codemirror/legacy-modes 6.5.5 (cee55a6909d5497a48960d19ed7d53ce8e5d59a7)
   and @codemirror/streamparser 6.0.0. For each line, record [stream.pos] and
   the raw style after each token call. Continue each alternative from a shallow
   copy of the state at the end of its group's common prefix. *)

let text = Codemirror_ml_legacy_modes.Mode.text
let units values = Codemirror_ml_legacy_modes.Mode.Text.of_code_units values |> Result.get_ok
let unstyled = None
let keyword = Some "keyword"
let builtin = Some "builtin"
let number = Some "number"
let operator = Some "operator"
let string = Some "string"
let comment = Some "comment"
let meta = Some "meta"

let cases =
  [
    ( "directives and punctuation",
      [
        ( text "#end #else #break #stop #{end} #{else} #{break} #{stop} #End #{Break}",
          [
            4, keyword; 5, unstyled; 10, keyword; 11, unstyled; 17, keyword; 18, unstyled;
            23, keyword; 24, unstyled; 30, keyword; 31, unstyled; 38, keyword; 39, unstyled;
            47, keyword; 48, unstyled; 55, keyword; 56, unstyled; 60, unstyled; 61, unstyled;
            69, unstyled;
          ] );
        ( text "#if #elseif #foreach #set #include #parse #macro #define #evaluate",
          [
            3, keyword; 4, unstyled; 11, keyword; 12, unstyled; 20, keyword; 21, unstyled;
            25, keyword; 26, unstyled; 34, keyword; 35, unstyled; 41, keyword; 42, unstyled;
            48, keyword; 49, unstyled; 56, keyword; 57, unstyled; 66, keyword;
          ] );
        ( text "#{if} #{elseif} #{foreach} #{set} #{include} #{parse} #{macro} #{define} #{evaluate}",
          [
            5, keyword; 6, unstyled; 15, keyword; 16, unstyled; 26, keyword; 27, unstyled;
            33, keyword; 34, unstyled; 44, keyword; 45, unstyled; 53, keyword; 54, unstyled;
            62, keyword; 63, unstyled; 72, keyword; 73, unstyled; 84, keyword;
          ] );
        ( text "#IF(a) #If(a) #ELSEIF(a) #{IF}(a) #Else() #@mac_2() #user() #user () #@() #9(1)",
          [
            3, unstyled; 4, unstyled; 5, unstyled; 6, unstyled; 7, unstyled; 10, unstyled;
            11, unstyled; 12, unstyled; 13, unstyled; 14, unstyled; 21, unstyled; 22, unstyled;
            23, unstyled; 24, unstyled; 25, unstyled; 30, unstyled; 31, unstyled; 32, unstyled;
            33, unstyled; 34, unstyled; 39, keyword; 40, unstyled; 41, unstyled; 42, unstyled;
            49, keyword; 50, unstyled; 51, unstyled; 52, unstyled; 57, keyword; 58, unstyled;
            59, unstyled; 60, unstyled; 65, unstyled; 66, unstyled; 67, unstyled; 68, unstyled;
            69, unstyled; 71, unstyled; 72, unstyled; 73, unstyled; 74, unstyled; 76, keyword;
            77, unstyled; 78, number; 79, unstyled;
          ] );
        ( text "#end(a) #{set}(\"x\") #if(a.b,12e-3;0xF.foo) [x]{x} @foo 3_µ &!?:/%|*=",
          [
            4, keyword; 5, unstyled; 6, unstyled; 7, unstyled; 8, unstyled; 14, keyword;
            15, unstyled; 18, string; 19, unstyled; 20, unstyled; 23, keyword; 24, unstyled;
            25, unstyled; 26, unstyled; 27, unstyled; 28, unstyled; 31, number; 32, operator;
            33, number; 34, unstyled; 41, number; 42, unstyled; 43, unstyled; 44, unstyled;
            45, unstyled; 46, unstyled; 47, unstyled; 49, unstyled; 50, unstyled; 54, unstyled;
            55, unstyled; 57, number; 58, unstyled; 59, unstyled; 68, operator;
          ] );
        ( text "#constructor #toString $constructor $toString #é(x) #_é(x)",
          [
            12, unstyled; 13, unstyled; 22, unstyled; 23, unstyled; 35, builtin; 36, unstyled;
            45, builtin; 46, unstyled; 47, unstyled; 48, unstyled; 49, unstyled; 50, unstyled;
            51, unstyled; 52, unstyled; 54, unstyled; 55, unstyled; 56, unstyled; 57, unstyled;
            58, unstyled;
          ] );
      ],
      [] );
    ( "references and builtin carry",
      [
        ( text "$foreach.count $foreach.hasNext $foreach.first $foreach.last $foreach.topmost",
          [
            14, keyword; 15, unstyled; 31, keyword; 32, unstyled; 46, keyword; 47, unstyled;
            60, keyword; 61, unstyled; 77, keyword;
          ] );
        ( text "$foreach.parent.count $foreach.parent.hasNext $foreach.parent.first $foreach.parent.last $foreach.parent",
          [
            21, keyword; 22, unstyled; 45, keyword; 46, unstyled; 67, keyword; 68, unstyled;
            88, keyword; 89, unstyled; 104, keyword;
          ] );
        ( text "$velocityCount $!bodyContent $bodyContent $VELOCITYCOUNT $foreach.countdown",
          [
            14, keyword; 15, unstyled; 28, keyword; 29, unstyled; 41, keyword; 42, unstyled;
            56, builtin; 57, unstyled; 75, builtin;
          ] );
        ( text "$ ${} $! $!{foo-bar}.name_2 $$foo $x@rest $. $élan",
          [
            1, builtin; 2, unstyled; 5, builtin; 6, unstyled; 8, builtin; 9, unstyled;
            27, builtin; 28, unstyled; 33, builtin; 34, unstyled; 36, builtin; 41, unstyled;
            42, unstyled; 44, builtin; 45, unstyled; 46, builtin; 50, unstyled;
          ] );
        ( text "$value .prop().member.more ) .new $value . prop $value .éfoo",
          [
            6, builtin; 7, unstyled; 8, unstyled; 12, builtin; 13, unstyled; 14, unstyled;
            15, unstyled; 21, builtin; 22, unstyled; 26, builtin; 27, unstyled; 28, unstyled;
            29, unstyled; 30, unstyled; 33, builtin; 34, unstyled; 40, builtin; 41, unstyled;
            42, unstyled; 43, unstyled; 47, unstyled; 48, unstyled; 54, builtin; 55, unstyled;
            56, unstyled; 60, builtin;
          ] );
        ( text "$value $bodyContent .prop 2 .prop ) ..prop .other + .no ) .yes",
          [
            6, builtin; 7, unstyled; 19, keyword; 20, unstyled; 21, unstyled; 25, builtin;
            26, unstyled; 27, number; 28, unstyled; 29, unstyled; 33, unstyled; 34, unstyled;
            35, unstyled; 36, unstyled; 37, unstyled; 38, unstyled; 42, builtin; 43, unstyled;
            44, unstyled; 49, builtin; 50, unstyled; 51, operator; 52, unstyled; 53, unstyled;
            55, unstyled; 56, unstyled; 57, unstyled; 58, unstyled; 59, unstyled; 62, builtin;
          ] );
      ],
      [] );
    ( "quoted strings and interpolation",
      [
        ( text "\"outside\" 'outside' #set('a $x \\' b', \"simple\")",
          [
            1, unstyled; 8, unstyled; 9, unstyled; 10, unstyled; 18, unstyled; 19, unstyled;
            20, unstyled; 24, keyword; 25, unstyled; 36, string; 37, unstyled; 38, unstyled;
            46, string; 47, unstyled;
          ] );
        ( text "#set(\"$first and $last!\") #if(\"a$!{name} .method() after\")",
          [
            4, keyword; 5, unstyled; 17, string; 22, builtin; 23, operator; 24, string;
            25, unstyled; 26, unstyled; 29, keyword; 30, unstyled; 32, string; 40, builtin;
            41, unstyled; 42, unstyled; 48, string; 49, unstyled; 50, unstyled; 51, unstyled;
            56, string; 57, string; 58, unstyled;
          ] );
        ( text "#set(\"a\\$x b \\\\$y\") #set(\"a\\\"b\") #set('a\\'b')",
          [
            4, keyword; 5, unstyled; 8, string; 10, builtin; 11, unstyled; 12, string;
            13, unstyled; 14, string; 17, string; 18, string; 19, unstyled; 20, unstyled;
            24, keyword; 25, unstyled; 31, string; 32, unstyled; 33, unstyled; 37, keyword;
            38, unstyled; 44, string; 45, unstyled;
          ] );
        ( text "#if(\"plain $x 12 - [ ] .suffix ## rest",
          [
            3, keyword; 4, unstyled; 11, string; 13, builtin; 14, unstyled; 16, number;
            17, unstyled; 18, operator; 19, unstyled; 20, unstyled; 21, unstyled; 22, unstyled;
            23, unstyled; 24, unstyled; 30, string; 31, unstyled; 38, comment;
          ] );
        ( text "   #if 'x \" out",
          [
            3, unstyled; 6, keyword; 7, unstyled; 9, string; 10, unstyled; 11, string;
            12, unstyled; 15, unstyled;
          ] );
      ],
      [] );
    ( "parameter and quote state checkpoints",
      [
        ( text "#set  ",
          [
            4, keyword; 6, unstyled;
          ] );
        ( text "",
          [] );
      ],
      [
        [
          ( text "   (\"left",
            [
              3, unstyled; 4, unstyled; 9, string;
            ] );
          ( text "   right\", 'single",
            [
              3, unstyled; 9, string; 10, unstyled; 11, unstyled; 18, string;
            ] );
          ( text "",
            [] );
          ( text "  right', x)",
            [
              2, unstyled; 8, string; 9, unstyled; 10, unstyled; 11, unstyled; 12, unstyled;
            ] );
          ( text "\"outside\"",
            [
              1, unstyled; 8, unstyled; 9, unstyled;
            ] );
        ];
        [
          ( text "  (\"foo $x",
            [
              2, unstyled; 3, unstyled; 8, string; 10, builtin;
            ] );
          ( text " bar $y\") .builtin",
            [
              1, unstyled; 4, string; 5, unstyled; 7, builtin; 8, string; 9, unstyled;
              10, unstyled; 11, unstyled; 18, builtin;
            ] );
        ];
        [
          ( text " x(\"ordinary\")",
            [
              1, unstyled; 2, unstyled; 3, unstyled; 4, unstyled; 12, unstyled; 13, unstyled;
              14, unstyled;
            ] );
        ];
        [
          ( text "  (nested(\"inner\") \"outside\")",
            [
              2, unstyled; 3, unstyled; 9, unstyled; 10, unstyled; 17, string; 18, unstyled;
              19, unstyled; 20, unstyled; 27, unstyled; 28, unstyled; 29, unstyled;
            ] );
        ];
        [
          ( text "  (\"left",
            [
              2, unstyled; 3, unstyled; 8, string;
            ] );
          ( text "   $x before closing\")",
            [
              3, unstyled; 21, string; 22, unstyled;
            ] );
        ];
      ] );
    ( "copy a suspended string tokenizer",
      [
        ( text "#set(\"left\\",
          [
            4, keyword; 5, unstyled; 11, string;
          ] );
      ],
      [
        [
          ( text "  \"right $x",
            [
              2, unstyled; 3, string; 8, unstyled; 9, unstyled; 11, builtin;
            ] );
        ];
        [
          ( text "  right $x after\")",
            [
              2, unstyled; 8, string; 10, builtin; 11, unstyled; 16, string; 17, string;
              18, unstyled;
            ] );
        ];
      ] );
    ( "copy interpolation state",
      [
        ( text "#set(\"a $value",
          [
            4, keyword; 5, unstyled; 8, string; 14, builtin;
          ] );
      ],
      [
        [
          ( text " next\")",
            [
              1, unstyled; 5, string; 6, string; 7, unstyled;
            ] );
        ];
        [
          ( text " .$other",
            [
              1, unstyled; 2, unstyled; 8, builtin;
            ] );
          ( text "value\")",
            [
              5, string; 6, string; 7, unstyled;
            ] );
        ];
      ] );
    ( "block and inline comments",
      [
        ( text "## comment #* not a block",
          [
            25, comment;
          ] );
        ( text "#* open *",
          [
            9, comment;
          ] );
      ],
      [
        [
          ( text "  # still a comment *# $ref",
            [
              2, unstyled; 22, comment; 23, unstyled; 27, builtin;
            ] );
          ( text "#**# #*#",
            [
              4, comment; 5, unstyled; 8, comment;
            ] );
          ( text "\t ## block until *#  #end",
            [
              2, unstyled; 19, comment; 21, unstyled; 25, keyword;
            ] );
        ];
        [
          ( text "*# #if(x) ## comment",
            [
              2, comment; 3, unstyled; 6, keyword; 7, unstyled; 8, unstyled; 9, unstyled;
              10, unstyled; 20, comment;
            ] );
        ];
      ] );
    ( "unparsed content and closer count",
      [
        ( text "# [ [ $ignored ]",
          [
            16, meta;
          ] );
      ],
      [
        [
          ( text "  ] # still raw ]] # #end",
            [
              2, unstyled; 20, meta; 21, unstyled; 25, keyword;
            ] );
        ];
        [
          ( text "  ]]]# still raw ]\t]# still raw ] ] # #break",
            [
              2, unstyled; 37, meta; 38, unstyled; 44, keyword;
            ] );
        ];
        [
          ( text "\t",
            [
              1, unstyled;
            ] );
          ( text "",
            [] );
          ( text "   ]]# $x",
            [
              3, unstyled; 6, meta; 7, unstyled; 9, builtin;
            ] );
        ];
      ] );
    ( "unparsed opener is anchored and ASCII",
      [
        ( text "#x[[ # \t[[ # [\t[ # [[ #  [ [ raw]  ]  #body",
          [
            2, unstyled; 3, unstyled; 4, unstyled; 5, unstyled; 6, unstyled; 8, unstyled;
            9, unstyled; 10, unstyled; 11, unstyled; 12, unstyled; 13, unstyled; 14, unstyled;
            15, unstyled; 16, unstyled; 17, unstyled; 18, unstyled; 19, unstyled; 20, unstyled;
            21, unstyled; 22, unstyled; 39, meta; 43, unstyled;
          ] );
        ( text "#]] #[[one]]# #[[two]]# #end",
          [
            1, unstyled; 2, unstyled; 3, unstyled; 4, unstyled; 13, meta; 14, unstyled;
            23, meta; 24, unstyled; 28, keyword;
          ] );
      ],
      [] );
    ( "UTF-16 offsets and ECMAScript whitespace",
      [
        ( units [| 0xd800; 0x78; 0x20; 0xd83d; 0xde42; 0x80; 0x20; 0x24; 0x78; 0xdc00; 0x79 |],
          [
            2, unstyled; 3, unstyled; 4, unstyled; 5, unstyled; 6, unstyled; 7, unstyled;
            9, builtin; 11, unstyled;
          ] );
        ( text "　 \t#* α💡 *# $item.💡word   next",
          [
            3, unstyled; 12, comment; 13, unstyled; 19, builtin; 20, builtin; 25, unstyled;
            28, unstyled; 32, unstyled;
          ] );
        ( units [| 0xfeff; 0x2028; 0x23; 0x65; 0x6e; 0x64; 0x202f; 0x200b; 0x0; 0x78 |],
          [
            2, unstyled; 6, keyword; 7, unstyled; 8, unstyled; 10, unstyled;
          ] );
      ],
      [] );
  ]
