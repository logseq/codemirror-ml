(* Behavioral fixtures captured from @codemirror/legacy-modes 6.5.5
   and @codemirror/streamparser 6.0.0. *)

open Codemirror_ml_legacy_modes
open Mode.Parser
module Keys = Codemirror_ml_state.Typed_key
module Data = Codemirror_ml_state.Editor_state.Language_data

let utf16 units = Result.get_ok (Mode.Text.of_code_units units)
let metadata_of mode = Option.get mode.language_data

let rec find : type a. a Keys.t -> Data.value list -> a option =
 fun key -> function
  | [] -> None
  | Data.Value (candidate, value) :: rest -> (
      match Keys.equal key candidate with
      | Some Keys.Refl -> Some value
      | None -> find key rest)

let check_line case mode state text tokens indents =
  let stream = Mode.Stream.create ~tab_size:4 ~indent_unit:2 text in
  if Mode.Stream.eol stream then mode.blank_line state 2;
  List.iter
    (fun (expected_end, expected_style) ->
      let start = Mode.Stream.pos stream in
      Mode.Stream.set_start stream start;
      let style = mode.token stream state in
      let stop = Mode.Stream.pos stream in
      if stop <> expected_end || style <> expected_style then
        failwith
          (Printf.sprintf "%s: token at %d ended at %d (%s), expected %d (%s)"
             case start stop
             (Option.value ~default:"<none>" style)
             expected_end
             (Option.value ~default:"<none>" expected_style)))
    tokens;
  if not (Mode.Stream.eol stream) then failwith (case ^ ": missing tokens");
  List.iter
    (fun (next, expected) ->
      let actual = mode.indent state (Mode.text next) ~unit_width:2 in
      if actual <> expected then
        failwith (Printf.sprintf "%s: wrong indentation before %S" case next))
    indents

open Python

let custom =
  mk_python ~version:2. ~hanging_indent:6 ~single_line_string_errors:true
    ~delimiters:(pattern {|^[~(){}\[\]:.]|})
    ~single_delimiters:(pattern "^=") ~single_operators:(pattern "^::")
    ~double_operators:(pattern "^!") ~double_delimiters:(pattern "^~~")
    ~triple_delimiters:(pattern "^@@@") ~operators:(pattern "^%+")
    ~identifiers:(pattern {|^\$?\w+|})
    ~extra_keywords:[ "unless"; "elsif[0-9]" ] ~extra_builtins:[ "xyz" ] ()

let custom_global =
  mk_python ~operators:(pattern ~flags:"g" "@+")
    ~single_delimiters:(pattern {|^[$\\]|}) ()

let () =
  let mode = python in
  let state = mode.start_state 2 in
  let line = check_line "keywords and definitions" in
  line mode state
    (Mode.text "@staticmethod")
    [ (1, Some "meta"); (13, Some "meta") ]
    [];
  line mode state (Mode.text "@ pkg.fn")
    [
      (1, Some "operator");
      (2, None);
      (5, Some "variable");
      (6, None);
      (8, Some "property");
    ]
    [];
  line mode state
    (Mode.text "async def pú😀(self, cls): # comment")
    [
      (5, Some "keyword");
      (6, None);
      (9, Some "keyword");
      (10, None);
      (14, Some "def");
      (15, None);
      (19, Some "self");
      (20, None);
      (21, None);
      (24, Some "self");
      (25, None);
      (26, None);
      (27, None);
      (36, Some "comment");
    ]
    [];
  line mode state
    (Mode.text "\tprint(self.None, cls.len, nonlocal_)")
    [
      (1, None);
      (6, Some "builtin");
      (7, None);
      (11, Some "self");
      (12, None);
      (16, Some "property");
      (17, None);
      (18, None);
      (21, Some "self");
      (22, None);
      (25, Some "property");
      (26, None);
      (27, None);
      (36, Some "variable");
      (37, None);
    ]
    [];
  line mode state
    (Mode.text "from π import é as â")
    [
      (4, Some "keyword");
      (5, None);
      (6, Some "variable");
      (7, None);
      (13, Some "keyword");
      (14, None);
      (15, Some "variable");
      (16, None);
      (18, Some "keyword");
      (19, None);
      (20, Some "variable");
    ]
    [];
  line mode state
    (Mode.text "and or not is None FALSE False __debug__ …")
    [
      (3, Some "keyword");
      (4, None);
      (6, Some "keyword");
      (7, None);
      (10, Some "keyword");
      (11, None);
      (13, Some "keyword");
      (14, None);
      (18, Some "keyword");
      (19, None);
      (24, Some "variable");
      (25, None);
      (30, Some "keyword");
      (31, None);
      (40, Some "builtin");
      (41, None);
      (42, Some "variable");
    ]
    [];
  ()

