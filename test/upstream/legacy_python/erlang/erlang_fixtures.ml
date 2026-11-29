(* Observed with @codemirror/legacy-modes 6.5.5 (cee55a6909d5497a48960d19ed7d53ce8e5d59a7)
   and @codemirror/streamparser 6.0.0. Spans use UTF-16 end offsets and "-" for null. *)

let text = Codemirror_ml_legacy_modes.Mode.text

let units values =
  match
    Codemirror_ml_legacy_modes.Mode.Text.of_code_units (Array.of_list values)
  with
  | Ok text -> text
  | Error _ -> failwith "invalid fixture code unit"

let cases =
  [
    ( "attributes and comments",
      4,
      None,
      [
        ( text "\t% full line",
          "1:- 12:comment",
          [ ("", Some 0); ("end", Some 0) ] );
        ( text "-module(sample).",
          "7:attribute 8:- 14:atom 15:- 16:-",
          [ ("", Some 0); (")", Some 0) ] );
        ( text "-type t() :: integer().",
          "5:def 6:- 7:tag 8:- 9:- 10:- 11:- 12:- 13:- 20:property 21:- 22:- \
           23:-",
          [ ("", Some 0) ] );
        ( text "-spec f(atom(), list()) -> number().",
          "5:def 6:- 7:tag 8:- 12:property 13:- 14:- 15:- 16:- 20:property \
           21:- 22:- 23:- 24:- 26:- 27:- 33:property 34:- 35:- 36:-",
          [] );
        ( text "-export_type([t/0]). -opaque s() :: binary().",
          "12:def 13:- 14:- 17:meta 18:- 19:- 20:- 21:- 28:def 29:- 30:tag \
           31:- 32:- 33:- 34:- 35:- 36:- 42:property 43:- 44:- 45:-",
          [] );
        ( text "- spec -opaque abc. -Äbad. -ß@ä. -﻿type x.",
          "6:attribute 7:- 8:operator 14:atom 15:- 18:atom 19:- 20:- \
           21:operator 25:variable 26:- 27:- 29:attribute 30:- 31:atom 32:- \
           33:- 39:attribute 40:- 41:atom 42:-",
          [] );
      ],
      [] );
    ( "words and lookahead",
      4,
      None,
      [
        ( text "ÄVar À Ø Ö Þ _unused ßatom ø@ÿ ×÷ ÇÛ àA é_true true false TRUE",
          "4:variable 5:- 6:variable 7:- 8:variable 9:- 10:variable 11:- \
           12:variable 13:- 20:variable 21:- 26:atom 27:- 30:atom 31:- 32:- \
           33:- 34:- 36:variable 37:- 39:atom 40:- 46:atom 47:- 51:atom 52:- \
           57:atom 58:- 62:variable",
          [] );
        ( text
            "after begin catch case cond end fun if let of query receive try \
             when.",
          "5:keyword 6:- 11:keyword 12:- 17:keyword 18:- 22:keyword 23:- \
           27:keyword 28:- 31:keyword 32:- 35:keyword 36:- 38:keyword 39:- \
           42:keyword 43:- 45:keyword 46:- 51:keyword 52:- 59:keyword 60:- \
           63:keyword 64:- 68:keyword 69:-",
          [] );
        ( text
            "and andalso band bnot bor bsl bsr bxor div not or orelse rem xor.",
          "3:operator 4:- 11:operator 12:- 16:operator 17:- 21:operator 22:- \
           25:operator 26:- 29:operator 30:- 33:operator 34:- 38:operator 39:- \
           42:operator 43:- 46:operator 47:- 49:operator 50:- 56:operator 57:- \
           60:operator 61:- 64:operator 65:-",
          [] );
        ( text
            "put(0), erlang \t: put(0), foo:put(0), foo:is_atom(0), \
             erlang:is_atom(X), atom(42), ff(0).",
          "3:builtin 4:- 5:number 6:- 7:- 8:- 14:builtin 16:- 17:- 18:- \
           21:builtin 22:- 23:number 24:- 25:- 26:- 29:tag 30:- 33:tag 34:- \
           35:number 36:- 37:- 38:- 41:tag 42:- 49:property 50:- 51:number \
           52:- 53:- 54:- 60:builtin 61:- 68:builtin 69:- 70:variable 71:- \
           72:- 73:- 77:property 78:- 80:number 81:- 82:- 83:- 85:tag 86:- \
           87:number 88:- 89:-",
          [] );
        ( text
            "erlang:foo(), other : foo, 'quoted name'  : f(), 'quoted name' \
             (X).",
          "6:builtin 7:- 10:tag 11:- 12:- 13:- 14:- 19:tag 20:- 21:- 22:- \
           25:atom 26:- 27:- 40:tag 42:- 43:- 44:- 45:tag 46:- 47:- 48:- 49:- \
           62:tag 63:- 64:- 65:variable 66:- 67:-",
          [] );
        ( text "f / 01 'fun name'\t/ 1 case/9 _F/2 % tail",
          "5:meta 6:number 7:- 21:meta 22:- 28:meta 29:- 31:variable \
           32:operator 33:number 34:- 40:comment",
          [] );
        (text "false % comment", "5:atom 6:- 15:comment", [ ("", Some 0) ]);
        ( text "is_integer. ?  CASE@Ä #  béz δ <> |>.",
          "10:atom 11:- 12:- 21:macroName 22:- 28:bracket 29:- 30:- 31:- \
           32:operator 33:operator 34:- 35:- 36:operator 37:-",
          [] );
      ],
      [] );
    ( "numbers characters and punctuation",
      4,
      None,
      [
        ( text "123 36#aZ 3# 1.2 1.2e+3 1.2E-5 1.2e+ 1.2e 3. 2e3.",
          "3:number 4:- 9:number 10:- 11:number 14:bracket 15:- 16:number 17:- \
           23:number 24:- 30:number 31:- 34:number 35:atom 36:operator 37:- \
           40:number 41:atom 42:- 43:number 44:- 45:- 46:number 48:atom 49:-",
          [] );
        ( text
            "$a $ $\\b $\\' $\\\" $\\\\ $\\0777 $\\^Q $\\^9 $\\xQz $\\x{gZ3} \
             $\\x{} $\\x1 $\\9 $\\q $😀 $",
          "2:number 3:- 5:number 8:number 9:- 12:number 13:- 16:number 17:- \
           20:number 21:- 26:number 27:number 28:- 32:number 33:- 35:error \
           36:- 37:number 38:- 43:number 44:- 52:number 53:- 55:error 56:atom \
           57:- 58:- 59:- 61:error 63:atom 64:- 66:error 67:number 68:- \
           70:error 71:atom 72:- 74:number 75:- 76:- 77:number",
          [] );
        ( text
            "->>,;; --- <<<< >>>> }]) ( [ { |= || | ! != <= >= =< =:= === =/= \
             /= <- +/- **** +: :",
          "2:- 3:operator 4:- 5:- 6:- 7:- 8:operator 9:operator 10:operator \
           11:- 13:- 15:- 16:- 18:- 20:- 21:- 22:- 23:- 24:- 25:- 26:- 27:- \
           28:- 29:- 30:- 31:- 32:- 33:operator 34:- 36:operator 37:- 38:- \
           39:- 40:operator 41:- 42:operator 43:operator 44:- 45:operator \
           46:operator 47:- 49:operator 50:- 52:operator 53:- 56:operator 57:- \
           59:operator 60:operator 61:- 64:operator 65:- 67:operator 68:- \
           70:operator 71:- 72:operator 73:operator 74:operator 75:- \
           76:operator 77:operator 78:operator 79:operator 80:- 81:operator \
           82:- 83:- 84:-",
          [] );
        ( units
            [
              0x61;
              0xd800;
              0x62;
              0xdf00;
              0x3f;
              0x151;
              0x20;
              0x23;
              0xe5;
              0x20;
              0x3f;
              0x2003;
              0x6e;
              0x61;
              0x6d;
              0x65;
              0x20;
              0x85;
              0x2028;
              0x2d;
              0x66;
              0x6f;
              0x6f;
              0x2e;
            ],
          "1:atom 2:- 3:atom 4:- 5:macroName 6:- 7:- 9:bracket 10:- \
           16:macroName 17:- 18:- 19:- 20:operator 23:atom 24:-",
          [] );
      ],
      [] );
    ( "quotes and copied state",
      4,
      None,
      [
        ( text "run() -> \"begin\\",
          "3:tag 4:- 5:- 6:- 8:- 9:- 16:string",
          [ ("", None); ("end", None); (")", None) ] );
        (text "", "", [ ("", None); ("when", None) ]);
        (text "\\\" and 😀", "9:string", [ ("of", None) ]);
      ],
      [
        [
          ( text "continued\", ok.",
            "10:string 11:- 12:- 14:atom 15:-",
            [ ("", Some 0); (",", Some 0) ] );
          ( text "-type t() :: term().",
            "5:def 6:- 7:tag 8:- 9:- 10:- 11:- 12:- 13:- 17:tag 18:- 19:- 20:-",
            [ ("", Some 0) ] );
        ];
        [
          (text "end", "3:string", [ ("", None); ("catch", None) ]);
          ( text "closed\" +",
            "7:string 8:- 9:operator",
            [ ("", Some 11); ("end", None) ] );
        ];
      ] );
    ( "multiline quoted atom",
      4,
      None,
      [
        ( text "f() -> 'open\\'",
          "1:tag 2:- 3:- 4:- 6:- 7:- 14:atom",
          [ ("", None); ("end", None) ] );
        (text ")", "1:atom", [ ("", None); (")", None) ]);
        ( text "rest' / 2",
          "5:atom 6:- 7:operator 8:- 9:number",
          [ ("", Some 9); ("when", Some 9) ] );
        ( text "'f'/11 'a' 'b\\'c'('')",
          "5:meta 6:number 7:- 10:atom 11:- 17:tag 18:- 20:atom 21:-",
          [ ("", Some 9); ("of", None) ] );
      ],
      [] );
    ( "indentation and copied stack",
      8,
      Some 13,
      [
        ( text "\tf(",
          "1:- 2:tag 3:-",
          [
            ("when", Some 15); (" when", Some 10); ("", Some 10); (")", Some 9);
          ] );
        (text ").", "1:- 2:-", [ ("", Some 0); ("end", Some 0) ]);
        ( text "f(X)",
          "1:tag 2:- 3:variable 4:-",
          [ ("", Some 0); ("when", Some 0); (" when", Some 0) ] );
        (text "  when", "2:- 6:keyword", [ ("", Some 4); ("end", Some 4) ]);
        ( text "    is_integer(X) ->",
          "4:- 14:builtin 15:- 16:variable 17:- 18:- 20:-",
          [ ("", Some 2); (",", Some 2); ("end", None) ] );
        ( text "\tcase X of",
          "1:- 5:keyword 6:- 7:variable 8:- 10:keyword",
          [ ("", Some 10); ("after", Some 8); ("end", Some 8); ("of", Some 8) ]
        );
        ( text "\t  {a, A} ->",
          "3:- 4:- 5:atom 6:- 7:- 8:variable 9:- 10:- 12:-",
          [ ("", Some 12); (")", None); (",", Some 2); ("of", Some 8) ] );
      ],
      [
        [
          ( text "\t    [A,",
            "5:- 6:- 7:variable 8:-",
            [
              ("", Some 13);
              ("]", Some 12);
              (",", Some 2);
              ("||", Some 2);
              ("|||", Some 13);
            ] );
          ( text "\t     B];",
            "6:- 7:variable 8:- 9:-",
            [ ("", Some 10); ("of", Some 8); ("end", Some 8) ] );
          ( text "\t  _ ->",
            "3:- 4:variable 5:- 7:-",
            [ ("", Some 12); ("of", Some 8); ("end", Some 8) ] );
          ( text "\t    ok",
            "5:- 7:atom",
            [ ("", Some 14); ("of", Some 8); ("end", Some 8) ] );
          ( text "\tend.",
            "1:- 4:keyword 5:-",
            [ ("", Some 0); ("of", Some 0); ("end", Some 0) ] );
          ( text "-type t() :: term().",
            "5:def 6:- 7:tag 8:- 9:- 10:- 11:- 12:- 13:- 17:tag 18:- 19:- 20:-",
            [ ("", Some 0) ] );
        ];
        [
          ( text "\t    foo(A, {b, B},",
            "5:- 8:tag 9:- 10:variable 11:- 12:- 13:- 14:atom 15:- 16:- \
             17:variable 18:- 19:-",
            [ ("", Some 16); (")", Some 15); ("]", Some 15); ("|", Some 2) ] );
          ( text "\t        [A,B])",
            "9:- 10:- 11:variable 12:- 13:variable 14:- 15:-",
            [
              ("", Some 19); ("end", Some 8); ("of", Some 8); ("after", Some 8);
            ] );
          (text "\tend.", "1:- 4:keyword 5:-", [ ("", Some 0); ("end", Some 0) ]);
        ];
      ] );
    ( "stack reductions",
      4,
      None,
      [
        (text "f() ->", "1:tag 2:- 3:- 4:- 6:-", [ ("", Some 2); ("end", None) ]);
        ( text "  #rec.field",
          "2:- 6:bracket 7:- 12:atom",
          [ ("", Some 6); ("when", Some 6); ("end", None) ] );
        ( text "  try do()",
          "2:- 5:keyword 6:- 8:tag 9:- 10:-",
          [ ("", Some 4); ("catch", Some 2); ("after", Some 2) ] );
        ( text "  of",
          "2:- 4:keyword",
          [ ("", Some 4); ("end", Some 2); ("  end", Some 4) ] );
        ( text "  A when flag ->",
          "2:- 3:variable 4:- 8:keyword 9:- 13:atom 14:- 16:-",
          [ ("", Some 4); ("end", Some 2); ("catch", Some 2) ] );
        ( text "    receive",
          "4:- 11:keyword",
          [ ("", Some 6); ("end", Some 4); ("after", Some 4) ] );
        ( text "      go ->",
          "6:- 8:atom 9:- 11:-",
          [ ("", Some 8); ("end", Some 4); ("after", Some 4) ] );
        ( text "        fun",
          "8:- 11:keyword",
          [ ("", Some 10); ("(", Some 11); ("end", Some 8) ] );
        ( text "        fun f/2",
          "8:- 11:keyword 12:- 15:meta",
          [ ("", Some 10); ("(", Some 11); ("end", Some 8) ] );
        ( text "        [X ||",
          "8:- 9:- 10:variable 11:- 13:operator",
          [ ("", Some 9); ("]", Some 8); (">>", Some 8); ("|||", Some 9) ] );
        ( text "         X <- <<1, 2>>],",
          "9:- 10:variable 11:- 13:operator 14:- 16:- 17:number 18:- 19:- \
           20:number 22:- 23:- 24:-",
          [ ("", Some 8); ("end", Some 4); (",", Some 2) ] );
        (text "    after", "4:- 9:keyword", [ ("", Some 6); ("end", Some 4) ]);
        ( text "      end",
          "6:- 9:keyword",
          [ ("", Some 4); ("catch", Some 2); ("end", Some 2) ] );
        (text "  catch", "2:- 7:keyword", [ ("", Some 4); ("after", Some 2) ]);
        ( text "    begin A = 1 +",
          "4:- 9:keyword 10:- 11:variable 12:- 13:operator 14:- 15:number 16:- \
           17:operator",
          [ ("", Some 12); ("end", Some 4) ] );
        (text "    end", "4:- 7:keyword", [ ("", Some 4); ("after", Some 2) ]);
        (text "  after", "2:- 7:keyword", [ ("", Some 4); ("end", Some 2) ]);
        ( text "  end;",
          "2:- 5:keyword 6:-",
          [ ("", Some 0); ("end", Some 0); ("catch", Some 0) ] );
        ( text "-spec t() :: term().",
          "5:def 6:- 7:tag 8:- 9:- 10:- 11:- 12:- 13:- 17:tag 18:- 19:- 20:-",
          [ ("", Some 0) ] );
      ],
      [] );
    ( "malformed nesting and prefix indent",
      4,
      None,
      [
        ( text "a b +",
          "1:atom 2:- 3:atom 4:- 5:operator",
          [
            ("", Some 0);
            ("catch", Some 0);
            ("end", None);
            ("after", None);
            ("of", None);
            (")", None);
            (",", Some 2);
            ("||", Some 2);
            (" ||", Some 0);
          ] );
        (text "a ;", "1:atom 2:- 3:-", [ ("", Some 0); ("end", Some 0) ]);
        ( text "-type t() :: term()",
          "5:def 6:- 7:tag 8:- 9:- 10:- 11:- 12:- 13:- 17:tag 18:- 19:-",
          [ ("", Some 0); ("end", None) ] );
        (text "%% keep stack", "13:comment", [ ("", Some 0); ("end", None) ]);
        ( text "a [",
          "1:atom 2:- 3:-",
          [
            ("", Some 3);
            ("]", Some 2);
            (")", Some 2);
            (">>", Some 2);
            (" ]", Some 3);
            ("].", Some 2);
          ] );
        ( text " a >",
          "1:- 2:atom 3:- 4:operator",
          [
            ("", Some 3);
            ("catch", Some 3);
            ("end", None);
            (">>", Some 2);
            (",", Some 3);
            ("|", Some 3);
          ] );
        ( text "  a = +",
          "2:- 3:atom 4:- 5:operator 6:- 7:operator",
          [
            ("", Some 3);
            ("catch", Some 3);
            ("end", None);
            (",", Some 3);
            ("||", Some 3);
          ] );
        (text " ] .", "1:- 2:- 3:- 4:-", [ ("", Some 0); ("end", Some 0) ]);
        ( text "{a}, #x.field.",
          "1:- 2:atom 3:- 4:- 5:- 7:bracket 8:- 13:atom 14:-",
          [ ("", Some 0); ("end", Some 0) ] );
      ],
      [] );
  ]
