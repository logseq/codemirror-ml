(* Token and indentation snapshots from @codemirror/legacy-modes 6.5.5
   (cee55a6909d5497a48960d19ed7d53ce8e5d59a7). *)
open Oracle_cases

let run () =
  check_mode "pascal" Codemirror_ml_legacy_modes.Pascal.pascal
    ~block:("(*", "*)")
    ~indent_on_input:
      [
        (text "", false);
        (text "end", false);
        (text " end", false);
        (text "end ", false);
        (text "END", false);
        (text "until", false);
        (text "else", false);
        (text "elseif", false);
        (text "\t)", false);
        (text "\u{a0}}", true);
        (text "{", true);
        (text "}", true);
        (text " )x", false);
        (text "end\n", false);
      ]
    [
      [
        (text "# preprocessor", "1:variable 2:- 14:variable", [ None ]);
        ( text "PROGRAM Test; begin null 123.45ab $ff;",
          "7:keyword 8:- 12:variable 13:- 14:- 19:keyword 20:- 24:atom 25:- \
           33:number 34:- 37:variable 38:-",
          [ None ] );
        ( text "a := -3 / 4 // remainder",
          "1:variable 2:- 3:- 4:operator 5:- 6:operator 7:number 8:- \
           9:operator 10:- 11:number 12:- 24:comment",
          [ None ] );
        ( text "if foo <> nil then Exit;",
          "2:keyword 3:- 6:variable 7:- 9:operator 10:- 13:keyword 14:- \
           18:keyword 19:- 23:variable 24:-",
          [ None ] );
        ( units
            [|
              0xc9;
              0xd800;
              0xd83d;
              0xde00;
              0x20;
              0x6e;
              0x61;
              0x6d;
              0x65;
              0x24;
              0x20;
              0x6e;
              0x5f;
              0x20;
              0x5f;
              0x5f;
              0x70;
              0x72;
              0x6f;
              0x74;
              0x6f;
              0x5f;
              0x5f;
            |],
          "1:variable 2:variable 3:variable 4:variable 5:- 10:variable 11:- \
           13:variable 14:- 23:variable",
          [ None ] );
      ];
      [
        (text "(* block", "8:comment", [ None ]);
        (text "  nested (* still comment", "2:- 25:comment", [ None ]);
        (text "  end *) {brace", "2:- 8:comment 9:- 15:comment", [ None ]);
        (text "", "", [ None ]);
        (text "  tail} write", "2:- 7:comment 8:- 13:keyword", [ None ]);
        (text "'unclosed", "9:string", [ None ]);
        (text "end 'carried\\", "3:keyword 4:- 13:string", [ None ]);
        (text "  still' \"ok\\\"\"", "2:- 8:string 9:- 15:string", [ None ]);
      ];
    ]
