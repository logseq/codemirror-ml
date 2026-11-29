open Harness

let check_empty_token (mode : _ Mode.t) style =
  let input = stream 2 "" and state = mode.start_state 2 in
  assert (mode.token input state = style);
  assert (Stream.eol input && Stream.pos input = 0)

let check_code_units (mode : _ Mode.t) units expected =
  let text = Result.get_ok (Mode.Text.of_code_units units) in
  let stream = Stream.create ~tab_size:4 ~indent_unit:2 text in
  assert (tokens mode (mode.start_state 2) stream = expected)

let () =
  let mode = Legacy.Clojure.clojure in
  Fixture_clojure.check mode;
  check_indent_copy mode;
  check_copy mode ~prefix:[ "(custom" ] ~diverge:[ "  arg)" ] ~probe:"argument";
  check_copy mode ~prefix:[ "(str \"one" ] ~diverge:[ " two\")" ] ~probe:"three";
  let mode = Legacy.Commonlisp.common_lisp in
  Fixture_commonlisp.check mode;
  check_indent_copy mode;
  check_copy mode ~prefix:[ "(custom" ] ~diverge:[ "  arg)" ] ~probe:"argument";
  check_copy mode ~prefix:[ "#| one" ] ~diverge:[ " |# tail" ] ~probe:"three";
  let mode = Legacy.Ebnf.ebnf in
  Fixture_ebnf.check mode;
  check_copy mode ~prefix:[ "(* one" ] ~diverge:[ " *) rule" ] ~probe:"three";
  let open Legacy.Mllike in
  Fixture_ocaml.check o_caml;
  Fixture_fsharp.check f_sharp;
  Fixture_sml.check sml;
  check_copy o_caml ~prefix:[ "(* outer (* inner" ] ~diverge:[ "*) *) tail" ]
    ~probe:"middle *)";
  check_copy f_sharp ~prefix:[ "{| unclosed" ] ~diverge:[ "|} tail" ]
    ~probe:"raw";
  check_copy sml ~prefix:[ "\"unclosed" ] ~diverge:[ "\" tail" ] ~probe:"string";
  let mode = Legacy.Haskell.haskell in
  Fixture_haskell.check mode;
  check_copy mode ~prefix:[ "{-# outer {- inner" ] ~diverge:[ "-} #-} tail" ]
    ~probe:"-} continue";
  let mode = Legacy.Elm.elm in
  Fixture_elm.check mode;
  check_copy mode ~prefix:[ "[glsl| unclosed" ] ~diverge:[ "|] tail" ]
    ~probe:"raw";
  let mode = Legacy.Scheme.scheme in
  Fixture_scheme.check mode;
  check_copy mode ~prefix:[ "#; (define [inner" ] ~diverge:[ "]) tail" ]
    ~probe:"x]";
  check_copy mode ~prefix:[ "'(list |open" ] ~diverge:[ "|) tail" ]
    ~probe:"x| y";
  let mode = Legacy.Oz.oz in
  Fixture_oz.check mode;
  check_copy mode
    ~prefix:[ "local X in"; "  fun {" ]
    ~diverge:[ "F X} end end" ] ~probe:"$ Y}";
  let electric = Option.get (metadata Legacy.Oz.indent_on_inut (data mode)) in
  (* Predicates recorded from the pinned [indentOnInut] expression. *)
  List.iter
    (fun (line, expected) -> assert (electric (Mode.text line) = expected))
    [
      ("x", false);
      ("end", true);
      ("friend", true);
      ("elseif", true);
      ("elseif ", false);
      ("end\n", false);
      (" [ x", true);
      ("x]", true);
      ("(then)", false);
      ("finally", true);
      ("  require", true);
      ("endless", false);
      ("do", true);
      ("exported", false);
    ]

let () =
  let open Legacy in
  check_empty_token Clojure.clojure (Some "error");
  check_empty_token Commonlisp.common_lisp (Some "variableName");
  check_empty_token Ebnf.ebnf None;
  check_empty_token Mllike.o_caml (Some "variable");
  check_empty_token Mllike.f_sharp (Some "variable");
  check_empty_token Mllike.sml (Some "variable");
  check_empty_token Haskell.haskell (Some "variable");
  check_empty_token Elm.elm (Some "variable");
  check_empty_token Scheme.scheme (Some "variable");
  check_empty_token Oz.oz (Some "variable")

let () =
  let open Legacy in
  let surrogates = [| 0xd800; 0x61; 0x20; 0xdc00 |] in
  let check_surrogates mode =
    check_code_units mode surrogates
      [ (2, Some "variable"); (1, None); (1, Some "variable") ]
  in
  check_surrogates Clojure.clojure;
  check_surrogates Mllike.o_caml;
  check_surrogates Scheme.scheme;
  check_surrogates Oz.oz;
  check_code_units Commonlisp.common_lisp surrogates
    [ (2, Some "variableName"); (1, None); (1, Some "variableName") ];
  check_code_units Ebnf.ebnf surrogates
    [ (1, None); (1, Some "variableName.special"); (1, None); (1, None) ];
  let check_initial_ascii mode =
    check_code_units mode surrogates
      [ (1, Some "error"); (1, Some "variable"); (1, None); (1, Some "error") ]
  in
  check_initial_ascii Haskell.haskell;
  check_initial_ascii Elm.elm;
  check_code_units Ebnf.ebnf [| 0x27; 0x2028 |] [ (2, Some "property") ]