let () =
  let mode = python in
  let state = mode.start_state 2 in
  let line = check_line "ASCII word boundaries in non-ASCII names" in
  line mode state (Mode.text "defé read")
    [ (3, Some "keyword"); (4, Some "def"); (5, None); (9, Some "def") ]
    [];
  line mode state
    (Mode.text "None💡 absµ self漢")
    [
      (4, Some "keyword");
      (6, Some "variable");
      (7, None);
      (10, Some "builtin");
      (11, Some "variable");
      (12, None);
      (16, Some "self");
      (17, Some "variable");
    ]
    [];
  line mode state
    (utf16 [| 0x61; 0xa0; 0x62; 0x20; 0xd800; 0x3d; 0x78; 0xdc00 |])
    [
      (1, Some "variable");
      (2, None);
      (3, Some "variable");
      (4, None);
      (5, Some "variable");
      (6, Some "operator");
      (8, Some "variable");
    ]
    [];
  ()

let () =
  let mode = python in
  let state = mode.start_state 2 in
  let line = check_line "operators and punctuation" in
  line mode state
    (Mode.text "x+=a**2 // 3 >>= 1; a != b ... . ? ! @ # comment z")
    [
      (1, Some "variable");
      (3, Some "operator");
      (4, Some "variable");
      (5, Some "operator");
      (6, Some "operator");
      (7, Some "number");
      (8, None);
      (9, Some "operator");
      (10, Some "operator");
      (11, None);
      (12, Some "number");
      (13, None);
      (16, Some "operator");
      (17, None);
      (18, Some "number");
      (19, None);
      (20, None);
      (21, Some "variable");
      (22, None);
      (24, Some "operator");
      (25, None);
      (26, Some "variable");
      (27, None);
      (30, Some "operator");
      (31, None);
      (32, None);
      (33, None);
      (34, Some "error");
      (35, None);
      (36, Some "operator");
      (37, None);
      (38, Some "operator");
      (39, None);
      (48, Some "comment");
      (49, None);
      (50, Some "variable");
    ]
    [];
  line mode state (Mode.text "!!! <>== \\")
    [
      (1, Some "operator");
      (2, Some "operator");
      (3, Some "operator");
      (4, None);
      (8, Some "operator");
      (9, None);
      (10, None);
    ]
    [];
  ()

let () =
  let mode = python in
  let state = mode.start_state 2 in
  let line = check_line "numeric literal order" in
  line mode state
    (Mode.text
       "0 0j 01 0000 12L 0xAB_L 0o7l 0b1_ .9 2.2e-3J 3.J 4e+4j 4E2 5_0. . 00x \
        0o8")
    [
      (1, Some "number");
      (2, None);
      (3, Some "number");
      (4, Some "variable");
      (5, None);
      (6, Some "error");
      (7, Some "number");
      (8, None);
      (9, Some "error");
      (10, Some "error");
      (11, Some "error");
      (12, Some "number");
      (13, None);
      (16, Some "number");
      (17, None);
      (23, Some "number");
      (24, None);
      (28, Some "number");
      (29, None);
      (33, Some "number");
      (34, None);
      (36, Some "number");
      (37, None);
      (44, Some "number");
      (45, None);
      (48, Some "number");
      (49, None);
      (54, Some "number");
      (55, None);
      (56, Some "number");
      (58, Some "variable");
      (59, None);
      (63, Some "number");
      (64, None);
      (65, None);
      (66, None);
      (67, Some "error");
      (68, Some "error");
      (69, Some "variable");
      (70, None);
      (71, Some "number");
      (73, Some "variable");
    ]
    [];
  line mode state
    (Mode.text "1.1.2J .4.5 0xFF0b 0x 0_0 ___1 1e- 1.e2 1e_2")
    [
      (6, Some "number");
      (7, None);
      (11, Some "number");
      (12, None);
      (18, Some "number");
      (19, None);
      (20, Some "error");
      (21, Some "variable");
      (22, None);
      (23, Some "number");
      (25, Some "variable");
      (26, None);
      (30, Some "variable");
      (31, None);
      (32, Some "number");
      (33, Some "variable");
      (34, Some "operator");
      (35, None);
      (37, Some "number");
      (39, Some "variable");
      (40, None);
      (44, Some "number");
    ]
    [];
  ()

