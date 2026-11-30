(* Token boundaries and types captured using CodeMirror 5.65.18 runmode. *)

open Codemirror_ml_legacy_modes
open Mode.Parser
module Stream = Mode.Stream

let check mode lines =
  let state = mode.start_state 2 in
  List.iter
    (fun (text, expected) ->
      let stream = Stream.create ~tab_size:4 ~indent_unit:2 (Mode.text text) in
      List.iter
        (fun (expected_end, expected_style) ->
          let start = Stream.pos stream in
          Stream.set_start stream start;
          let actual_style = mode.token stream state in
          let actual_end = Stream.pos stream in
          if actual_end <> expected_end || actual_style <> expected_style then
            failwith
              (Printf.sprintf "%S at %d: expected %d %s, got %d %s" text start expected_end
                 (Option.value ~default:"<plain>" expected_style)
                 actual_end
                 (Option.value ~default:"<plain>" actual_style)))
        expected;
      if not (Stream.eol stream) then failwith ("Missing tokens in " ^ text))
    lines

let () =
  let styled end_ style = (end_, Some style) in
  check Smarty.smarty
    [
      ( "🐚 x{include file=\"a.tpl\" n=12}{* long",
        [
          (4, None); styled 5 "tag"; styled 12 "keyword"; (13, None);
          styled 17 "attribute"; styled 18 "operator"; styled 19 "string";
          styled 25 "string"; (26, None); styled 27 "attribute";
          styled 28 "operator"; styled 30 "number"; styled 31 "tag";
          styled 38 "comment";
        ] );
      ( "comment *}{$user.name|escape}",
        [
          styled 10 "comment"; styled 11 "tag"; styled 16 "variable-2";
          styled 17 "operator"; styled 21 "property"; styled 22 "operator";
          styled 28 "qualifier"; styled 29 "tag";
        ] );
    ];
  check (Smarty.make ~version:V3 ())
    [
      ( "x { plain } {outer {inner} $v}",
        [
          (12, None); styled 13 "tag"; styled 18 "tag"; (19, None);
          styled 20 "tag"; styled 25 "tag"; styled 26 "tag"; (27, None);
          styled 29 "variable-2"; styled 30 "tag";
        ] );
    ];
  check (Smarty.make ~version:V3 ~left_delimiter:"<%" ~right_delimiter:"%>" ())
    [
      ( "x<%outer <%inner%> $x%>",
        [
          (1, None); styled 3 "tag"; styled 8 "tag"; (9, None);
          styled 11 "tag"; styled 16 "tag"; styled 18 "tag"; (19, None);
          styled 21 "variable-2"; styled 23 "tag";
        ] );
    ]
