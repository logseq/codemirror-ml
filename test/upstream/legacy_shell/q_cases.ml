(* Token and indentation snapshots from @codemirror/legacy-modes 6.5.5
   (cee55a6909d5497a48960d19ed7d53ce8e5d59a7). *)
open Oracle_cases

let run () =
  check_mode "q" Codemirror_ml_legacy_modes.Q.q ~line:"/"
    ~indent_probes:[ ""; "}"; "]"; ")"; " x" ]
    [
      [
        ( text "/ line comment",
          "14:comment",
          [ Some 0; Some 0; Some 0; Some 0; Some 0 ] );
        ( text " / indented comment",
          "19:comment",
          [ Some 0; Some 0; Some 0; Some 0; Some 0 ] );
        ( text "select  from trades where amount>10f",
          "6:keyword 7:null 8:null 12:keyword 13:null 19:variable 20:null \
           25:keyword 26:null 32:variable 33:- 36:number",
          [ Some 0; Some 0; Some 0; Some 0; Some 0 ] );
        ( text "x:(1;2); y:{[a] a+1}; .x",
          "1:variable 2:- 3:- 4:number 5:- 6:number 7:- 8:- 9:null 10:variable \
           11:- 12:- 13:- 14:variable 15:- 16:null 17:variable 18:- 19:number \
           20:- 21:- 22:null 24:variable",
          [ Some 0; Some 0; Some 0; Some 0; Some 0 ] );
        ( text "   \t still `a:b/12 \"a\\\"b\"",
          "1:null 2:null 3:null 4:null 5:null 10:variable 11:null 18:macroName \
           19:null 25:string",
          [ Some 0; Some 0; Some 0; Some 0; Some 0 ] );
      ];
      [
        (text "/", "1:comment", [ Some 0; Some 0; Some 0; Some 0; Some 0 ]);
        ( text "  comment",
          "9:comment",
          [ Some 0; Some 0; Some 0; Some 0; Some 0 ] );
        ( text "/ not a terminator",
          "18:comment",
          [ Some 0; Some 0; Some 0; Some 0; Some 0 ] );
        (text " \\ ", "3:comment", [ Some 0; Some 0; Some 0; Some 0; Some 0 ]);
        (text "\\\t", "2:comment", [ Some 0; Some 0; Some 0; Some 0; Some 0 ]);
        ( text "a \\b",
          "1:variable 2:null 3:- 4:variable",
          [ Some 0; Some 0; Some 0; Some 0; Some 0 ] );
        ( text "\\l demo.q",
          "1:builtin 2:variable 3:null 9:variable",
          [ Some 0; Some 0; Some 0; Some 0; Some 0 ] );
        ( text " \\ ",
          "1:null 2:- 3:null",
          [ Some 0; Some 0; Some 0; Some 0; Some 0 ] );
        (text "\\", "1:comment", [ Some 0; Some 0; Some 0; Some 0; Some 0 ]);
        (text "forever", "7:comment", [ Some 0; Some 0; Some 0; Some 0; Some 0 ]);
        (text "", "", [ Some 0; Some 0; Some 0; Some 0; Some 0 ]);
      ];
      [
        (text "\"open", "5:string", [ Some 0; Some 0; Some 0; Some 0; Some 0 ]);
        ( text "  next \" x",
          "8:string 9:null 10:variable",
          [ Some 0; Some 0; Some 0; Some 0; Some 0 ] );
        ( units
            [|
              0x31;
              0x20;
              0x31;
              0x65;
              0x2b;
              0x32;
              0x20;
              0x31;
              0x65;
              0x20;
              0x31;
              0x66;
              0x20;
              0x2e;
              0x35;
              0x20;
              0x30;
              0x32;
              0x62;
              0x20;
              0x31;
              0x62;
              0x20;
              0x31;
              0x6e;
              0x20;
              0x30;
              0x4e;
              0x20;
              0x30;
              0x77;
              0x20;
              0x30;
              0x78;
              0x20;
              0x30;
              0x78;
              0x46;
              0x45;
              0x20;
              0x30;
              0x78;
              0x7a;
              0x20;
              0x31;
              0x32;
              0x61;
              0x62;
              0x63;
              0x20;
              0x31;
              0x2e;
              0x32;
              0x2e;
              0x33;
              0x20;
              0x31;
              0x32;
              0xa7;
              0x20;
              0xd800;
              0xd83d;
              0xde00;
            |],
          "1:number 2:null 6:number 7:null 9:number 10:null 12:number 13:null \
           15:number 16:null 19:error 20:null 22:number 23:null 25:number \
           26:null 28:number 29:null 31:number 32:null 34:number 35:null \
           39:number 40:null 43:error 44:null 47:error 49:variable 50:null \
           54:error 55:number 56:null 59:error 60:null 61:error 62:error \
           63:error",
          [ Some 0; Some 0; Some 0; Some 0; Some 0 ] );
      ];
      [
        ( text
            "2000.01m 2000.01.02D03:04:05.123456789 2000.01.02T 2000.01 \
             2D03:04 2D 12:34:56.8 2u 3pt",
          "8:temporal 9:null 38:temporal 39:null 50:temporal 51:null 58:number \
           59:null 66:temporal 67:null 69:error 70:null 80:temporal 81:null \
           83:temporal 84:null 87:error",
          [ Some 0; Some 0; Some 0; Some 0; Some 0 ] );
        (text "\\ x", "3:comment", [ Some 0; Some 0; Some 0; Some 0; Some 0 ]);
        (text "show", "4:keyword", [ Some 0; Some 0; Some 0; Some 0; Some 0 ]);
      ];
    ]
