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
  check_copy mode ~prefix:[ "(* one" ] ~diverge:[ " *) rule" ] ~probe:"three"
