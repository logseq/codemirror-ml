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
  check_copy sml ~prefix:[ "\"unclosed" ] ~diverge:[ "\" tail" ] ~probe:"string"