let () =
  let mode = python in
  let state = mode.start_state 2 in
  let line = check_line "bracket alignment and mismatches" in
  line mode state (Mode.text "if yes:")
    [ (2, Some "keyword"); (3, None); (6, Some "variable"); (7, None) ]
    [ ("", Some 2); (")", Some 2); ("else:", Some 0); ("elif x", Some 0) ];
  line mode state
    (Mode.text "  foo = call(x,")
    [
      (2, None);
      (5, Some "variable");
      (6, None);
      (7, Some "operator");
      (8, None);
      (12, Some "variable");
      (13, None);
      (14, Some "variable");
      (15, None);
    ]
    [ ("", Some 13); (")", Some 12); ("else:", Some 13); ("elif x", Some 13) ];
  line mode state
    (Mode.text "             {(")
    [ (13, None); (14, None); (15, None) ]
    [ ("", Some 15); (")", Some 13); ("else:", Some 15); ("elif x", Some 15) ];
  line mode state
    (Mode.text "                42,")
    [ (16, None); (18, Some "number"); (19, None) ]
    [ ("", Some 15); (")", Some 13); ("else:", Some 15); ("elif x", Some 15) ];
  line mode state
    (Mode.text "             )}")
    [ (13, None); (14, None); (15, None) ]
    [ ("", Some 13); (")", Some 12); ("else:", Some 13); ("elif x", Some 13) ];
  line mode state (Mode.text "  )")
    [ (2, None); (3, None) ]
    [ ("", Some 2); (")", Some 2); ("else:", Some 0); ("elif x", Some 0) ];
  line mode state (Mode.text "  )")
    [ (2, None); (3, Some "error") ]
    [ ("", Some 2); (")", Some 2); ("else:", Some 0); ("elif x", Some 0) ];
  line mode state (Mode.text "again")
    [ (5, Some "variable") ]
    [ ("", Some 0); (")", Some 0); ("else:", Some (-2)); ("elif x", Some (-2)) ];
  ()

let () =
  let mode = python in
  let state = mode.start_state 2 in
  let line = check_line "dedent, inconsistent scopes and lambda" in
  line mode state (Mode.text "if True:")
    [ (2, Some "keyword"); (3, None); (7, Some "keyword"); (8, None) ]
    [ ("", Some 2); (")", Some 2); ("else:", Some 0); ("elif x", Some 0) ];
  line mode state
    (Mode.text "    if False:")
    [
      (4, None); (6, Some "keyword"); (7, None); (12, Some "keyword"); (13, None);
    ]
    [ ("", Some 6); (")", Some 6); ("else:", Some 4); ("elif x", Some 4) ];
  line mode state (Mode.text "     pass")
    [ (5, None); (9, Some "error") ]
    [ ("", Some 2); (")", Some 2); ("else:", Some 2); ("elif x", Some 2) ];
  line mode state (Mode.text "   x")
    [ (3, None); (4, Some "variable") ]
    [ ("", Some 4); (")", Some 4); ("else:", Some 2); ("elif x", Some 2) ];
  line mode state (Mode.text "   # ok")
    [ (3, None); (7, Some "comment") ]
    [ ("", Some 2); (")", Some 2); ("else:", Some 0); ("elif x", Some 0) ];
  line mode state (Mode.text "   return 1")
    [ (3, None); (9, Some "keyword"); (10, None); (11, Some "number") ]
    [ ("", Some 2); (")", Some 2); ("else:", Some 2); ("elif x", Some 2) ];
  line mode state
    (Mode.text "  fn = lambda x:")
    [
      (2, None);
      (4, Some "variable");
      (5, None);
      (6, Some "operator");
      (7, None);
      (13, Some "keyword");
      (14, None);
      (15, Some "variable");
      (16, None);
    ]
    [ ("", Some 2); (")", Some 2); ("else:", Some 0); ("elif x", Some 0) ];
  line mode state (Mode.text "    1")
    [ (4, None); (5, Some "number") ]
    [ ("", Some 4); (")", Some 4); ("else:", Some 2); ("elif x", Some 2) ];
  line mode state (Mode.text "else:")
    [ (4, Some "keyword"); (5, None) ]
    [ ("", Some 2); (")", Some 2); ("else:", Some 0); ("elif x", Some 0) ];
  line mode state (Mode.text "  return 0")
    [ (2, None); (8, Some "keyword"); (9, None); (10, Some "number") ]
    [ ("", Some 0); (")", Some 0); ("else:", Some 0); ("elif x", Some 0) ];
  line mode state (Mode.text "") []
    [ ("", Some 0); (")", Some 0); ("else:", Some 0); ("elif x", Some 0) ];
  ()

