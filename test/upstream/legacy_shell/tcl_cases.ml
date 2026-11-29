(* Token and indentation snapshots from @codemirror/legacy-modes 6.5.5
   (cee55a6909d5497a48960d19ed7d53ce8e5d59a7). *)
open Oracle_cases

let run () =
  check_mode "tcl" Codemirror_ml_legacy_modes.Tcl.tcl ~line:"#"
    [
      [
        (text "# Tcl comment", "13:comment", [ None ]);
        ( text "proc ::test {x y} {",
          "4:keyword 5:- 6:- 11:- 12:- 13:- 14:- 15:- 17:- 18:- 19:-",
          [ None ] );
        ( text "puts $::root($index, 'a\\'b', \"c\")",
          "4:keyword 5:- 12:builtin 13:- 19:builtin 20:- 21:- 27:string 28:- \
           29:- 32:string 33:-",
          [ None ] );
        ( text "IF a + b <= 12.5foo",
          "2:keyword 3:- 4:- 5:- 6:comment 7:- 8:- 9:- 11:comment 12:- \
           19:number",
          [ None ] );
        (text "while ( \"open", "5:keyword 6:- 7:- 8:- 13:string", [ None ]);
        (text "", "", [ None ]);
        (text "  close\" )", "2:- 8:string 9:- 10:-", [ None ]);
        (text " }", "1:- 2:-", [ None ]);
      ];
      [
        (text "#* multline", "11:comment", [ None ]);
        (text " ** not yet", "1:- 11:comment", [ None ]);
        (text " *# if true", "1:- 3:comment 4:- 6:keyword 7:- 11:-", [ None ]);
        (text "# [ [ raw", "9:meta", [ None ]);
        (text "]] ]# remains", "13:meta", [ None ]);
        ( text "] ]# set n 5",
          "4:meta 5:- 8:keyword 9:- 10:- 11:- 12:number",
          [ None ] );
      ];
      [
        ( text "\"unparsed until \" puts",
          "1:comment 9:- 10:- 15:- 16:- 17:comment 18:- 22:keyword",
          [ None ] );
        (text "\"tail", "1:comment 5:-", [ None ]);
        (text "$x (\"continued\\", "2:builtin 3:- 4:- 15:string", [ None ]);
        ( units
            [|
              0x20;
              0x71;
              0x75;
              0x6f;
              0x74;
              0x65;
              0x22;
              0x29;
              0x20;
              0x24;
              0x61;
              0x7b;
              0x62;
              0x7d;
              0x20;
              0x24;
              0x61;
              0x3a;
              0x3a;
              0x62;
              0x20;
              0x66;
              0x6f;
              0x6f;
              0x2d;
              0x62;
              0x61;
              0x72;
              0x20;
              0x63;
              0x61;
              0x66;
              0xe9;
              0xd800;
              0xd83d;
              0xde00;
            |],
          "1:- 7:string 8:- 9:- 14:builtin 15:- 20:builtin 21:- 24:- \
           25:comment 28:- 29:- 36:-",
          [ None ] );
      ];
      [
        ( text "Tcl SAFE break eql eq and or [ ] . , ; ( ) ^|! # rest",
          "3:- 4:- 8:keyword 9:- 14:keyword 15:- 18:- 19:- 21:keyword 22:- \
           25:keyword 26:- 28:keyword 29:- 30:- 31:- 32:- 33:- 34:- 35:- 36:- \
           37:- 38:- 39:- 40:- 41:- 42:- 43:- 46:comment 47:- 53:comment",
          [ None ] );
      ];
    ]
