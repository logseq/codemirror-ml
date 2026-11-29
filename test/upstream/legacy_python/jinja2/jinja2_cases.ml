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

let jinja2 = Jinja2.jinja2

let () =
  let mode = jinja2 in
  let state = mode.start_state 2 in
  let line = check_line "plain text, comments and tag boundaries" in
  line mode state
    (Mode.text "x{z} ## comment")
    [ (1, None); (3, None); (4, None); (5, None); (15, Some "comment") ]
    [];
  line mode state (Mode.text "hello {# one")
    [
      (1, None);
      (2, None);
      (3, None);
      (4, None);
      (5, None);
      (6, None);
      (12, Some "comment");
    ]
    [];
  line mode state
    (Mode.text " two #}}} {{- user -}} {% if true %}")
    [
      (9, Some "comment");
      (10, None);
      (13, Some "tag");
      (14, Some "variable");
      (15, Some "variable");
      (16, Some "variable");
      (17, Some "variable");
      (18, Some "variable");
      (19, Some "variable");
      (22, Some "tag");
      (23, None);
      (25, Some "tag");
      (28, Some "keyword");
      (33, Some "atom");
      (34, Some "variable");
      (36, Some "tag");
    ]
    [];
  line mode state
    (Mode.text "{%endmacro%} #{")
    [
      (2, Some "tag");
      (3, Some "variable");
      (4, Some "variable");
      (5, Some "variable");
      (6, Some "variable");
      (7, Some "variable");
      (8, Some "variable");
      (9, Some "variable");
      (10, Some "variable");
      (12, Some "tag");
      (13, None);
      (14, Some "tag");
      (15, Some "variable");
    ]
    [];
  line mode state
    (Mode.text "{# comment #}#next")
    [ (14, Some "comment"); (15, None); (16, None); (17, None); (18, None) ]
    [];
  line mode state (Mode.text "x#") [ (1, None); (2, None) ] [];
  ()

let () =
  let mode = jinja2 in
  let state = mode.start_state 2 in
  let line = check_line "line statements and continued brackets" in
  line mode state
    (Mode.text "#if x in (foo[1],")
    [
      (1, Some "tag");
      (3, Some "keyword");
      (4, Some "variable");
      (5, Some "variable");
      (8, Some "keyword");
      (9, Some "variable");
      (10, Some "variable");
      (11, Some "variable");
      (12, Some "variable");
      (13, Some "variable");
      (14, Some "variable");
      (15, Some "variable");
      (16, Some "variable");
      (17, Some "variable");
    ]
    [];
  line mode state (Mode.text "  3) and")
    [
      (1, Some "variable");
      (3, Some "number");
      (4, Some "variable");
      (8, Some "keyword");
    ]
    [];
  line mode state (Mode.text " ## comment")
    [ (1, None); (11, Some "comment") ]
    [];
  line mode state
    (Mode.text "#set x = 'unclosed")
    [
      (1, Some "tag");
      (4, Some "keyword");
      (5, Some "variable");
      (6, Some "variable");
      (7, Some "variable");
      (8, Some "operator");
      (9, Some "variable");
      (10, Some "string");
      (11, Some "string");
      (12, Some "string");
      (13, Some "string");
      (14, Some "string");
      (15, Some "string");
      (16, Some "string");
      (17, Some "string");
      (18, Some "string");
    ]
    [];
  line mode state (Mode.text " y'")
    [ (1, Some "string"); (2, Some "string"); (3, Some "string") ]
    [];
  line mode state (Mode.text "#endif")
    [ (1, Some "tag"); (6, Some "keyword") ]
    [];
  line mode state (Mode.text "#a") [ (1, Some "tag"); (2, Some "variable") ] [];
  line mode state (Mode.text "# é😀")
    [
      (1, Some "tag");
      (2, Some "variable");
      (3, Some "variable");
      (4, Some "variable");
      (5, Some "variable");
    ]
    [];
  line mode state (Mode.text "") [] [];
  ()