let () =
  let mode = python in
  let state = mode.start_state 2 in
  let line = check_line "line continuations and whitespace" in
  line mode state (Mode.text "if x:")
    [ (2, Some "keyword"); (3, None); (4, Some "variable"); (5, None) ]
    [ ("", Some 2); (")", Some 2); ("else:", Some 0); ("elif x", Some 0) ];
  line mode state
    (Mode.text "\tprint(a + \\")
    [
      (1, None);
      (6, Some "builtin");
      (7, None);
      (8, Some "variable");
      (9, None);
      (10, Some "operator");
      (11, None);
      (12, None);
    ]
    [ ("", Some 10); (")", Some 9); ("else:", Some 10); ("elif x", Some 10) ];
  line mode state (Mode.text " z)")
    [ (1, None); (2, Some "variable"); (3, None) ]
    [ ("", Some 4); (")", Some 4); ("else:", Some 2); ("elif x", Some 2) ];
  line mode state (Mode.text " x")
    [ (1, None); (2, Some "error") ]
    [ ("", Some 0); (")", Some 0); ("else:", Some (-2)); ("elif x", Some (-2)) ];
  line mode state (Mode.text "") []
    [ ("", Some 0); (")", Some 0); ("else:", Some (-2)); ("elif x", Some (-2)) ];
  line mode state (Mode.text "    ")
    [ (4, None) ]
    [ ("", Some 2); (")", Some 2); ("else:", Some 0); ("elif x", Some 0) ];
  line mode state (Mode.text "# done")
    [ (6, Some "comment") ]
    [ ("", Some 0); (")", Some 0); ("else:", Some (-2)); ("elif x", Some (-2)) ];
  ()

let () =
  let mode = python in
  let state = mode.start_state 2 in
  let line = check_line "strings, escapes and multiline" in
  line mode state
    (Mode.text "a = U'one' r\"two\\\"\" BR'''three")
    [
      (1, Some "variable");
      (2, None);
      (3, Some "operator");
      (4, None);
      (10, Some "string");
      (11, None);
      (19, Some "string");
      (20, None);
      (30, Some "string");
    ]
    [ ("", None); (")", None); ("else:", None); ("elif x", None) ];
  line mode state
    (Mode.text "  # not a comment")
    [ (17, Some "string") ]
    [ ("", None); (")", None); ("else:", None); ("elif x", None) ];
  line mode state
    (Mode.text "''' b'''gone''' rb\"y\" \"short")
    [
      (3, Some "string");
      (4, None);
      (15, Some "string");
      (16, None);
      (21, Some "string");
      (22, None);
      (28, Some "string");
    ]
    [ ("", Some 0); (")", Some 0); ("else:", Some (-2)); ("elif x", Some (-2)) ];
  line mode state (Mode.text "after")
    [ (5, Some "variable") ]
    [ ("", Some 0); (")", Some 0); ("else:", Some (-2)); ("elif x", Some (-2)) ];
  line mode state (Mode.text "'continued\\")
    [ (11, Some "string") ]
    [ ("", None); (")", None); ("else:", None); ("elif x", None) ];
  line mode state
    (Mode.text "through' r'' f''")
    [
      (8, Some "string");
      (9, None);
      (12, Some "string");
      (13, None);
      (16, Some "string");
    ]
    [ ("", Some 0); (")", Some 0); ("else:", Some (-2)); ("elif x", Some (-2)) ];
  ()

