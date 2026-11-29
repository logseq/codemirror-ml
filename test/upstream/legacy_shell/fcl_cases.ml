(* Token and indentation snapshots from @codemirror/legacy-modes 6.5.5
   (cee55a6909d5497a48960d19ed7d53ce8e5d59a7). *)
open Oracle_cases

let copied_context () =
  let mode = Codemirror_ml_legacy_modes.Fcl.fcl in
  let original = mode.start_state 4 in
  let indent state = mode.indent state Mode.Text.empty ~unit_width:2 in
  assert (indent original = Some (-2));
  let stream =
    Stream.create ~tab_size:4 ~indent_unit:2 (text "  VAR_INPUT value")
  in
  let read state =
    let style = mode.token stream state in
    Stream.set_start stream (Stream.pos stream);
    style
  in
  assert (read original = None);
  assert (read original = Some "keyword");
  let copy = mode.copy_state original in
  assert (indent original = Some 4);
  assert (read copy = None);
  assert (read copy = Some "variable");
  (* StreamLanguage's default shallow copy shares the pending alignment. *)
  assert (indent original = Some 3)

let run () =
  copied_context ();
  check_mode "fcl" Codemirror_ml_legacy_modes.Fcl.fcl ~line:"//"
    ~block:("(*", "*)")
    ~indent_probes:
      [
        "";
        "end_var";
        "END_VAR";
        "end_var ";
        "end_ruleblock";
        "end_function_block";
      ]
    [
      [
        ( text "FUNCTION_BLOCK Test",
          "14:keyword 15:- 19:variable",
          [ Some 1; Some 0; Some 1; Some 1; Some 0; Some 0 ] );
        ( text "\tVAR_INPUT",
          "1:- 10:keyword",
          [ Some 6; Some 4; Some 6; Some 6; Some 4; Some 4 ] );
        ( text "\t\tTemp : REAL;",
          "2:- 6:variable 7:- 8:operator 9:- 13:atom 14:variable",
          [ Some 6; Some 4; Some 6; Some 6; Some 4; Some 4 ] );
        ( text "\tEND_VAR",
          "1:- 8:keyword",
          [ Some 1; Some 0; Some 1; Some 1; Some 0; Some 0 ] );
        ( text "FUZZIFY Temp",
          "7:keyword 8:- 12:variable",
          [ Some 1; Some 0; Some 1; Some 1; Some 0; Some 0 ] );
        ( text "  TERM low := .31E-2;",
          "2:- 6:keyword 7:- 10:variable 11:- 13:operator 14:- 20:number \
           21:variable",
          [ Some 1; Some 0; Some 1; Some 1; Some 0; Some 0 ] );
        ( text "  TERM high := 1.2e+3;",
          "2:- 6:keyword 7:- 11:variable 12:- 14:operator 15:- 21:number \
           22:variable",
          [ Some 1; Some 0; Some 1; Some 1; Some 0; Some 0 ] );
        ( text "END_FUZZIFY",
          "11:keyword",
          [ Some 1; Some 0; Some 1; Some 1; Some 0; Some 0 ] );
        ( text "END_FUNCTION_BLOCK",
          "18:keyword",
          [ Some 0; Some (-2); Some 0; Some 0; Some (-2); Some (-2) ] );
      ];
      [
        ( text "RULEBLOCK default",
          "9:keyword 10:- 17:keyword",
          [ Some 1; Some 0; Some 1; Some 1; Some 0; Some 0 ] );
        ( text " RULE 1 : IF Input IS high AND Output IS low THEN var;",
          "1:- 5:keyword 6:- 7:number 8:- 9:operator 10:- 12:keyword 13:- \
           18:variable 19:- 21:keyword 22:- 26:variable 27:- 30:keyword 31:- \
           37:variable 38:- 40:keyword 41:- 44:variable 45:- 49:keyword 50:- \
           53:variable 54:variable",
          [ Some 1; Some 0; Some 1; Some 1; Some 0; Some 0 ] );
        ( text " ACCU : MAX;",
          "1:- 5:keyword 6:- 7:operator 8:- 11:atom 12:variable",
          [ Some 1; Some 0; Some 1; Some 1; Some 0; Some 0 ] );
        ( text "END_RULEBLOCK",
          "13:keyword",
          [ Some 0; Some (-2); Some 0; Some 0; Some (-2); Some (-2) ] );
        ( text "var_output same-line end_var",
          "10:keyword 11:- 15:variable 16:operator 20:variable 21:- 28:keyword",
          [ Some 0; Some (-2); Some 0; Some 0; Some (-2); Some (-2) ] );
      ];
      [
        ( text "(* multiline start",
          "18:comment",
          [ Some 0; Some 0; Some 0; Some 0; Some 0; Some 0 ] );
        ( text "  crosses via */ then /* cross-close *)",
          "2:- 16:comment 17:- 21:keyword 22:- 39:comment",
          [ Some 0; Some (-2); Some 0; Some 0; Some (-2); Some (-2) ] );
        ( text "  (// line",
          "2:- 10:comment",
          [ Some 0; Some (-2); Some 0; Some 0; Some (-2); Some (-2) ] );
        ( text "\t// line",
          "1:- 8:comment",
          [ Some 0; Some (-2); Some 0; Some 0; Some (-2); Some (-2) ] );
        ( text "NaN true COG cogs 0 00 012 0077 0Xaf 0xZ 14e-2 .e4 1. 0.5",
          "3:atom 4:- 8:atom 9:- 12:atom 13:- 17:atom 18:- 19:number 20:- \
           21:number 22:number 23:- 24:number 26:number 27:- 31:number 32:- \
           36:number 37:- 38:number 40:variable 41:- 46:number 47:- 48:number \
           50:variable 51:- 53:number 54:- 55:number 57:number",
          [ Some 0; Some (-2); Some 0; Some 0; Some (-2); Some (-2) ] );
        ( text "(* end",
          "6:comment",
          [ Some 0; Some 0; Some 0; Some 0; Some 0; Some 0 ] );
        ( text "a * )",
          "5:comment",
          [ Some 0; Some 0; Some 0; Some 0; Some 0; Some 0 ] );
        ( text "*) VAR_OUTPUT",
          "2:comment 3:- 13:keyword",
          [ Some 2; Some 0; Some 2; Some 2; Some 0; Some 0 ] );
        ( text "end_var",
          "7:keyword",
          [ Some 0; Some (-2); Some 0; Some 0; Some (-2); Some (-2) ] );
      ];
      [
        ( text "prefix VAR_INPUT extra",
          "6:variable 7:- 16:keyword 17:- 22:variable",
          [ Some 8; Some 7; Some 8; Some 8; Some 7; Some 7 ] );
        ( text "  ruleblock",
          "2:- 11:keyword",
          [ Some 4; Some 2; Some 4; Some 4; Some 2; Some 2 ] );
        ( text "  END_VAR ",
          "2:- 9:keyword 10:-",
          [ Some 8; Some 7; Some 8; Some 8; Some 7; Some 7 ] );
        ( text "unknown end_ruleblock",
          "7:variable 8:- 21:keyword",
          [ Some 0; Some (-2); Some 0; Some 0; Some (-2); Some (-2) ] );
        ( units
            [|
              0x65;
              0x6e;
              0x64;
              0x5f;
              0x66;
              0x75;
              0x7a;
              0x7a;
              0x69;
              0x66;
              0x79;
              0x20;
              0x43;
              0x61;
              0x66;
              0xe9;
              0x24;
              0x20;
              0xd800;
              0xd83d;
              0xde00;
            |],
          "11:keyword 12:- 17:variable 18:- 21:variable",
          [ Some 0; Some (-2); Some 0; Some 0; Some (-2); Some (-2) ] );
        ( text "prefix var_input",
          "6:variable 7:- 16:keyword",
          [ Some 2; Some 0; Some 2; Some 2; Some 0; Some 0 ] );
        (text "", "", [ Some 2; Some 0; Some 2; Some 2; Some 0; Some 0 ]);
        ( text "/* first comment */",
          "19:comment",
          [ Some 2; Some 0; Some 2; Some 2; Some 0; Some 0 ] );
        ( text "END_VAR",
          "7:keyword",
          [ Some 0; Some (-2); Some 0; Some 0; Some (-2); Some (-2) ] );
      ];
    ]
