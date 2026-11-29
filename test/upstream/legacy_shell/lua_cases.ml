(* Token and indentation snapshots from @codemirror/legacy-modes 6.5.5
   (cee55a6909d5497a48960d19ed7d53ce8e5d59a7). *)
open Oracle_cases

let run () =
  check_mode "lua" Codemirror_ml_legacy_modes.Lua.lua ~line:"--"
    ~block:("--[[", "]]--")
    ~indent_on_input:
      [
        (text "", false);
        (text "end", true);
        (text " end", true);
        (text "end ", false);
        (text "END", false);
        (text "until", true);
        (text "else", true);
        (text "elseif", false);
        (text "\t)", true);
        (text "\u{a0}}", true);
        (text "{", false);
        (text "}", true);
        (text " )x", false);
        (text "end\n", false);
      ]
    ~indent_probes:
      [ ""; "end"; "ending"; ")"; "}"; "ELSEIF"; "until"; " end"; "local x" ]
    [
      [
        ( text "local FUNCTION f(a, b)",
          "5:keyword 6:- 14:keyword 15:- 16:variable 17:- 18:variable 19:- \
           20:- 21:variable 22:-",
          [
            Some 2;
            Some 0;
            Some 0;
            Some 0;
            Some 0;
            Some 0;
            Some 0;
            Some 2;
            Some 2;
          ] );
        ( text "\tif true then",
          "1:- 3:keyword 4:- 8:keyword 9:- 13:keyword",
          [
            Some 4;
            Some 2;
            Some 2;
            Some 2;
            Some 2;
            Some 2;
            Some 2;
            Some 4;
            Some 4;
          ] );
        ( text "    print(math.sin(12.4e-2), IO.STDOUT)",
          "4:- 9:builtin 10:- 18:builtin 19:- 24:number 25:- 26:number 27:- \
           28:- 29:- 38:builtin 39:-",
          [
            Some 4;
            Some 2;
            Some 2;
            Some 2;
            Some 2;
            Some 2;
            Some 2;
            Some 4;
            Some 4;
          ] );
        ( text "  ELSEIF x then",
          "2:- 8:keyword 9:- 10:variable 11:- 15:keyword",
          [
            Some 4;
            Some 2;
            Some 2;
            Some 2;
            Some 2;
            Some 2;
            Some 2;
            Some 4;
            Some 4;
          ] );
        ( text "    return { s = x }",
          "4:- 10:keyword 11:- 12:- 13:- 14:variable 15:- 16:- 17:- \
           18:variable 19:- 20:-",
          [
            Some 4;
            Some 2;
            Some 2;
            Some 2;
            Some 2;
            Some 2;
            Some 2;
            Some 4;
            Some 4;
          ] );
        ( text "  else",
          "2:- 6:keyword",
          [
            Some 4;
            Some 2;
            Some 2;
            Some 2;
            Some 2;
            Some 2;
            Some 2;
            Some 4;
            Some 4;
          ] );
        ( text "  END",
          "2:- 5:keyword",
          [
            Some 2;
            Some 0;
            Some 0;
            Some 0;
            Some 0;
            Some 0;
            Some 0;
            Some 2;
            Some 2;
          ] );
        ( text "end",
          "3:keyword",
          [
            Some 0;
            Some (-2);
            Some (-2);
            Some (-2);
            Some (-2);
            Some (-2);
            Some (-2);
            Some 0;
            Some 0;
          ] );
      ];
      [
        ( text "-- simple comment",
          "17:comment",
          [
            Some 0;
            Some (-2);
            Some (-2);
            Some (-2);
            Some (-2);
            Some (-2);
            Some (-2);
            Some 0;
            Some 0;
          ] );
        ( text "--[=[ multiline",
          "15:comment",
          [
            Some 0;
            Some (-2);
            Some (-2);
            Some (-2);
            Some (-2);
            Some (-2);
            Some (-2);
            Some 0;
            Some 0;
          ] );
        ( text "",
          "",
          [
            Some 0;
            Some (-2);
            Some (-2);
            Some (-2);
            Some (-2);
            Some (-2);
            Some (-2);
            Some 0;
            Some 0;
          ] );
        ( text "  still comment ]==]",
          "2:- 20:comment",
          [
            Some 0;
            Some (-2);
            Some (-2);
            Some (-2);
            Some (-2);
            Some (-2);
            Some (-2);
            Some 0;
            Some 0;
          ] );
        ( text "]=] if",
          "3:comment 4:- 6:keyword",
          [
            Some 2;
            Some 0;
            Some 0;
            Some 0;
            Some 0;
            Some 0;
            Some 0;
            Some 2;
            Some 2;
          ] );
        ( text "[[string]] do",
          "10:string 11:- 13:keyword",
          [
            Some 4;
            Some 2;
            Some 2;
            Some 2;
            Some 2;
            Some 2;
            Some 2;
            Some 4;
            Some 4;
          ] );
        ( text "[==misformed opener",
          "19:string",
          [
            Some 4;
            Some 2;
            Some 2;
            Some 2;
            Some 2;
            Some 2;
            Some 2;
            Some 4;
            Some 4;
          ] );
        ( text "  ]==] until",
          "2:- 6:string 7:- 12:keyword",
          [
            Some 2;
            Some 0;
            Some 0;
            Some 0;
            Some 0;
            Some 0;
            Some 0;
            Some 2;
            Some 2;
          ] );
      ];
      [
        ( text "'unterminated",
          "13:string",
          [
            Some 0;
            Some (-2);
            Some (-2);
            Some (-2);
            Some (-2);
            Some (-2);
            Some (-2);
            Some 0;
            Some 0;
          ] );
        ( text "local \"escaped\\",
          "5:keyword 6:- 15:string",
          [
            Some 0;
            Some (-2);
            Some (-2);
            Some (-2);
            Some (-2);
            Some (-2);
            Some (-2);
            Some 0;
            Some 0;
          ] );
        ( text "  ended\" print",
          "2:- 8:string 9:- 14:builtin",
          [
            Some 0;
            Some (-2);
            Some (-2);
            Some (-2);
            Some (-2);
            Some (-2);
            Some (-2);
            Some 0;
            Some 0;
          ] );
        ( units
            [|
              0x78;
              0x2e;
              0x79;
              0x20;
              0x61;
              0x5c;
              0x62;
              0x20;
              0x74;
              0x72;
              0x75;
              0x65;
              0x20;
              0x31;
              0x78;
              0x25;
              0x20;
              0x41;
              0x6c;
              0x70;
              0x68;
              0x61;
              0x20;
              0xc9;
              0xd800;
              0xd83d;
              0xde00;
            |],
          "3:variable 4:- 7:variable 8:- 12:keyword 13:- 16:number 17:- \
           22:variable 23:- 24:- 25:- 26:- 27:-",
          [
            Some 0;
            Some (-2);
            Some (-2);
            Some (-2);
            Some (-2);
            Some (-2);
            Some (-2);
            Some 0;
            Some 0;
          ] );
      ];
      [
        ( text "repeat ( {",
          "6:keyword 7:- 8:- 9:- 10:-",
          [
            Some 6;
            Some 4;
            Some 4;
            Some 4;
            Some 4;
            Some 4;
            Some 4;
            Some 6;
            Some 6;
          ] );
        ( text "}",
          "1:-",
          [
            Some 4;
            Some 2;
            Some 2;
            Some 2;
            Some 2;
            Some 2;
            Some 2;
            Some 4;
            Some 4;
          ] );
        ( text ")",
          "1:-",
          [
            Some 2;
            Some 0;
            Some 0;
            Some 0;
            Some 0;
            Some 0;
            Some 0;
            Some 2;
            Some 2;
          ] );
        ( text "UNTIL",
          "5:keyword",
          [
            Some 0;
            Some (-2);
            Some (-2);
            Some (-2);
            Some (-2);
            Some (-2);
            Some (-2);
            Some 0;
            Some 0;
          ] );
        ( text "end",
          "3:keyword",
          [
            Some (-2);
            Some (-4);
            Some (-4);
            Some (-4);
            Some (-4);
            Some (-4);
            Some (-4);
            Some (-2);
            Some (-2);
          ] );
        ( text "(else)",
          "1:- 5:keyword 6:-",
          [
            Some (-2);
            Some (-4);
            Some (-4);
            Some (-4);
            Some (-4);
            Some (-4);
            Some (-4);
            Some (-2);
            Some (-2);
          ] );
        ( text "tableXconcat table.concat math-sin",
          "12:builtin 13:- 25:builtin 26:- 34:builtin",
          [
            Some (-2);
            Some (-4);
            Some (-4);
            Some (-4);
            Some (-4);
            Some (-4);
            Some (-4);
            Some (-2);
            Some (-2);
          ] );
      ];
    ]