let () =
  let mode = jinja2 in
  let state = mode.start_state 2 in
  let line = check_line "keywords, signs, numbers and operators" in
  line mode state
    (Mode.text "{%for item in items if true or false %}")
    [
      (2, Some "tag");
      (3, Some "variable");
      (4, Some "variable");
      (5, Some "variable");
      (6, Some "variable");
      (7, Some "variable");
      (8, Some "variable");
      (9, Some "variable");
      (10, Some "variable");
      (13, Some "keyword");
      (14, Some "variable");
      (15, Some "variable");
      (16, Some "variable");
      (17, Some "variable");
      (18, Some "variable");
      (19, Some "variable");
      (22, Some "keyword");
      (27, Some "atom");
      (30, Some "keyword");
      (36, Some "atom");
      (37, Some "variable");
      (39, Some "tag");
    ]
    [];
  line mode state
    (Mode.text "{{ 1+2.3 20.3 -2 [false] (true) {false} :30 *2/3 }}")
    [
      (2, Some "tag");
      (8, Some "number");
      (13, Some "number");
      (14, Some "variable");
      (16, Some "variable");
      (17, Some "variable");
      (18, Some "variable");
      (19, Some "variable");
      (20, Some "variable");
      (21, Some "variable");
      (22, Some "variable");
      (23, Some "variable");
      (24, Some "variable");
      (25, Some "variable");
      (26, Some "variable");
      (27, Some "variable");
      (28, Some "variable");
      (29, Some "variable");
      (30, Some "variable");
      (31, Some "variable");
      (32, Some "variable");
      (33, Some "variable");
      (38, Some "atom");
      (39, Some "variable");
      (40, Some "variable");
      (41, Some "variable");
      (43, Some "number");
      (44, Some "variable");
      (45, Some "operator");
      (48, Some "number");
      (49, Some "variable");
      (51, Some "tag");
    ]
    [];
  line mode state
    (Mode.text "{{foo- +2-~ || true}}")
    [
      (2, Some "tag");
      (3, Some "variable");
      (4, Some "variable");
      (5, Some "variable");
      (7, Some "variable");
      (8, Some "operator");
      (9, Some "number");
      (11, Some "operator");
      (12, Some "variable");
      (13, Some "operator");
      (14, Some "operator");
      (19, Some "atom");
      (21, Some "tag");
    ]
    [];
  line mode state (Mode.text "{{-+1-}}")
    [
      (3, Some "tag"); (4, Some "operator"); (5, Some "number"); (8, Some "tag");
    ]
    [];
  line mode state
    (Mode.text "{% iffoo andé false😀 %}")
    [
      (2, Some "tag");
      (3, Some "variable");
      (4, Some "variable");
      (5, Some "variable");
      (6, Some "variable");
      (7, Some "variable");
      (8, Some "variable");
      (12, Some "keyword");
      (13, Some "variable");
      (19, Some "atom");
      (20, Some "variable");
      (21, Some "variable");
      (22, Some "variable");
      (24, Some "tag");
    ]
    [];
  line mode state
    (Mode.text "{{\t3 true}}")
    [
      (2, Some "tag");
      (3, Some "variable");
      (4, Some "variable");
      (5, Some "variable");
      (6, Some "variable");
      (7, Some "variable");
      (8, Some "variable");
      (9, Some "variable");
      (11, Some "tag");
    ]
    [];
  ()

