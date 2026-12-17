module Language = Codemirror_ml_language.Language
module Highlight = Codemirror_ml_lezer_highlight.Highlight
open Lezer_common

let parse mode source =
  match Logseq_native_modes.find mode with
  | Some language ->
      Parser.parse (Language.parser language) (Input.of_text (Input.Text.of_utf8 source))
  | None -> failwith ("Missing provider for " ^ mode)

let check_markdown_fences () =
  let module Text = Codemirror_ml_state.Utf16 in
  let highlighter =
    Highlight.Highlighter.of_tags
      [ [Highlight.Tags.keyword], "keyword"; [Highlight.Tags.number], "number" ]
  in
  List.iter (fun (mode, prefix, language, expected) ->
    let opening = prefix ^ "# 😀\n\n```" ^ language ^ "\n" in
    let source = opening ^ "const answer = 42;\n```\n" in
    let start = Text.length (Text.of_utf8 opening) in
    let seen = ref [] in
    Highlight.highlight_tree (parse mode source) [highlighter]
      ~put_style:(fun first last style ->
        if first >= start then seen := (first - start, last - start, style) :: !seen);
    if List.rev !seen <> expected then
      failwith ("Unexpected highlighting in " ^ mode ^ " fence tagged " ^ language))
    (let javascript = [0, 5, "keyword"; 15, 17, "number"] in
     [ "markdown", "", "javascript", javascript
     ; "gfm", "", "javascript", javascript
     ; "yaml-frontmatter", "---\ntitle: Example\n---\n\n", "javascript", javascript
     ; "markdown", "", "text", []
     ])

let check_slim_markdown_filter () =
  let open Highlight.Tags in
  let highlighter =
    Highlight.Highlighter.of_tags
      [ [heading], "heading"; [link], "link"; [quote], "quote"
      ; [keyword], "keyword"; [number], "number"; [tag_name], "tag" ]
  in
  let source =
    "section\n  markdown:\n    # Slim heading\n\n"
    ^ "    [🚀 Link](https://example.com)\n    > Quote\n\n"
    ^ "    ```js\n    const answer = 42;\n    ```\n\n"
    ^ "    ```slim\n    javascript:\n      throw 99;\n    ```\n"
    ^ "   p Back to Slim"
  in
  let text = Input.Text.of_utf8 source in
  let spans = ref [] in
  Highlight.highlight_tree (parse "Slim" source) [highlighter]
    ~put_style:(fun first last style ->
      let chunk = Input.Text.slice text ~from:first ~to_:last in
      spans := (style, Input.Text.to_wtf8 chunk) :: !spans);
  List.iter
    (fun ((style, chunk) as expected) ->
      if not (List.mem expected !spans) then
        failwith (Printf.sprintf "Missing %s highlight for %S in Slim" style chunk))
    [ "heading", "# Slim heading"; "link", "[🚀 Link](https://example.com)"
    ; "quote", "> Quote"; "keyword", "const"; "number", "42"
    ; "keyword", "throw"; "number", "99"; "tag", "p" ]

let check_slim_scss_filter () =
  let open Highlight.Tags in
  let highlighter =
    Highlight.Highlighter.of_tags
      [ [variable_name], "variable"; [color], "color"
      ; [property_name], "property"; [tag_name], "tag" ]
  in
  let source =
    "section 😀\n  scss:\n    $accent: #c00;\n"
    ^ "    .card { color: $accent; }\n   p Back to Slim"
  in
  let text = Input.Text.of_utf8 source in
  let spans = ref [] in
  Highlight.highlight_tree (parse "Slim" source) [highlighter]
    ~put_style:(fun first last style ->
      let chunk = Input.Text.slice text ~from:first ~to_:last in
      spans := (style, Input.Text.to_wtf8 chunk) :: !spans);
  let expected =
    [ "tag", "section"; "variable", "$accent"; "color", "#c00"
    ; "property", "color"; "variable", "$accent"; "tag", "p" ]
  in
  if List.rev !spans <> expected then
    failwith "Slim SCSS should highlight the filter body and resume tag styling after dedent"

