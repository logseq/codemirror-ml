module Legacy = Codemirror_ml_legacy_modes
module Mode = Legacy.Mode
module Stream = Mode.Stream
module Text = Mode.Text
module Data = Codemirror_ml_state.Editor_state.Language_data
module Key = Codemirror_ml_state.Typed_key

let check name expected actual = if expected <> actual then failwith name

let tokenize (mode : _ Mode.t) state line =
  let stream = Stream.create ~tab_size:4 ~indent_unit:2 line in
  let rec next stalled tokens =
    if Stream.eol stream then List.rev tokens
    else
      let from = Stream.pos stream in
      Stream.set_start stream from;
      let style = mode.token stream state in
      let stop = Stream.pos stream in
      if stop = from && stalled = 9 then failwith "tokenizer made no progress";
      next (if stop = from then stalled + 1 else 0) ((stop, style) :: tokens)
  in
  if Stream.eol stream then mode.blank_line state 2;
  next 0 []

let trace name mode state lines =
  List.iteri
    (fun index (line, tokens) ->
      let actual =
        tokenize mode state line
        |> List.map (fun (stop, style) ->
            Printf.sprintf "%d:%s" stop (Option.value ~default:"-" style))
        |> String.concat " "
      in
      if actual <> tokens then
        failwith
          (Printf.sprintf "%s tokens, line %d\nexpected: %s\nactual: %s" name
             (index + 1) tokens actual))
    lines

let metadata (type a) (key : a Key.t) (mode : _ Mode.t) : a option =
  let rec find : Mode.metadata -> a option = function
    | [] -> None
    | Data.Value (candidate, value) :: rest -> (
        match Key.equal key candidate with
        | Some Key.Refl -> Some value
        | None -> find rest)
  in
  Option.bind mode.language_data find

let utf16 codes = Result.get_ok (Text.of_code_units (Array.of_list codes))

let check_indents (mode : _ Mode.t) state values =
  List.iter
    (fun (after, expected) ->
      check ("indent after " ^ after) expected
        (mode.indent state (Mode.text after) ~unit_width:3))
    values

let julia = Legacy.Julia.julia

(* Token, indentation, and metadata expectations were recorded using
   @codemirror/legacy-modes@6.5.5 and @codemirror/streamparser@6.0.0.
   Each trace gives UTF-16 end offsets and unmerged styles; "-" is null. *)
