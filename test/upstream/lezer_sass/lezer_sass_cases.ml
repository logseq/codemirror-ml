open Lezer_common
module Lr = Lezer_lr.Parse

let check_string label expected actual =
  if expected <> actual then
    failwith (Printf.sprintf "%s: expected %s, got %s" label expected actual)

let positions tree =
  let positions = Buffer.create 128 in
  Tree.iterate tree ~enter:(fun node ->
      if Buffer.length positions > 0 then Buffer.add_char positions ' ';
      Printf.bprintf positions "%d:%d" (Tree_cursor.from node)
        (Tree_cursor.to_ node);
      true);
  Buffer.contents positions

let parse ?fragments parser source =
  Lr.parse ?fragments parser (Input.of_text (Input.Text.of_wtf8 source))

let check_cases cases =
  let parsers =
    List.map
      (fun (strict, indented) ->
        let dialect = if indented then "indented" else "" in
        ((strict, indented), Lr.configure ~strict ~dialect Lezer_sass.parser))
      [ (false, false); (true, false); (false, true); (true, true) ]
  in
  List.iter
    (fun (title, (source, strict, indented, expected_tree, expected_spans)) ->
      let tree =
        try parse (List.assoc (strict, indented) parsers) source
        with Lr.Syntax_error pos ->
          failwith (Printf.sprintf "%s: strict parse failed at %d" title pos)
      in
      check_string title expected_tree (Tree.to_string tree);
      check_string (title ^ " spans") expected_spans (positions tree))
    cases

let highlights () =
  let module H = Codemirror_ml_lezer_highlight.Highlight in
  let source =
    "/* 😀 */\n$x: 2px;\n.a:hover > .b + .c { --accent: #abc; color: $x; }"
  in
  let theme =
    let open H.Tags in
    H.Highlighter.of_tags
      [
        ([ block_comment ], "comment");
        ([ variable_name ], "variable");
        ([ special variable_name ], "sass-var");
        ([ number ], "number");
        ([ unit ], "unit");
        ([ class_name ], "class");
        ([ constant class_name ], "pseudo");
        ([ logic_operator ], "logic");
        ([ property_name ], "property");
        ([ color ], "color");
        ([ punctuation ], "punctuation");
        ([ separator ], "separator");
        ([ brace ], "brace");
      ]
  in
  let expected =
    [
      (0, 8, "comment");
      (9, 11, "sass-var");
      (11, 12, "punctuation");
      (13, 14, "number");
      (14, 16, "unit");
      (16, 17, "separator");
      (19, 20, "class");
      (20, 21, "punctuation");
      (21, 26, "pseudo");
      (27, 28, "logic");
      (30, 31, "class");
      (35, 36, "class");
      (37, 38, "brace");
      (39, 47, "variable");
      (47, 48, "punctuation");
      (49, 53, "color");
      (53, 54, "separator");
      (55, 60, "property");
      (60, 61, "punctuation");
      (62, 64, "sass-var");
      (64, 65, "separator");
      (66, 67, "brace");
    ]
  in
  let spans = ref [] in
  let tree = parse Lezer_sass.parser source in
  H.highlight_tree tree [ theme ] ~put_style:(fun from to_ cls ->
      spans := (from, to_, cls) :: !spans);
  let render spans =
    List.map
      (fun (from, to_, cls) -> Printf.sprintf "%d:%d:%s" from to_ cls)
      spans
    |> String.concat " "
  in
  check_string "highlights from the reference parser" (render expected)
    (render (List.rev !spans))

let edited_indentation () =
  let parser =
    Lr.configure ~dialect:"indented" ~buffer_length:0 Lezer_sass.parser
  in
  let before_width = ".outer\n  color: '😀'\n  & .inner\n  " in
  let after_width = "width: 2px\n  margin: 1px\n" in
  let before = before_width ^ "  " ^ after_width in
  let after = before_width ^ after_width in
  let surrounding =
    String.concat ""
      (List.init 120 (fun n -> Printf.sprintf ".item-%d\n  color: red\n" n))
  in
  let tree = parse parser (surrounding ^ before ^ surrounding) in
  let offset =
    Input.Text.length (Input.Text.of_utf8 (surrounding ^ before_width))
  in
  let fragments =
    Fragment.apply_changes (Fragment.add_tree tree)
      [ { from_a = offset; to_a = offset + 2; from_b = offset; to_b = offset } ]
  in
  let source = surrounding ^ after ^ surrounding in
  let edited = parse ~fragments parser source in
  let fresh = parse parser source in
  check_string "incremental recovery tree" (Tree.to_string fresh)
    (Tree.to_string edited);
  check_string "incremental recovery spans" (positions fresh) (positions edited);
  let first_rule tree =
    Option.bind
      (Syntax_node.get_child (Tree.top_node tree) (Name "RuleSet"))
      Syntax_node.tree
  in
  match (first_rule tree, first_rule edited) with
  | Some before, Some after when before == after -> ()
  | _ -> failwith "The unaffected first rule was reparsed"

let behavior_cases =
  [
    ("Upstream highlight spans", highlights);
    ( "Edited indentation recovers and reuses an unaffected rule",
      edited_indentation );
  ]

let () =
  check_cases Sass_data.upstream_cases;
  check_cases Sass_data.reference_cases;
  List.iter
    (fun (title, test) ->
      try test () with exn -> failwith (title ^ ": " ^ Printexc.to_string exn))
    behavior_cases;
  Printf.printf "%d pinned Lezer Sass cases and %d reference cases passed\n%!"
    (List.length Sass_data.upstream_cases)
    (List.length Sass_data.reference_cases + List.length behavior_cases)