let check_slim_scss_input () =
  let open Codemirror_ml_state in
  let language = Option.get (Logseq_native_modes.find "Slim") in
  let prefix = "section\n  scss:\n    #{\n      $accent\n      " in
  let suffix = " { color: red; }\n  p Back to Slim" in
  let caret = String.length prefix in
  let state =
    Editor_state.create
      ~doc:(Change_set.String (Utf16.of_utf8 (prefix ^ suffix)))
      ~selection:(Editor_selection.single caret)
      ~extensions:
        (Extension.group
           [ Language.extension language
           ; Codemirror_ml_language.Indent.indent_on_input () ])
      ()
  in
  let changes =
    Change_set.Edit
      { from = caret
      ; to_ = None
      ; insert = Some (Change_set.String (Utf16.of_utf8 "}"))
      }
  in
  let input =
    Transaction.spec ~changes ~selection:(Editor_selection.single (caret + 1))
      ~user_event:"input.type" ()
  in
  let state = Transaction.state (Editor_state.update state [input]) in
  let expected = Utf16.of_utf8 (prefix ^ "}" ^ suffix) in
  if not (Utf16.equal (Text.to_string (Editor_state.doc state)) expected) then
    failwith "Typing a closing brace must preserve the Slim SCSS filter margin"

let check_slim_scss_block_comment () =
  let open Codemirror_ml_state in
  let language = Option.get (Logseq_native_modes.find "Slim") in
  let prefix = "section\n  scss:\n    .card { " in
  let selected = "color: red;" in
  let suffix = " }\n  p Back to Slim" in
  let from = String.length prefix in
  let state =
    Editor_state.create
      ~doc:(Change_set.String (Utf16.of_utf8 (prefix ^ selected ^ suffix)))
      ~selection:(Editor_selection.single from ~head:(from + String.length selected))
      ~extensions:(Language.extension language)
      ()
  in
  let result = ref state in
  let changed =
    Codemirror_ml_commands.Comment.toggle_block_comment ~state
      ~dispatch:(fun tr -> result := Transaction.state tr)
  in
  let expected = Utf16.of_utf8 (prefix ^ "/* " ^ selected ^ " */" ^ suffix) in
  if not changed || not (Utf16.equal (Text.to_string (Editor_state.doc !result)) expected)
  then failwith "Slim SCSS must support block comments inside the filter"