let () =
  let mode = jinja2 in
  let state = mode.start_state 2 in
  let line = check_line "per-code-unit strings and brackets" in
  line mode state
    (utf16
       [|
         0x7b;
         0x7b;
         0x27;
         0x61;
         0x5c;
         0x27;
         0x62;
         0x27;
         0x20;
         0x22;
         0xd83d;
         0xde00;
         0xd800;
         0x22;
         0x20;
         0x7d;
         0x7d;
       |])
    [
      (2, Some "tag");
      (3, Some "string");
      (4, Some "string");
      (5, Some "string");
      (6, Some "string");
      (7, Some "variable");
      (8, Some "string");
      (9, Some "string");
      (10, Some "string");
      (11, Some "string");
      (12, Some "string");
      (13, Some "string");
      (14, Some "string");
      (15, Some "string");
      (16, Some "string");
      (17, Some "string");
    ]
    [];
  line mode state (Mode.text "{{ 'line")
    [
      (1, Some "string");
      (2, Some "string");
      (3, Some "string");
      (4, Some "string");
      (5, Some "variable");
      (6, Some "variable");
      (7, Some "variable");
      (8, Some "variable");
    ]
    [];
  line mode state
    (Mode.text " two' (arg[3) ] -}}")
    [
      (1, Some "variable");
      (2, Some "variable");
      (3, Some "variable");
      (4, Some "variable");
      (5, Some "string");
      (6, Some "string");
      (7, Some "string");
      (8, Some "string");
      (9, Some "string");
      (10, Some "string");
      (11, Some "string");
      (12, Some "string");
      (13, Some "string");
      (14, Some "string");
      (15, Some "string");
      (16, Some "string");
      (17, Some "string");
      (18, Some "string");
      (19, Some "string");
    ]
    [];
  line mode state (Mode.text "{!a #")
    [
      (1, Some "string");
      (2, Some "string");
      (3, Some "string");
      (4, Some "string");
      (5, Some "string");
    ]
    [];
  line mode state
    (Mode.text "{{ 'x😀' }}")
    [
      (1, Some "string");
      (2, Some "string");
      (3, Some "string");
      (4, Some "string");
      (5, Some "variable");
      (6, Some "variable");
      (7, Some "variable");
      (8, Some "string");
      (9, Some "string");
      (10, Some "string");
      (11, Some "string");
    ]
    [];
  ()

let () =
  let mode = jinja2 in
  let state = mode.start_state 2 in
  let line = check_line "copy open line statement" in
  line mode state (Mode.text "#if (foo[")
    [
      (1, Some "tag");
      (3, Some "keyword");
      (4, Some "variable");
      (5, Some "variable");
      (6, Some "variable");
      (7, Some "variable");
      (8, Some "variable");
      (9, Some "variable");
    ]
    [ ("", None); ("else:", None) ];
  line mode state (Mode.text "  'quote")
    [
      (1, Some "variable");
      (2, Some "variable");
      (3, Some "string");
      (4, Some "string");
      (5, Some "string");
      (6, Some "string");
      (7, Some "string");
      (8, Some "string");
    ]
    [ ("", None); ("else:", None) ];
  let copy = mode.copy_state state in
  (let state = copy in
   line mode state (Mode.text "  away' ])")
     [
       (1, Some "string");
       (2, Some "string");
       (3, Some "string");
       (4, Some "string");
       (5, Some "string");
       (6, Some "string");
       (7, Some "string");
       (8, Some "variable");
       (9, Some "variable");
       (10, Some "variable");
     ]
     [ ("", None); ("else:", None) ];
   line mode state (Mode.text "outside")
     [
       (1, None);
       (2, None);
       (3, None);
       (4, None);
       (5, None);
       (6, None);
       (7, None);
     ]
     [ ("", None); ("else:", None) ];
   ());
  line mode state (Mode.text " } [here' ]")
    [
      (1, Some "string");
      (2, Some "string");
      (3, Some "string");
      (4, Some "string");
      (5, Some "string");
      (6, Some "string");
      (7, Some "string");
      (8, Some "string");
      (9, Some "string");
      (10, Some "variable");
      (11, Some "variable");
    ]
    [ ("", None); ("else:", None) ];
  line mode state (Mode.text " )")
    [ (1, Some "variable"); (2, Some "variable") ]
    [ ("", None); ("else:", None) ];
  line mode state (Mode.text "#endif")
    [ (1, Some "tag"); (6, Some "keyword") ]
    [ ("", None); ("else:", None) ];
  ()

let () =
  let metadata = metadata_of jinja2 in
  assert (jinja2.name = "jinja2" && jinja2.merge_tokens);
  assert (
    find Mode.comment_tokens metadata
    = Some { Mode.line = None; block = Some { open_ = "{#"; close = "#}" } });
  assert (find Jinja2.block_comment_line metadata = Some "##");
  assert (
    find Mode.indent_on_input metadata = None
    && find Mode.electric_input metadata = None)