let julia_cases () =
  check "Julia name" "julia" julia.name;
  check "Julia mergeTokens" true julia.merge_tokens;
  trace "definitions and operators" julia (julia.start_state 2)
    [
      ( Mode.text "function Base.foo!(α, β)",
        "8:keyword 9:- 13:variable 14:operator 18:def 19:- 20:variable 21:- \
         22:- 23:variable 24:-" );
      ( Mode.text
          "\009val = (-2, 0xA, 0b1, 0O7, 0x.8p-2, 1.5e+2im, 5f-2, .5, 2..3)",
        "1:- 4:variable 5:- 6:operator 7:- 8:- 9:operator 10:number 11:- 12:- \
         15:number 16:- 17:- 20:number 21:- 22:- 25:number 26:- 27:- 34:number \
         35:- 36:- 44:number 45:- 46:- 47:number 48:variable 49:operator \
         50:number 51:- 52:- 53:operator 54:number 55:- 56:- 57:number \
         59:operator 60:number 61:-" );
      ( Mode.text
          "true false nothing NaN Inf @foo! @<= :symbol :... a:b α×β ∈ in \
           isa.(x)",
        "4:builtin 5:- 10:builtin 11:- 18:builtin 19:- 22:builtin 23:- \
         26:builtin 27:- 32:meta 33:- 36:meta 37:- 44:builtin 45:- 49:builtin \
         50:- 51:variable 52:operator 53:variable 54:- 57:variable 58:- \
         59:operator 60:- 62:operator 63:- 66:variable 67:operator 68:- \
         69:variable 70:-" );
      ( Mode.text "x''' .... ... .. . µ⋅😀! \000",
        "1:variable 4:operator 5:- 9:error 10:- 13:operator 14:- 16:operator \
         17:- 18:operator 19:- 24:variable 25:- 26:error" );
      (Mode.text "end", "3:keyword");
    ];
  trace "nested array and generator" julia (julia.start_state 2)
    [
      (Mode.text "a = [f(", "1:variable 2:- 3:operator 4:- 5:- 6:variable 7:-");
      ( Mode.text "\009end:3, ending",
        "1:- 4:number 5:operator 6:number 7:- 8:- 11:number 14:variable" );
      (Mode.text ")]' :sym", "1:- 2:- 3:operator 4:- 8:builtin");
      (Mode.text "([begin ] )", "1:- 2:- 7:keyword 8:- 9:- 10:- 11:-");
    ];
  trace "nested comments" julia (julia.start_state 2)
    [
      (Mode.text "x#= level 1 #= level 2", "1:variable 12:comment 22:comment");
      (Mode.text "", "");
      (Mode.text "in level 2 =# more", "13:comment 18:comment");
      (Mode.text "=#' # tail", "2:comment 3:operator 4:- 10:comment");
    ];
  trace "type annotations" julia (julia.start_state 2)
    [
      ( Mode.text "x::Dict{Symbol, Vector{Int}} = ::Any;",
        "1:variable 22:builtin 26:builtin 27:builtin 28:builtin 29:- \
         30:operator 31:- 36:builtin 37:-" );
      ( Mode.text "x::A{    foo, bar",
        "1:variable 6:builtin 7:builtin 8:builtin 9:builtin 13:builtin \
         14:builtin 17:builtin" );
      ( Mode.text "  }; ::: ::$ :+",
        "2:builtin 3:builtin 4:- 5:- 7:builtin 8:operator 9:- 11:builtin \
         12:operator 13:- 15:builtin" );
    ];
  trace "strings and commands" julia (julia.start_state 2)
    [
      ( Mode.text "raw\"hi\\\"there\" sm\"\"\"one",
        "6:string 13:string 14:string 15:- 23:string" );
      (Mode.text "", "");
      (Mode.text "two \"\" and \\", "4:string 5:string 11:string 12:string");
      ( Mode.text "\"\"\" `echo \"x\"`",
        "3:string 4:- 10:string 12:string 13:string 14:string" );
    ];
  trace "character validity and recovery" julia (julia.start_state 2)
    [
      ( Mode.text "'a' '\\n' '\\123' '\\xF' '😀'",
        "3:string 4:- 8:string 9:- 15:string 16:- 21:string 22:- 26:string" );
      ( Mode.text "'\\u00C1' '\\U1F600' '\\U0000D800' '\\UFFFFFFFF'",
        "8:string 9:- 18:string 19:- 31:string 32:- 44:error" );
      (Mode.text "'\\uD800' :ended", "15:error");
      (Mode.text "'unterminated", "13:error");
      (Mode.text "needs' true", "6:error 7:- 11:builtin");
    ];
  trace "lossless UTF-16" julia (julia.start_state 2)
    [
      ( utf16
          [
            0xd800;
            0x20;
            0xdc00;
            0x20;
            0xdc00;
            0xdfff;
            0x20;
            0x27;
            0xd83d;
            0xde00;
            0x27;
            0x20;
            0x27;
            0xd800;
            0x27;
            0x20;
          ],
        "1:variable 2:- 3:variable 4:- 6:variable 7:- 11:string 12:- 15:error \
         16:-" );
      (utf16 [ 0x27; 0xdc00; 0xdfff; 0x27 ], "4:string");
      (Mode.text "#= u\u{2028}=# appears after a line terminator", "39:comment");
      (Mode.text "=# end", "2:comment 3:- 6:keyword");
    ];

  check_indents julia (julia.start_state 2)
    [
      ("", Some 0);
      ("]", Some (-3));
      ("]x", Some 0);
      (")", Some (-3));
      ("end", Some (-3));
      ("end_", Some 0);
      ("endé", Some (-3));
      ("elsewhere", Some (-3));
      ("catchall", Some 0);
      ("finallyMore", Some (-3));
      ("elseif", Some (-3));
      ("  end", Some 0);
    ];
  let state = julia.start_state 2 in
  trace "checkpoint prefix" julia state
    [
      (Mode.text "function f(x)", "8:keyword 9:- 10:def 11:- 12:variable 13:-");
      (Mode.text "  while ready", "2:- 7:keyword 8:- 13:variable");
      (Mode.text "a = [f(", "1:variable 2:- 3:operator 4:- 5:- 6:variable 7:-");
      (Mode.text "   #= first", "3:- 11:comment");
    ];
  let saved = julia.copy_state state in
  trace "edited branch" julia state
    [
      ( Mode.text "=# end:3)]",
        "2:comment 3:- 6:number 7:operator 8:number 9:- 10:-" );
      (Mode.text "end", "3:keyword");
    ];
  check_indents julia saved [ ("", Some 12); ("end", Some 9) ];
  trace "checkpoint replay" julia saved
    [
      (Mode.text "#= nested =#", "12:comment");
      (Mode.text "=# end:4", "2:comment 3:- 6:number 7:operator 8:number");
      (Mode.text ")]", "1:- 2:-");
    ];
  check_indents julia saved
    [
      ("", Some 6);
      ("]", Some 3);
      ("]x", Some 6);
      (")", Some 3);
      ("end", Some 3);
      ("end_", Some 6);
      ("endé", Some 3);
      ("elsewhere", Some 3);
      ("catchall", Some 6);
      ("finallyMore", Some 3);
      ("elseif", Some 3);
      ("  end", Some 6);
    ];

  check "Julia commentTokens"
    (Some
       {
         Mode.line = Some "#";
         block = Some { Mode.open_ = "#="; close = "=#" };
       })
    (metadata Mode.comment_tokens julia);
  check "Julia closeBrackets"
    (Some [ "("; "["; "{"; "\"" ])
    (metadata Mode.close_brackets julia);
  check "Julia autocomplete"
    (Some
       [
         "if";
         "else";
         "elseif";
         "while";
         "for";
         "begin";
         "let";
         "end";
         "do";
         "try";
         "catch";
         "finally";
         "return";
         "break";
         "continue";
         "global";
         "local";
         "const";
         "export";
         "import";
         "importall";
         "using";
         "function";
         "where";
         "macro";
         "module";
         "baremodule";
         "struct";
         "type";
         "mutable";
         "immutable";
         "quote";
         "typealias";
         "abstract";
         "primitive";
         "bitstype";
         "true";
         "false";
         "nothing";
         "NaN";
         "Inf";
       ])
    (metadata Mode.autocomplete julia);
  check "Julia electricInput" None (metadata Mode.electric_input julia);
  let on_input = Option.get (metadata Mode.indent_on_input julia) in
  List.iter
    (fun (line, expected) ->
      check ("indentOnInput " ^ line) expected (on_input (Mode.text line)))
    [
      ("end", true);
      ("\telse", true);
      ("catch", true);
      ("\u{00a0}finally", true);
      ("elseif", false);
      ("end ", false);
      ("end!", false);
      ("weekend", false);
    ]

