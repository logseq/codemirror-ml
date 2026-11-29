(* Token and indentation snapshots from @codemirror/legacy-modes 6.5.5
   (cee55a6909d5497a48960d19ed7d53ce8e5d59a7). *)
open Oracle_cases

let copied_definitions () =
  let mode = Codemirror_ml_legacy_modes.Forth.forth in
  let original = mode.start_state 2 in
  assert (snapshots mode original (text "VARIABLE existing") = "17:def");
  let copy = mode.copy_state original in
  assert (snapshots mode copy (text "VARIABLE newvar") = "15:def");
  assert (
    snapshots mode copy (text "existing newvar") = "9:variable 15:variable");
  assert (
    snapshots mode original (text "existing newvar") = "9:variable 15:atom")

let run () =
  copied_definitions ();
  check_mode "forth" Codemirror_ml_legacy_modes.Forth.forth
    [
      [
        (text "\\ full line", "11:comment", [ None ]);
        ( text "( parenthesis comment ) DUP IF 10 ELSE 1 THEN",
          "23:comment 24:- 28:builtin 31:keyword 34:number 39:keyword \
           41:number 45:keyword",
          [ None ] );
        ( text "S\" string with spaces\" .( another) C\" yes\" .\" nice\"",
          "22:string 23:- 34:string 35:- 42:string 43:- 51:string",
          [ None ] );
        (text "s\" lowercase\"", "3:atom 13:atom", [ None ]);
        (text "", "", [ None ]);
      ];
      [
        (text ": dbl DUP +", "6:def 10:builtin 11:builtin", [ None ]);
        ( text "\t2DUP POSTPONE . ; dbl",
          "1:- 6:builtin 17:builtin 18:builtin 19:- 22:variable",
          [ None ] );
        ( text "VARIABLE count 2VARIABLE wide CONSTANT one 2CONSTANT two",
          "15:def 30:def 43:def 56:def",
          [ None ] );
        ( text "CREATE custom POSTPONE next VALUE stored WORD named",
          "14:def 28:def 41:def 51:def",
          [ None ] );
        ( text "count wide one two custom next stored named",
          "6:variable 11:variable 15:variable 19:variable 26:variable \
           31:variable 38:variable 43:variable",
          [ None ] );
        (text "' dbl ['] dbl unknown", "6:builtin 14:builtin 21:atom", [ None ]);
        ( text ":NONAME 1 [ 5 ] DUP ; ",
          "8:builtin 10:number 11:builtin 12:- 14:number 16:builtin 20:builtin \
           21:builtin 22:-",
          [ None ] );
      ];
      [
        ( text
            "123 +7 -8 0b10 0o3 0xff -0xff Infinity NaN 1e+2 1_3 68719476735 \
             0xfffffffff 68719476734 6.8719476735e10",
          "4:number 7:number 10:number 15:number 19:number 24:number 30:atom \
           39:number 43:atom 48:number 52:atom 64:atom 76:atom 88:number \
           103:atom",
          [ None ] );
        ( text "3. .3 0x 1e ++8 -Infinity",
          "3:number 6:number 9:atom 12:atom 16:atom 25:number",
          [ None ] );
      ];
      [
        ( units
            [|
              0x56;
              0x41;
              0x52;
              0x49;
              0x41;
              0x42;
              0x4c;
              0x45;
              0x20;
              0x53;
              0x74;
              0x72;
              0x61;
              0xdf;
              0x65;
              0x20;
              0x56;
              0x41;
              0x52;
              0x49;
              0x41;
              0x42;
              0x4c;
              0x45;
              0x20;
              0x3a3;
              0x20;
              0x56;
              0x41;
              0x52;
              0x49;
              0x41;
              0x42;
              0x4c;
              0x45;
              0x20;
              0x131;
              0x20;
              0x56;
              0x41;
              0x52;
              0x49;
              0x41;
              0x42;
              0x4c;
              0x45;
              0x20;
              0xfb03;
              0x20;
              0x56;
              0x41;
              0x52;
              0x49;
              0x41;
              0x42;
              0x4c;
              0x45;
              0x20;
              0xd800;
            |],
          "16:def 27:def 38:def 49:def 59:def",
          [ None ] );
        ( units
            [|
              0x53;
              0x54;
              0x52;
              0x41;
              0x53;
              0x53;
              0x45;
              0x20;
              0x73;
              0x74;
              0x72;
              0x61;
              0xdf;
              0x65;
              0x20;
              0x3a3;
              0x20;
              0x3c3;
              0x20;
              0x3c2;
              0x20;
              0x49;
              0x20;
              0x131;
              0x20;
              0x66;
              0x66;
              0x69;
              0x20;
              0xd800;
            |],
          "8:variable 15:variable 17:variable 19:variable 21:variable \
           23:variable 25:variable 29:variable 30:variable",
          [ None ] );
      ];
      [
        (text "VARIABLE DUP DUP :", "13:def 17:variable 18:atom", [ None ]);
        (text "DUP POSTPONE \\", "4:variable 14:def", [ None ]);
        ( text "\\ [CHAR] RECURSE \\ \t",
          "2:variable 9:builtin 17:keyword 20:variable",
          [ None ] );
      ];
    ]