let () =
  let mode = python in
  let state = mode.start_state 2 in
  let line = check_line "format strings and nested expressions" in
  line mode state
    (Mode.text "f\"x {a!r} {{ok}} { {'k': f'{v}'} } }\"")
    [
      (4, Some "string");
      (5, None);
      (6, Some "variable");
      (7, Some "operator");
      (8, Some "variable");
      (9, None);
      (12, Some "string");
      (16, Some "string");
      (17, Some "string");
      (18, None);
      (19, None);
      (20, None);
      (23, Some "string");
      (24, None);
      (25, None);
      (27, Some "string");
      (28, None);
      (29, Some "variable");
      (30, None);
      (31, Some "string");
      (32, None);
      (33, None);
      (34, None);
      (36, Some "error");
      (37, Some "string");
    ]
    [ ("", Some 0); (")", Some 0); ("else:", Some (-2)); ("elif x", Some (-2)) ];
  line mode state
    (Mode.text "fr'''{foo(.1, #blah)")
    [
      (5, Some "string");
      (6, None);
      (9, Some "variable");
      (10, None);
      (12, Some "number");
      (13, None);
      (14, None);
      (15, None);
      (19, Some "variable");
      (20, None);
    ]
    [ ("", Some 0); (")", Some 0); ("else:", Some 0); ("elif x", Some 0) ];
  line mode state
    (Mode.text " + {2: {3}}} end '''")
    [
      (1, None);
      (2, Some "operator");
      (3, None);
      (4, None);
      (5, Some "number");
      (6, None);
      (7, None);
      (8, None);
      (9, Some "number");
      (10, None);
      (11, None);
      (12, None);
      (20, Some "string");
    ]
    [ ("", Some 0); (")", Some 0); ("else:", Some (-2)); ("elif x", Some (-2)) ];
  line mode state
    (Mode.text "rf\"a{1}b\" f\"{x\"\"")
    [
      (4, Some "string");
      (5, None);
      (6, Some "number");
      (7, None);
      (9, Some "string");
      (10, None);
      (12, Some "string");
      (13, None);
      (14, Some "variable");
      (16, Some "string");
    ]
    [ ("", Some 0); (")", Some 0); ("else:", Some 0); ("elif x", Some 0) ];
  line mode state (Mode.text "f'{x:03}'")
    [
      (2, Some "string");
      (3, None);
      (4, Some "variable");
      (5, None);
      (6, None);
      (7, Some "number");
      (8, None);
      (9, Some "string");
    ]
    [ ("", Some 0); (")", Some 0); ("else:", Some 0); ("elif x", Some 0) ];
  ()

let () =
  let mode = cython in
  let state = mode.start_state 2 in
  let line = check_line "Cython keywords" in
  line mode state
    (Mode.text "cdef public int x")
    [
      (4, Some "keyword");
      (5, None);
      (11, Some "keyword");
      (12, None);
      (15, Some "builtin");
      (16, None);
      (17, Some "variable");
    ]
    [];
  line mode state
    (Mode.text "cpdef readonly ctypedef nogil gil")
    [
      (5, Some "keyword");
      (6, None);
      (14, Some "keyword");
      (15, None);
      (23, Some "keyword");
      (24, None);
      (29, Some "keyword");
      (30, None);
      (33, Some "keyword");
    ]
    [];
  line mode state
    (Mode.text "DEF FLAG = True")
    [
      (3, Some "keyword");
      (4, None);
      (8, Some "variable");
      (9, None);
      (10, Some "operator");
      (11, None);
      (15, Some "keyword");
    ]
    [];
  line mode state
    (Mode.text "ELIF FLAG: include 'value.pxi'")
    [
      (4, Some "keyword");
      (5, None);
      (9, Some "variable");
      (10, None);
      (11, None);
      (18, Some "keyword");
      (19, None);
      (30, Some "string");
    ]
    [];
  line mode state
    (Mode.text "print(x) enum union struct by cimport")
    [
      (5, Some "builtin");
      (6, None);
      (7, Some "variable");
      (8, None);
      (9, None);
      (13, Some "keyword");
      (14, None);
      (19, Some "keyword");
      (20, None);
      (26, Some "keyword");
      (27, None);
      (29, Some "keyword");
      (30, None);
      (37, Some "keyword");
    ]
    [];
  ()

