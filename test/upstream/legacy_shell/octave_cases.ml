(* Token and indentation snapshots from @codemirror/legacy-modes 6.5.5
   (cee55a6909d5497a48960d19ed7d53ce8e5d59a7). *)
open Oracle_cases

let run () =
  check_mode "octave" Codemirror_ml_legacy_modes.Octave.octave ~line:"%"
    [
      [
        ( text "function [x,y] = f(a,b); % inline",
          "8:builtin 9:- 10:- 11:variable 12:- 13:variable 14:- 15:- 16:- 17:- \
           18:variable 19:- 20:variable 21:- 22:variable 23:- 24:- 25:- \
           33:comment",
          [ None ] );
        ( text "  if a>=-0xFAj",
          "2:- 4:keyword 5:- 6:variable 7:operator 8:- 14:number",
          [ None ] );
        ( text "x=+1.5D-2i; y=-0.25j+4e3; z=.5e- 5. 0xZ",
          "1:variable 2:- 10:number 11:- 12:- 13:variable 14:- 20:number \
           24:number 25:- 26:- 27:variable 28:- 30:number 31:variable \
           32:operator 33:- 34:number 35:- 36:- 37:number 39:variable",
          [ None ] );
        ( text "x'+a' [1,2]' (1)' x 'a''b' \"a\"\"b\"",
          "1:variable 2:operator 3:operator 4:variable 5:operator 6:- 7:- \
           8:number 9:- 10:number 11:- 12:operator 13:- 14:- 15:number 16:- \
           17:operator 18:- 19:variable 20:- 26:string 27:- 33:string",
          [ None ] );
        (text "endfunction # tail", "11:keyword 12:- 18:comment", [ None ]);
      ];
      [
        (text "%{ opener %}", "12:comment", [ None ]);
        (text " body %} more %} tail", "16:comment 17:- 21:variable", [ None ]);
        (text "%{", "2:comment", [ None ]);
        (text "", "", [ None ]);
        (text "%} then", "2:comment 3:- 7:variable", [ None ]);
        ( units
            [|
              0x61;
              0x3d;
              0x6e;
              0x61;
              0x6e;
              0x20;
              0x49;
              0x6e;
              0x66;
              0x20;
              0x4e;
              0x61;
              0x6e;
              0x20;
              0x69;
              0x6e;
              0x66;
              0x20;
              0x49;
              0x46;
              0x20;
              0x3c0;
              0x20;
              0xd800;
              0xd83d;
              0xde00;
            |],
          "1:variable 2:- 5:number 6:- 9:number 10:- 13:variable 14:- \
           17:number 18:- 20:variable 21:- 22:variable 23:- 26:variable",
          [ None ] );
      ];
      [
        ( text
            "!= += -= *= /= &= |= ^= >>= <<= .+ .- .* ./ .^ .\\ == <= >= ~= << \
             >>",
          "1:operator 2:- 3:- 4:operator 5:- 6:- 7:operator 8:- 9:- \
           10:operator 11:- 12:- 13:operator 14:- 15:- 16:operator 17:- 18:- \
           19:operator 20:- 21:- 22:operator 23:- 24:- 25:operator 26:operator \
           27:- 28:- 29:operator 30:operator 31:- 32:- 34:operator 35:- \
           37:operator 38:- 40:operator 41:- 43:operator 44:- 46:operator 47:- \
           49:operator 50:- 52:operator 53:- 54:operator 55:- 56:- 57:operator \
           58:- 59:- 60:operator 61:- 62:- 63:operator 64:operator 65:- \
           66:operator 67:operator",
          [ None ] );
      ];
      [
        (text "'unterminated", "13:error", [ None ]);
        (text "'' ''' '''' \"unterminated", "2:string 3:- 25:error", [ None ]);
        (text "\"\" \"\"\" \"\"\"\"", "2:string 3:- 11:error", [ None ]);
        ( text "1' 2'' a'' x.#",
          "1:number 2:operator 3:- 4:number 5:operator 14:error",
          [ None ] );
        ( text " otherwise\u{e9} ifx return_ return\u{e9}",
          "1:- 10:keyword 11:variable 12:- 15:variable 16:- 23:variable 24:- \
           30:keyword 31:variable",
          [ None ] );
      ];
    ]