let modelica = Legacy.Modelica.modelica

let modelica_cases () =
  check "Modelica name" "modelica" modelica.name;
  check "Modelica mergeTokens" true modelica.merge_tokens;
  trace "lexical classes" modelica (modelica.start_state 2)
    [
      (Mode.text "package P", "7:keyword 8:- 9:variable");
      (Mode.text "\009model M", "1:- 6:keyword 7:- 8:variable");
      ( Mode.text "Real x := abs(-1.5e+2) .^ 1E- + .5;",
        "4:atom 5:- 6:variable 7:- 9:operator 10:- 13:builtin 14:operator \
         15:operator 21:number 22:operator 23:- 25:operator 26:- 29:number \
         30:- 31:operator 32:- 33:operator 34:number 35:operator" );
      ( Mode.text "Boolean b = true and not false; String s = getInstanceName();",
        "7:atom 8:- 9:variable 10:- 11:operator 12:- 16:keyword 17:- \
         20:keyword 21:- 24:keyword 25:- 30:keyword 31:operator 32:- 38:atom \
         39:- 40:variable 41:- 42:operator 43:- 58:builtin 59:operator \
         60:operator 61:operator" );
      ( Mode.text "x <= y >= z <> w == v .+ 1 .- 2 .* 3 ./ 4 ^ 5 : q, {6}[7]",
        "1:variable 2:- 4:operator 5:- 6:variable 7:- 9:operator 10:- \
         11:variable 12:- 14:operator 15:- 16:variable 17:- 19:operator 20:- \
         21:variable 22:- 24:operator 25:- 26:number 27:- 29:operator 30:- \
         31:number 32:- 34:operator 35:- 36:number 37:- 39:operator 40:- \
         41:number 42:- 43:operator 44:- 45:number 46:- 47:operator 48:- \
         49:variable 50:operator 51:- 52:operator 53:number 54:operator \
         55:operator 56:number 57:operator" );
      (Mode.text "end M;", "3:keyword 4:- 5:variable 6:operator");
      (Mode.text "end P;", "3:keyword 4:- 5:variable 6:operator");
    ];
  trace "line-leading and continued block state" modelica
    (modelica.start_state 2)
    [
      (Mode.text "  /* comment", "2:- 12:comment");
      (Mode.text "", "");
      ( Mode.text "continued */ when x then // tail",
        "12:comment 13:- 17:keyword 18:- 19:variable 20:- 24:keyword 25:- \
         32:comment" );
      ( Mode.text " ; end when;",
        "1:- 2:operator 3:- 6:keyword 7:- 11:keyword 12:operator" );
      ( Mode.text " model M /* block",
        "1:- 6:keyword 7:- 8:variable 9:- 17:comment" );
      ( Mode.text " */ model ThisIsNotFirst",
        "3:comment 4:- 9:keyword 10:- 24:variable" );
      ( Mode.text " end M; model AlsoNotFirst",
        "1:- 4:keyword 5:- 6:variable 7:operator 8:- 13:keyword 14:- \
         26:variable" );
    ];
  trace "strings and identifiers" modelica (modelica.start_state 2)
    [
      ( Mode.text "operator : 'class name' ''",
        "8:keyword 9:- 10:operator 11:- 23:variable 24:- 25:error 26:error" );
      (Mode.text "\"start \\", "8:string");
      (Mode.text "\" then_end ", "1:string 2:- 10:variable 11:-");
      ( Mode.text "\"a\\\"b\" 'raw\\' x",
        "6:string 7:- 13:variable 14:- 15:variable" );
      (Mode.text "'unterminated quoted identifier", "31:error");
      ( Mode.text "constructor toString __proto__ 0xAB 9. 1e 2e+ 3e-",
        "11:variable 12:- 20:variable 21:- 30:variable 31:- 32:number \
         35:variable 36:- 38:number 39:- 41:number 42:- 45:number 46:- \
         49:number" );
    ];
  trace "lossless UTF-16 and whitespace" modelica (modelica.start_state 2)
    [
      ( utf16
          [
            0xa0;
            0x2003;
            0xfeff;
            0x63;
            0x6f;
            0x6e;
            0x6e;
            0x65;
            0x63;
            0x74;
            0xd83d;
            0xde00;
            0x20;
            0x27;
            0xd800;
            0x27;
            0x20;
            0xdc00;
            0x20;
            0x0;
          ],
        "3:- 10:keyword 11:error 12:error 13:- 16:variable 17:- 18:error 19:- \
         20:error" );
      (Mode.text "'single' ''", "8:variable 9:- 10:error 11:error");
    ];

  check_indents modelica (modelica.start_state 2)
    [
      ("", Some 0);
      ("algorithm", Some 0);
      ("equation", Some 0);
      ("initial algorithm", Some 0);
      ("initial equation", Some 0);
      ("end", Some 0);
      ("weekend", Some 0);
      ("endend", Some 0);
      ("initial algorithm initial equation end", Some 0);
    ];
  let in_string = modelica.start_state 2 in
  trace "open string" modelica in_string [ (Mode.text "\"opened", "7:string") ];
  check_indents modelica in_string [ ("", None); ("end", None) ];

  let state = modelica.start_state 2 in
  trace "checkpoint prefix" modelica state
    [
      (Mode.text "package P", "7:keyword 8:- 9:variable");
      (Mode.text " model M", "1:- 6:keyword 7:- 8:variable");
      (Mode.text " when x then", "1:- 5:keyword 6:- 7:variable 8:- 12:keyword");
      (Mode.text "  connector C", "2:- 11:keyword 12:- 13:variable");
      (Mode.text "  package Q", "2:- 9:keyword 10:- 11:variable");
      (Mode.text "/* first", "8:comment");
    ];
  let saved = modelica.copy_state state in
  trace "edited branch" modelica state
    [
      ( Mode.text "*/ end Q;",
        "2:comment 3:- 6:keyword 7:- 8:variable 9:operator" );
      (Mode.text "end C;", "3:keyword 4:- 5:variable 6:operator");
    ];
  check_indents modelica state [ ("", Some 9); ("end", Some 6) ];
  check_indents modelica saved [ ("", None); ("end", None) ];
  trace "checkpoint replay" modelica saved
    [
      ( Mode.text "second */ model New",
        "9:comment 10:- 15:keyword 16:- 19:variable" );
      (Mode.text "end New;", "3:keyword 4:- 7:variable 8:operator");
    ];
  check_indents modelica saved
    [
      ("", Some 15);
      ("algorithm", Some 12);
      ("equation", Some 12);
      ("initial algorithm", Some 9);
      ("initial equation", Some 9);
      ("end", Some 12);
      ("weekend", Some 12);
      ("endend", Some 12);
      ("initial algorithm initial equation end", Some 0);
    ];

  check "Modelica commentTokens"
    (Some
       {
         Mode.line = Some "//";
         block = Some { Mode.open_ = "/*"; close = "*/" };
       })
    (metadata Mode.comment_tokens modelica);
  let keywords =
    [
      "algorithm";
      "and";
      "annotation";
      "assert";
      "block";
      "break";
      "class";
      "connect";
      "connector";
      "constant";
      "constrainedby";
      "der";
      "discrete";
      "each";
      "else";
      "elseif";
      "elsewhen";
      "encapsulated";
      "end";
      "enumeration";
      "equation";
      "expandable";
      "extends";
      "external";
      "false";
      "final";
      "flow";
      "for";
      "function";
      "if";
      "import";
      "impure";
      "in";
      "initial";
      "inner";
      "input";
      "loop";
      "model";
      "not";
      "operator";
      "or";
      "outer";
      "output";
      "package";
      "parameter";
      "partial";
      "protected";
      "public";
      "pure";
      "record";
      "redeclare";
      "replaceable";
      "return";
      "stream";
      "then";
      "true";
      "type";
      "when";
      "while";
      "within";
    ]
  in
  let builtins =
    [
      "abs";
      "acos";
      "actualStream";
      "asin";
      "atan";
      "atan2";
      "cardinality";
      "ceil";
      "cos";
      "cosh";
      "delay";
      "div";
      "edge";
      "exp";
      "floor";
      "getInstanceName";
      "homotopy";
      "inStream";
      "integer";
      "log";
      "log10";
      "mod";
      "pre";
      "reinit";
      "rem";
      "semiLinear";
      "sign";
      "sin";
      "sinh";
      "spatialDistribution";
      "sqrt";
      "tan";
      "tanh";
    ]
  in
  let atoms = [ "Real"; "Boolean"; "Integer"; "String" ] in
  check "Modelica autocomplete"
    (Some (keywords @ builtins @ atoms))
    (metadata Mode.autocomplete modelica);
  List.iter
    (fun (style, words) ->
      List.iter
        (fun word ->
          check ("Modelica word " ^ word)
            [ (String.length word, Some style) ]
            (tokenize modelica (modelica.start_state 2) (Mode.text word)))
        words)
    [ ("keyword", keywords); ("builtin", builtins); ("atom", atoms) ];
  check "Modelica closeBrackets" None (metadata Mode.close_brackets modelica);
  check "Modelica electricInput" None (metadata Mode.electric_input modelica);
  check "Modelica indentOnInput" None (metadata Mode.indent_on_input modelica)

let () =
  julia_cases ();
  modelica_cases ()