let () =
  let mode = custom in
  let state = mode.start_state 2 in
  let line = check_line "Python 2 and configuration precedence" in
  line mode state
    (Mode.text
       "print exec None ascii buffer unicode async unless elsif7 xyz $class")
    [
      (5, Some "keyword");
      (6, None);
      (10, Some "keyword");
      (11, None);
      (15, Some "builtin");
      (16, None);
      (21, Some "variable");
      (22, None);
      (28, Some "builtin");
      (29, None);
      (36, Some "builtin");
      (37, None);
      (42, Some "variable");
      (43, None);
      (49, Some "keyword");
      (50, None);
      (56, Some "keyword");
      (57, None);
      (60, Some "builtin");
      (61, None);
      (67, Some "variable");
    ]
    [ ("", Some 0); (")", Some 0); ("else:", Some (-6)); ("elif x", Some (-6)) ];
  line mode state
    (Mode.text "~ ~~ ::: ! @@@ %%% = .xyz")
    [
      (1, None);
      (2, None);
      (4, Some "operator");
      (5, None);
      (7, Some "operator");
      (8, None);
      (9, None);
      (10, Some "operator");
      (11, None);
      (14, Some "operator");
      (15, None);
      (18, Some "operator");
      (19, None);
      (20, Some "error");
      (21, None);
      (22, None);
      (25, Some "property");
    ]
    [ ("", Some 0); (")", Some 0); ("else:", Some (-6)); ("elif x", Some (-6)) ];
  line mode state
    (Mode.text "f'' UR\"old\" fr'new' RB\"old\" br\"new\"")
    [
      (3, Some "string");
      (4, None);
      (11, Some "string");
      (12, None);
      (14, Some "variable");
      (19, Some "string");
      (20, None);
      (22, Some "variable");
      (27, Some "string");
      (28, None);
      (35, Some "string");
    ]
    [ ("", Some 0); (")", Some 0); ("else:", Some (-6)); ("elif x", Some (-6)) ];
  line mode state (Mode.text "if x:")
    [ (2, Some "keyword"); (3, None); (4, Some "variable"); (5, None) ]
    [ ("", Some 2); (")", Some 2); ("else:", Some (-4)); ("elif x", Some (-4)) ];
  line mode state (Mode.text "  foo(")
    [ (2, None); (5, Some "variable"); (6, None) ]
    [ ("", Some 8); (")", Some 2); ("else:", Some 8); ("elif x", Some 8) ];
  line mode state (Mode.text "     2")
    [ (5, None); (6, Some "number") ]
    [ ("", Some 8); (")", Some 2); ("else:", Some 8); ("elif x", Some 8) ];
  line mode state (Mode.text "  )")
    [ (2, None); (3, None) ]
    [ ("", Some 2); (")", Some 2); ("else:", Some (-4)); ("elif x", Some (-4)) ];
  line mode state (Mode.text "'unclosed")
    [ (9, Some "error") ]
    [ ("", None); (")", None); ("else:", None); ("elif x", None) ];
  line mode state (Mode.text "next'")
    [ (5, Some "string") ]
    [ ("", Some 0); (")", Some 0); ("else:", Some (-6)); ("elif x", Some (-6)) ];
  ()

let () =
  let mode = custom_global in
  let state = mode.start_state 2 in
  let line = check_line "global custom matches ignore their index" in
  line mode state
    (Mode.text "abc@ value@@@")
    [
      (1, Some "operator");
      (2, Some "operator");
      (3, Some "operator");
      (4, Some "operator");
      (5, None);
      (8, Some "operator");
      (11, Some "operator");
      (13, Some "operator");
    ]
    [];
  line mode state (Mode.text "$x") [ (1, None); (2, Some "variable") ] [];
  ()

