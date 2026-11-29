open Harness

let () =
  let mode = Legacy.Clojure.clojure in
  Fixture_clojure.check mode;
  check_copy mode ~prefix:[ "(custom" ] ~diverge:[ "  arg)" ] ~probe:"argument";
  check_copy mode ~prefix:[ "(str \"one" ] ~diverge:[ " two\")" ] ~probe:"three";
  let mode = Legacy.Commonlisp.common_lisp in
  Fixture_commonlisp.check mode;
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
