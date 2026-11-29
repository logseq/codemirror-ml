(* Callback observations from @codemirror/legacy-modes 6.5.5, mode/verilog.js
   (cee55a6909d5497a48960d19ed7d53ce8e5d59a7), using StringStream in Node.
   Tokens are listed by exclusive UTF-16 stop, in raw callback order. An empty
   string denotes no style. CodeMirror's driver merges equal styles later. *)

module Mode = Codemirror_ml_legacy_modes.Mode
module Verilog = Codemirror_ml_legacy_modes.Verilog
module Stream = Mode.Stream
module Text = Mode.Text
module Data = Codemirror_ml_state.Editor_state.Language_data
module Key = Codemirror_ml_state.Typed_key

let token_spans parser state text =
  let stream = Stream.create ~tab_size:4 ~indent_unit:2 text in
  let rec loop spans =
    if Stream.eol stream then List.rev spans
    else
      let start = Stream.pos stream in
      Stream.set_start stream start;
      let style = parser.Mode.Parser.token stream state in
      let stop = Stream.pos stream in
      if stop <= start || stop > Text.length text then
        failwith (Printf.sprintf "Invalid token progress %d..%d" start stop);
      loop ((start, stop, style) :: spans)
  in
  loop []

let expect_tokens label parser state text stops =
  let _, expected =
    List.fold_left
      (fun (start, spans) (stop, style) ->
        let style = if style = "" then None else Some style in
        (stop, (start, stop, style) :: spans))
      (0, []) stops
  in
  let actual = token_spans parser state text in
  if actual <> List.rev expected then
    failwith
      (Printf.sprintf "%s: unexpected tokens %s" label
         (String.concat "; "
            (List.map
               (fun (start, stop, style) ->
                 Printf.sprintf "%d..%d %S" start stop
                   (Option.value style ~default:""))
               actual)))

let show_indent = function None -> "None" | Some width -> string_of_int width

let expect_indent label expected actual =
  if actual <> expected then
    failwith
      (Printf.sprintf "%s: expected indent %s, got %s" label
         (show_indent expected) (show_indent actual))

let trim_start text =
  let length = Text.length text in
  let rec loop pos =
    if pos < length && Stream.is_whitespace_code_unit (Text.get text pos) then
      loop (pos + 1)
    else Text.sub text pos (length - pos)
  in
  loop 0

let check_lines parser state lines =
  List.iter
    (fun (line, indentation, tokens) ->
      let text = Mode.text line and label = Printf.sprintf "%S" line in
      expect_indent label indentation
        (parser.Mode.Parser.indent state (trim_start text) ~unit_width:2);
      if Text.length text = 0 then parser.blank_line state 2;
      expect_tokens label parser state text tokens)
    lines

let literals =
  [
    ( "`define A 42; $display(\"λ🙂\", #12.5, a$b);",
      Some 0,
      [
        (7, "def");
        (8, "");
        (9, "variable");
        (10, "");
        (12, "number");
        (13, "");
        (14, "");
        (22, "meta");
        (23, "bracket");
        (28, "string");
        (29, "");
        (30, "");
        (35, "def");
        (36, "");
        (37, "");
        (40, "variable");
        (41, "bracket");
        (42, "");
      ] );
    ( "` $ #.5 1E-3 1E+3 1.2E_ 1.2E+3 3. 5_0 3e_",
      Some 0,
      [
        (1, "");
        (2, "");
        (3, "");
        (4, "");
        (7, "def");
        (8, "");
        (12, "number");
        (13, "");
        (14, "number");
        (15, "variable");
        (16, "meta");
        (17, "number");
        (18, "");
        (23, "number");
        (24, "");
        (27, "number");
        (28, "variable");
        (29, "meta");
        (30, "number");
        (31, "");
        (32, "number");
        (33, "");
        (34, "");
        (37, "number");
        (38, "");
        (41, "number");
      ] );
    ( "8 'sD 1_2, 'S b, 'b xZ01_, 2'so 71x, 'h FFz?, 7'h_",
      Some 0,
      [
        (9, "number");
        (10, "");
        (11, "");
        (12, "");
        (13, "variable");
        (14, "");
        (15, "variable");
        (16, "");
        (17, "");
        (25, "number");
        (26, "");
        (27, "");
        (35, "number");
        (36, "");
        (37, "");
        (44, "number");
        (45, "");
        (46, "");
        (47, "number");
        (48, "");
        (50, "variable");
      ] );
    ( "1_0'hA 8'B2 4'dx 5'o8 9'hg 'h?_; :=? . -+ > <= != /",
      Some 0,
      [
        (3, "number");
        (6, "number");
        (7, "");
        (8, "number");
        (9, "");
        (11, "variable");
        (12, "");
        (13, "number");
        (14, "");
        (16, "variable");
        (17, "");
        (18, "number");
        (19, "");
        (21, "variable");
        (22, "");
        (23, "number");
        (24, "");
        (26, "variable");
        (27, "");
        (31, "number");
        (32, "");
        (33, "");
        (34, "");
        (36, "meta");
        (37, "");
        (38, "");
        (39, "");
        (41, "meta");
        (42, "");
        (43, "");
        (44, "");
        (45, "");
        (46, "meta");
        (47, "");
        (49, "meta");
        (50, "");
        (51, "meta");
      ] );
    ( "modulex MODULE constructor; __proto__; café🙂a",
      Some 0,
      [
        (7, "variable");
        (8, "");
        (14, "variable");
        (15, "");
        (26, "keyword");
        (27, "");
        (28, "");
        (37, "keyword");
        (38, "");
        (39, "");
        (42, "variable");
        (43, "");
        (44, "");
        (45, "");
        (46, "variable");
      ] );
    ( "wire logic reg end",
      Some 0,
      [
        (4, "keyword");
        (5, "");
        (10, "keyword");
        (11, "");
        (14, "keyword");
        (15, "");
        (18, "keyword");
      ] );
    ("/* tail 🙂", Some 0, [ (10, "comment") ]);
    ("", None, []);
    ( "  still */ if (a) // 🙂",
      None,
      [
        (2, "");
        (10, "comment");
        (11, "");
        (13, "keyword");
        (14, "");
        (15, "bracket");
        (16, "variable");
        (17, "bracket");
        (18, "");
        (23, "comment");
      ] );
    ( "  $error(\"open\\",
      Some 4,
      [ (2, ""); (8, "meta"); (9, "bracket"); (15, "string") ] );
    ( "    spaces escape\" );",
      None,
      [ (4, ""); (18, "string"); (19, ""); (20, "bracket"); (21, "") ] );
    ("\"unterminated", Some 0, [ (13, "string") ]);
    ("wire", Some 0, [ (4, "keyword") ]);
  ]

let inherited_keyword_statements =
  [
    ("constructor", Some 0, [ (11, "keyword") ]);
    ("word;", Some 2, [ (4, "variable"); (5, "") ]);
    ("toString", Some 0, [ (8, "keyword") ]);
    ("word;", Some 2, [ (4, "variable"); (5, "") ]);
    ("__proto__", Some 0, [ (9, "keyword") ]);
    ("word;", Some 2, [ (4, "variable"); (5, "") ]);
    ("wire", Some 0, [ (4, "keyword") ]);
  ]

let contexts =
  [
    ( "module counter;",
      Some 0,
      [ (6, "keyword"); (7, ""); (14, "variable"); (15, "") ] );
    ( "  initial begin",
      Some 2,
      [ (2, ""); (9, "keyword"); (10, ""); (15, "keyword") ] );
    ( "    a = call(1,",
      Some 4,
      [
        (4, "");
        (5, "variable");
        (6, "");
        (7, "meta");
        (8, "");
        (12, "variable");
        (13, "bracket");
        (14, "number");
        (15, "");
      ] );
    ( "             [2,",
      Some 13,
      [ (13, ""); (14, "bracket"); (15, "number"); (16, "") ] );
    ( "              3],",
      Some 14,
      [ (14, ""); (15, "number"); (16, "bracket"); (17, "") ] );
    ("             4", Some 13, [ (13, ""); (14, "number") ]);
    ("            );", Some 12, [ (12, ""); (13, "bracket"); (14, "") ]);
    ( "    a = call(",
      Some 4,
      [
        (4, "");
        (5, "variable");
        (6, "");
        (7, "meta");
        (8, "");
        (12, "variable");
        (13, "bracket");
      ] );
    ("      1", Some 6, [ (6, ""); (7, "number") ]);
    ("    );", Some 4, [ (4, ""); (5, "bracket"); (6, "") ]);
    ( "    a = {1,",
      Some 4,
      [
        (4, "");
        (5, "variable");
        (6, "");
        (7, "meta");
        (8, "");
        (9, "bracket");
        (10, "number");
        (11, "");
      ] );
    ("         2", Some 9, [ (9, ""); (10, "number") ]);
    ("        };", Some 8, [ (8, ""); (9, "bracket"); (10, "") ]);
    ( "    casez (n)",
      Some 4,
      [
        (4, "");
        (9, "keyword");
        (10, "");
        (11, "bracket");
        (12, "variable");
        (13, "bracket");
      ] );
    ("      0:", Some 6, [ (6, ""); (7, "number"); (8, "") ]);
    ( "        a = 1;",
      Some 8,
      [
        (8, "");
        (9, "variable");
        (10, "");
        (11, "meta");
        (12, "");
        (13, "number");
        (14, "");
      ] );
    ("      default :", Some 6, [ (6, ""); (13, "keyword"); (14, ""); (15, "") ]);
    ( "        a = 0;",
      Some 8,
      [
        (8, "");
        (9, "variable");
        (10, "");
        (11, "meta");
        (12, "");
        (13, "number");
        (14, "");
      ] );
    ("    endcase", Some 4, [ (4, ""); (11, "keyword") ]);
    ("    fork", Some 4, [ (4, ""); (8, "keyword") ]);
    ("      do", Some 6, [ (6, ""); (8, "keyword") ]);
    ( "        a = 1;",
      Some 8,
      [
        (8, "");
        (9, "variable");
        (10, "");
        (11, "meta");
        (12, "");
        (13, "number");
        (14, "");
      ] );
    ( "      while (n);",
      Some 6,
      [
        (6, "");
        (11, "keyword");
        (12, "");
        (13, "bracket");
        (14, "variable");
        (15, "bracket");
        (16, "");
      ] );
    ("    join_none", Some 4, [ (4, ""); (13, "keyword") ]);
    ("  end", Some 2, [ (2, ""); (5, "keyword") ]);
    ("endmodule", Some 0, [ (9, "keyword") ]);
    ( "covergroup cg with function sample(int a);",
      Some 0,
      [
        (10, "keyword");
        (11, "");
        (13, "variable");
        (14, "");
        (18, "keyword");
        (19, "");
        (27, "keyword");
        (28, "");
        (34, "variable");
        (35, "bracket");
        (38, "keyword");
        (39, "");
        (40, "variable");
        (41, "bracket");
        (42, "");
      ] );
    ("endgroup", Some 0, [ (8, "keyword") ]);
    ( "import \"DPI-C\" function int f();",
      Some 0,
      [
        (6, "keyword");
        (7, "");
        (14, "string");
        (15, "");
        (23, "keyword");
        (24, "");
        (27, "keyword");
        (28, "");
        (29, "variable");
        (30, "bracket");
        (31, "bracket");
        (32, "");
      ] );
    ( "export \"DPI-C\" task g;",
      Some 0,
      [
        (6, "keyword");
        (7, "");
        (14, "string");
        (15, "");
        (19, "keyword");
        (20, "");
        (21, "variable");
        (22, "");
      ] );
    ( "checker c;",
      Some 0,
      [ (7, "keyword"); (8, ""); (9, "variable"); (10, "") ] );
    ("endchecker", Some 0, [ (10, "keyword") ]);
  ]

let tab_alignment =
  [
    ( "\tcall(7,",
      Some 0,
      [ (1, ""); (5, "variable"); (6, "bracket"); (7, "number"); (8, "") ] );
    ("\t     8", Some 9, [ (6, ""); (7, "number") ]);
    ("\t    );", Some 8, [ (5, ""); (6, "bracket"); (7, "") ]);
    ("\tcall(", Some 0, [ (1, ""); (5, "variable"); (6, "bracket") ]);
    ("\t  9", Some 6, [ (3, ""); (4, "number") ]);
    ("\t);", Some 4, [ (1, ""); (2, "bracket"); (3, "") ]);
  ]

let tlv_scopes =
  [
    ("\\TLV", Some 0, [ (4, "def") ]);
    ("|pipe", Some 3, [ (5, "link") ]);
    ("   @stage", Some 3, [ (4, ""); (9, "number") ]);
    ("      ?$enable", Some 6, [ (7, "meta"); (14, "variable") ]);
    ("         /scope", Some 9, [ (10, "meta"); (15, "number") ]);
    ( "            $value = !$reset ? >>name : m4+foo($$b); ",
      Some 12,
      [
        (18, "meta");
        (20, "meta");
        (22, "meta");
        (28, "variable");
        (30, "meta");
        (32, "");
        (37, "property");
        (39, "");
        (42, "variable");
        (46, "variable");
        (47, "meta");
        (50, "variable");
        (52, "meta");
        (53, "error");
      ] );
    ("            ", Some 12, [ (12, "error") ]);
    ("", Some 12, []);
    ("         !  @stage", Some 12, [ (10, "meta"); (13, ""); (18, "number") ]);
    ("       ?$odd", Some 9, [ (8, "meta"); (12, "variable") ]);
    ("       $word", Some 10, [ (12, "meta") ]);
    ("      \\directive", Some 7, [ (7, ""); (16, "number") ]);
    ("      @stage2", Some 9, [ (7, ""); (13, "number") ]);
    ("         a", Some 9, [ (10, "variable") ]);
    ( "   **m ^a ^^b ^!c >name",
      Some 9,
      [
        (5, "meta");
        (6, "number");
        (8, "meta");
        (9, "number");
        (12, "meta");
        (13, "number");
        (16, "meta");
        (17, "number");
        (19, "");
        (23, "number");
      ] );
    ( "\tabs %tag %+tag %-tag @+=delta @--delay <>pair |-chain /-unit",
      Some 3,
      [
        (1, "invalid");
        (4, "number");
        (6, "meta");
        (9, "number");
        (12, "meta");
        (15, "number");
        (18, "meta");
        (21, "number");
        (23, "");
        (25, "meta");
        (30, "number");
        (32, "");
        (34, "meta");
        (39, "number");
        (41, "");
        (46, "property");
        (49, "meta");
        (54, "number");
        (57, "meta");
        (61, "number");
      ] );
    ("$ $", Some 4, [ (2, ""); (3, "variable") ]);
    ("$!", Some 0, [ (2, "meta") ]);
    ("#", Some 0, [ (1, "tag") ]);
    ("~/", Some 0, [ (2, "meta") ]);
    ("🙂words", Some 0, [ (2, ""); (7, "number") ]);
  ]

let tlv_comments_and_switches =
  [
    ("|pipe", Some 0, [ (5, "link") ]);
    ("   /* first */$after", Some 3, [ (14, "comment"); (20, "variable") ]);
    ("   /* open", Some 3, [ (10, "comment") ]);
    ("\\SV", None, [ (3, "def") ]);
    ( "   */ $abc // rest 🙂",
      None,
      [
        (3, ""); (5, "comment"); (6, ""); (10, "meta"); (11, ""); (21, "comment");
      ] );
    ("   /* no  */$body", Some 0, [ (3, ""); (12, "comment"); (17, "meta") ]);
    ( "   end */[$n];",
      Some 0,
      [
        (3, "");
        (6, "keyword");
        (7, "");
        (9, "meta");
        (10, "bracket");
        (12, "meta");
        (13, "bracket");
        (14, "");
      ] );
    ("\\TLV mentions \\SV", Some 0, [ (17, "def") ]);
    ("module m;", Some 0, [ (6, "keyword"); (7, ""); (8, "variable"); (9, "") ]);
    ( "  M4_foo(a);",
      Some 2,
      [
        (2, "");
        (8, "keyword");
        (9, "bracket");
        (10, "variable");
        (11, "bracket");
        (12, "");
      ] );
    ("  /* SV comment", Some 2, [ (2, ""); (15, "comment") ]);
    ("\\TLV", None, [ (4, "def") ]);
    ("   $x", None, [ (5, "comment") ]);
    ("\\SV", None, [ (3, "def") ]);
    ("   finish */", None, [ (3, ""); (12, "comment") ]);
    ("endmodule", Some 0, [ (9, "keyword") ]);
    ("\\anything", Some 0, [ (9, "def") ]);
    ("\\TLV", Some 0, [ (4, "def") ]);
    ("@stage", Some 3, [ (6, "variableName.special") ]);
  ]

let tlv_active_comments =
  [
    ("/* open", Some 0, [ (2, "comment"); (7, "comment") ]);
    ("\\SV", Some 0, [ (3, "comment") ]);
    ("still  */", Some 0, [ (9, "comment") ]);
    ("line */$a", Some 0, [ (7, "comment"); (9, "variable") ]);
    ("// 😀", Some 0, [ (5, "comment") ]);
    ("m4+FOO", Some 0, [ (6, "keyword.special") ]);
    ("m4_FOO", Some 0, [ (6, "keyword") ]);
    ("   ", Some 0, [ (3, "error") ]);
    ("@+=delta", Some 3, [ (8, "variableName.special") ]);
    ("%+tag", Some 3, [ (5, "tag") ]);
    ("\"a", Some 0, [ (2, "comment") ]);
    ("-phys", Some 0, [ (5, "variable") ]);
    ("!!!|x", Some 0, [ (4, "meta"); (5, "number") ]);
    ("\\SV", Some 1, [ (3, "def") ]);
  ]

let get_data (type a) (key : a Key.t) data =
  let rec find : Data.value list -> a = function
    | [] -> failwith "Missing language data key"
    | Data.Value (other, value) :: rest -> (
        match Key.equal key other with
        | Some Key.Refl -> value
        | None -> find rest)
  in
  find data

let tlv_fractional_scope =
  [
    ("|pipe", Some 0, [ (5, "link") ]);
    ("  word", Some 3, [ (6, "variable") ]);
    ("  @stage", Some 2, [ (3, ""); (8, "number") ]);
    ("next", Some 2, [ (4, "number") ]);
  ]

let check_metadata parser =
  assert (parser.Mode.Parser.name = "verilog");
  assert parser.merge_tokens;
  let data = Option.get parser.language_data in
  assert (
    get_data Mode.comment_tokens data
    = { Mode.line = Some "//"; block = Some { open_ = "/*"; close = "*/" } });
  let indent_on_input = get_data Mode.indent_on_input data in
  let electric =
    match get_data Mode.electric_input data with
    | Mode.Pattern matches -> matches
    | Mode.Disabled -> failwith "Missing electric pattern"
  in
  List.iter
    (fun (line, expected) ->
      let text = Mode.text line in
      assert (indent_on_input text = expected);
      assert (electric text = expected))
    [
      ("[ inside", true);
      ("xyzend", true);
      ("end ", false);
      ("end\n", false);
      ("join_any", true);
      ("endgenerate", true);
      ("xxwhile", true);
      ("endcase", true);
      (" x", false);
    ]

let check_copies parser prefix left right
    (left_indent, right_indent, root_indent) =
  let tokenize state line =
    ignore (token_spans parser state (Mode.text line))
  in
  let state = parser.Mode.Parser.start_state 2 in
  List.iter (tokenize state) prefix;
  let a = parser.copy_state state and b = parser.copy_state state in
  check_lines parser a left;
  check_lines parser b right;
  let indent state = parser.indent state (Mode.text "x") ~unit_width:2 in
  expect_indent "Left copy" left_indent (indent a);
  expect_indent "Right copy" right_indent (indent b);
  expect_indent "Original state" root_indent (indent state)

let check_paren_alignment (parser : _ Mode.t) prefix =
  let next state stream =
    Stream.set_start stream (Stream.pos stream);
    ignore (parser.token stream state)
  in
  let start () =
    let state = parser.start_state 2 in
    List.iter
      (fun line -> ignore (token_spans parser state (Mode.text line)))
      prefix;
    let stream =
      Stream.create ~tab_size:4 ~indent_unit:2 (Mode.text "call(1)")
    in
    next state stream;
    next state stream;
    (state, stream, parser.copy_state state)
  in
  let indent state after =
    parser.indent state (Mode.text after) ~unit_width:2
  in
  (* The default copy from @codemirror/language 6.13.1 shares the paren frame. *)
  let state, stream, copy = start () in
  expect_indent "Pending paren alignment" (Some 2) (indent copy "x");
  next state stream;
  expect_indent "Aligned paren in original" (Some 5) (indent state "x");
  expect_indent "Aligned paren in copy" (Some 5) (indent copy "x");
  expect_indent "Aligned closing paren in copy" (Some 4) (indent copy ")");
  next state stream;
  expect_indent "Closed paren in original" (Some 0) (indent state "x");
  expect_indent "Open paren in copy" (Some 5) (indent copy "x");
  let state, stream, copy = start () in
  ignore (token_spans parser copy (Mode.text " "));
  next state stream;
  expect_indent "Copy resolved paren alignment at start of line" (Some 2)
    (indent state "x")

let () =
  let verilog = Verilog.verilog and tlv = Verilog.tlv in
  check_metadata verilog;
  check_metadata tlv;
  List.iter
    (fun lines -> check_lines verilog (verilog.start_state 2) lines)
    [ literals; contexts; tab_alignment; inherited_keyword_statements ];
  List.iter
    (fun lines -> check_lines tlv (tlv.start_state 2) lines)
    [
      tlv_scopes;
      tlv_comments_and_switches;
      tlv_active_comments;
      tlv_fractional_scope;
    ];
  check_copies verilog
    [ "  task t;"; "    call(1,"; "         \"open\\" ]
    [
      ( "   close\" );",
        None,
        [ (3, ""); (9, "string"); (10, ""); (11, "bracket"); (12, "") ] );
      ("  endtask", Some 2, [ (2, ""); (9, "keyword") ]);
    ]
    [
      ("continued\\", None, [ (10, "string") ]);
      ("next\"", None, [ (5, "string") ]);
      ("         2", Some 9, [ (9, ""); (10, "number") ]);
    ]
    (Some 0, Some 9, None);
  check_copies tlv
    [ "|pipe"; "   @stage"; "/* start" ]
    [
      ("*/", Some 0, [ (2, "comment") ]);
      ("\\SV", Some 0, [ (3, "def") ]);
      ( "module m;",
        Some 0,
        [ (6, "keyword"); (7, ""); (8, "variable"); (9, "") ] );
    ]
    [
      ("remaining", Some 0, [ (9, "comment") ]);
      ("close */$x", Some 0, [ (8, "comment"); (10, "variable") ]);
      ("   @next", Some 0, [ (4, ""); (8, "number") ]);
    ]
    (Some 2, Some 3, Some 0);
  let ill_formed =
    match
      Text.of_code_units
        [| 0xd800; 0x77; 0x69; 0x72; 0x65; 0x20; 0xdfff; 0xd800 |]
    with
    | Ok text -> text
    | Error _ -> assert false
  in
  expect_tokens "Verilog unpaired surrogates" verilog (verilog.start_state 2)
    ill_formed
    [ (1, ""); (5, "keyword"); (6, ""); (7, ""); (8, "") ];
  expect_tokens "TLV unpaired surrogates" tlv (tlv.start_state 2) ill_formed
    [ (5, "variable"); (7, ""); (8, "") ];
  let state = verilog.start_state 2 in
  let indent text = verilog.indent state (Mode.text text) ~unit_width:5 in
  expect_indent "Top sentinel" (Some (-2)) (indent "top");
  expect_indent "Changed indentation unit" (Some 3) (indent "x");
  expect_tokens "Statement opener" verilog state (Mode.text "if")
    [ (2, "keyword") ];
  expect_indent "Statement before a brace" (Some 0) (indent "{");
  expect_indent "Statement before a closing brace" (Some 3) (indent "}");
  check_paren_alignment verilog [];
  check_paren_alignment tlv [ "\\SV" ]