let check_lisp_brackets () =
  let module State = Codemirror_ml_state in
  let module View = Codemirror_ml_view.Editor_view in
  let module Decoration = Codemirror_ml_view.Decoration in
  let check ?checkpoint (mode, source, caret, expected) =
    let language = Option.get (Logseq_native_modes.find mode) in
    let doc = State.Utf16.of_utf8 source in
    let budget =
      match checkpoint with
      | None -> []
      | Some _ ->
          let time = ref 0. in
          let clock () =
            time := !time +. 1.;
            !time
          in
          [ State.Facet.of_ Language.parse_clock clock
          ; State.Facet.of_ Language.parse_apply_budget 0. ]
    in
    let view =
      View.create ~doc:(State.Change_set.String doc)
        ~selection:(State.Editor_selection.single caret)
        ~extensions:(State.Extension.group
          (Language.extension language
           :: Codemirror_ml_language.Editor_highlight.bracket_matching ()
           :: budget))
        ()
    in
    Option.iter
      (fun length ->
        let tree = Language.syntax_tree (View.state view) in
        let first = Tree.resolve_inner tree ~side:Right 0 in
        if Tree.length tree <> length || Tree.Syntax_node.to_ first <> 1 then
          failwith "Timed-out Scheme parse must publish only complete lines")
      checkpoint;
    if
      not
        (Language.force_parsing ~timeout_ms:10_000.
           ~dispatch:(fun spec ->
             if View.dispatch_specs view [ spec ] <> Ok () then
               failwith "Could not publish Lisp syntax tree")
           (View.state view) (State.Utf16.length doc))
    then failwith "Could not parse Lisp fixture";
    let marks = ref [] in
    State.Editor_state.facet (View.state view) View.decorations
    |> List.iter (fun source ->
        let set =
          match source with View.Static set -> set | View.Dynamic get -> get view
        in
        State.Range_set.between (Decoration.indexed_ranges set)
          ~from:0 ~to_:(State.Utf16.length doc)
          (fun first last value ->
            let attrs =
              Decoration.attributes (State.Range_value.payload value)
            in
            marks := (first, last, List.assoc_opt "class" attrs) :: !marks;
            true));
    ignore (View.destroy view);
    let expected =
      List.map (fun pos -> (pos, pos + 1, Some "cm-matchingBracket")) expected
    in
    if List.sort compare !marks = expected then None
    else
      let label =
        if String.length source < 80 then Printf.sprintf "%S" source
        else Printf.sprintf "source with %d UTF-8 bytes" (String.length source)
      in
      Some (mode ^ " " ^ label)
  in
  let long_list = "([\n" ^ String.make 600 'x' ^ "\n])" in
  let prefix = "(a)\n" in
  let start = String.length prefix in
  let long_line =
    prefix ^ "(" ^ String.concat "" (List.init 5_100 (fun _ -> "x "))
    ^ "\"\n)\")"
  in
  let scheme = Option.get (Logseq_native_modes.find "scheme") in
  let input = Input.of_text (Input.Text.of_utf8 long_line) in
  let partial = Parser.start_parse (Language.parser scheme) input in
  (match Partial_parse.advance partial with
  | Partial_parse.More when Partial_parse.parsed_pos partial = start -> ()
  | _ -> failwith "Expected the Scheme parser to yield during a long line");
  let checkpoint_failure =
    check ~checkpoint:start
      ("scheme", long_line, start + 1, [start; String.length long_line - 1])
  in
  match
    Option.to_list checkpoint_failure @ List.filter_map (fun case -> check case)
      [ ("scheme", {|'(")")|}, 2, [1; 5])
      ; ("commonlisp", {|(\))|}, 1, [0; 3])
      ; ("scheme", {|(😀 #\))|}, 1, [0; 7])
      ; ("scheme", {|"(x)"|}, 2, [])
      ; ("commonlisp", {|"(x)"|}, 2, [])
      ; ("commonlisp", {|#(😀 #\) foo|a\|)|)|}, 19, [1; 18])
      ; ("commonlisp", {|(foo|a\|)|)|}, 9, [])
      ; ("scheme", {|(#; #; [a] #(")") x)|}, 1, [0; 19])
      ; ("scheme", {|(#; #; [a] #(")") x)|}, 13, [])
      ; ("scheme", {|#| #| |# (x) |#|}, 10, [])
      ; ("commonlisp", {|#| #| |# (x) |#|}, 10, [])
      ; ("scheme", long_list, 2, [1; 604])
      ]
  with
  | [] -> ()
  | failures -> failwith ("Incorrect bracket marks for " ^ String.concat ", " failures)


let check_find_extension () =
  let javascript = Option.get (Logseq_native_modes.find "javascript") in
  let base = Language.extension javascript in
  (match Logseq_native_modes.find_extension "javascript" with
   | Some extension when extension != base -> ()
   | _ -> failwith "Modern language lookup must preserve support extensions");
  let ruby = Option.get (Logseq_native_modes.find "ruby") in
  (match Logseq_native_modes.find_extension "ruby" with
   | Some extension when extension == Language.extension ruby -> ()
   | _ -> failwith "Legacy stream lookup must resolve to the language extension")

let () =
  let highlighter = Highlight.Highlighter.of_tags [[Highlight.Tags.number], "number"] in
  let tokenize mode source =
    let tree = parse mode source in
    let spans = ref [] in
    Highlight.highlight_tree tree [highlighter]
      ~put_style:(fun first last _ -> spans := (first, last) :: !spans);
    !spans
  in
  List.iter
    (fun mode ->
      if tokenize mode "# 😀\nputs 42\n" <> [(10, 12)] then
        failwith ("Invalid Ruby number span for " ^ mode))
    ["Ruby"; "text/x-ruby"; "example.rb"];
  List.iter
    (fun (mode, source) ->
      let first = Codemirror_ml_state.Utf16.(length (of_utf8 source)) in
      if tokenize mode (source ^ "42\n") <> [(first, first + 2)] then
        failwith ("Invalid UTF-16 number span for " ^ mode))
    [ "clojure", "; 😀\n(def answer "
    ; "ocaml", "(* 😀 *)\nlet answer = "
    ; "erlang", "% 😀\nanswer() -> "
    ; "go", "// 😀\npackage main\nconst answer = "
    ; "rust", "// 😀\nfn answer() -> i32 { "
    ; "elixir", "# 😀\nanswer = "
    ];
  List.iter (fun mode -> ignore (parse mode "\n"))
    (Logseq_native_modes.names ());
  check_markdown_fences ();
  check_slim_markdown_filter ();
  check_slim_scss_filter ();
  check_slim_scss_input ();
  check_slim_scss_block_comment ();
  check_lisp_brackets ();
  check_find_extension ()