let () =
  let mode = python in
  let state = mode.start_state 2 in
  let line = check_line "copy nested format and scope state" in
  line mode state (Mode.text "if ok:")
    [ (2, Some "keyword"); (3, None); (5, Some "variable"); (6, None) ]
    [ ("", Some 2); ("else:", Some 0) ];
  line mode state
    (Mode.text "  f'''{f'{x}'}")
    [
      (2, None);
      (6, Some "string");
      (7, None);
      (9, Some "string");
      (10, None);
      (11, Some "variable");
      (12, None);
      (13, Some "string");
      (14, None);
    ]
    [ ("", None); ("else:", None) ];
  line mode state
    (Mode.text "  still string")
    [ (14, Some "string") ]
    [ ("", None); ("else:", None) ];
  let copy = mode.copy_state state in
  (let state = copy in
   line mode state (Mode.text "  away'''")
     [ (9, Some "string") ]
     [ ("", Some 2); ("else:", Some 0) ];
   line mode state (Mode.text "  return 0")
     [ (2, None); (8, Some "keyword"); (9, None); (10, Some "number") ]
     [ ("", Some 0); ("else:", Some 0) ];
   ());
  line mode state (Mode.text "  main text")
    [ (11, Some "string") ]
    [ ("", None); ("else:", None) ];
  line mode state (Mode.text "'''")
    [ (3, Some "string") ]
    [ ("", Some 2); ("else:", Some 0) ];
  line mode state (Mode.text "  pass")
    [ (2, None); (6, Some "keyword") ]
    [ ("", Some 0); ("else:", Some 0) ];
  ()

let () =
  let metadata = metadata_of python in
  assert (
    find Mode.autocomplete metadata
    = Some
        [
          "as";
          "assert";
          "break";
          "class";
          "continue";
          "def";
          "del";
          "elif";
          "else";
          "except";
          "finally";
          "for";
          "from";
          "global";
          "if";
          "import";
          "lambda";
          "pass";
          "raise";
          "return";
          "try";
          "while";
          "with";
          "yield";
          "in";
          "False";
          "True";
          "abs";
          "all";
          "any";
          "bin";
          "bool";
          "bytearray";
          "callable";
          "chr";
          "classmethod";
          "compile";
          "complex";
          "delattr";
          "dict";
          "dir";
          "divmod";
          "enumerate";
          "eval";
          "filter";
          "float";
          "format";
          "frozenset";
          "getattr";
          "globals";
          "hasattr";
          "hash";
          "help";
          "hex";
          "id";
          "input";
          "int";
          "isinstance";
          "issubclass";
          "iter";
          "len";
          "list";
          "locals";
          "map";
          "max";
          "memoryview";
          "min";
          "next";
          "object";
          "oct";
          "open";
          "ord";
          "pow";
          "property";
          "range";
          "repr";
          "reversed";
          "round";
          "set";
          "setattr";
          "slice";
          "sorted";
          "staticmethod";
          "str";
          "sum";
          "super";
          "tuple";
          "type";
          "vars";
          "zip";
          "__import__";
          "NotImplemented";
          "Ellipsis";
          "__debug__";
          "exec";
          "print";
        ]);
  assert (
    find Mode.close_brackets metadata
    = Some [ "("; "["; "{"; "'"; "\""; "'''"; "\"\"\"" ]);
  assert (
    find Mode.comment_tokens metadata
    = Some { Mode.line = Some "#"; block = None });
  assert (find Mode.electric_input metadata = None);
  let indent_on_input = Option.get (find Mode.indent_on_input metadata) in
  List.iter
    (fun (input, expected) ->
      assert (indent_on_input (Mode.text input) = expected))
    [
      ("", false);
      ("}", true);
      ("else:", true);
      (" elif x", false);
      ("\t elif ", true);
      ("except ", true);
      ("finally:", true);
      ("except Error:", false);
      ("elif y:", false);
      (" x", false);
      (" ]", true);
    ];
  assert (
    python.name = "python" && cython.name = "python" && custom.name = "python");
  assert (python.merge_tokens && cython.merge_tokens && custom.merge_tokens);
  assert (
    find Mode.autocomplete (metadata_of cython)
    = find Mode.autocomplete metadata)
