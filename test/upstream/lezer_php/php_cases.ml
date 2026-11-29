open Lezer_common
module Parse = Lezer_lr.Parse
module Highlight = Codemirror_ml_lezer_highlight.Highlight

let input text = Input.of_text (Input.Text.of_wtf8 text)

let spans tree =
  let positions = Buffer.create 64 in
  Tree.iterate tree ~enter:(fun cursor ->
      if Buffer.length positions > 0 then Buffer.add_char positions ' ';
      Printf.bprintf positions "%d:%d" (Tree_cursor.from cursor)
        (Tree_cursor.to_ cursor);
      true);
  Buffer.contents positions

let check label expected actual =
  if actual <> expected then
    failwith (Printf.sprintf "%s: expected %S, got %S" label expected actual)

let check_tree tree expected_tree expected_spans =
  check "tree" expected_tree (Tree.to_string tree);
  check "UTF-16 spans" expected_spans (spans tree)

let run_upstream () =
  let strict = Parse.configure ~strict:true Lezer_php.parser in
  List.iter
    (fun (title, (source, strict_mode, expected_tree, expected_spans)) ->
      let parser = if strict_mode then strict else Lezer_php.parser in
      try
        check_tree
          (Parse.parse parser (input source))
          expected_tree expected_spans
      with
      | Parse.Syntax_error pos ->
          failwith (Printf.sprintf "%s: strict parse failed at %d" title pos)
      | Failure message -> failwith (title ^ ": " ^ message))
    Php_corpus.upstream_cases

let automatic_semicolon_and_utf16 () =
  let tree = Parse.parse Lezer_php.parser (input {|😀<?php echo "é😀" ?>終|}) in
  check_tree tree
    "Template(TextInterpolation(Text,PhpOpen),EchoStatement(echo,String),TextInterpolation(PhpClose,Text))"
    "0:22 0:7 0:2 2:7 8:18 8:12 13:18 19:22 19:21 21:22"

let heredoc_edit_recovery () =
  let parser =
    Parse.configure ~top:"Program" ~buffer_length:0 Lezer_php.parser
  in
  let before = "$x = <<<終\r\n😀\r\n  終;" in
  let after = "$x = <<<終\r\n😀\r\n  XX;" in
  let original = Parse.parse parser (input before) in
  check_tree original
    {|Program(ExpressionStatement(AssignmentExpression(VariableName,AssignOp,HeredocString),";"))|}
    "0:19 0:19 0:18 0:2 3:4 5:18 18:19";
  let fragments =
    Fragment.apply_changes ~min_gap:0
      (Fragment.add_tree original)
      [ { from_a = 17; to_a = 18; from_b = 17; to_b = 19 } ]
  in
  let edited = Parse.parse ~fragments parser (input after) in
  check_tree edited
    {|Program(ExpressionStatement(BinaryExpression(BinaryExpression(AssignmentExpression(VariableName,AssignOp,⚠),BitOp,⚠),CompareOp,⚠,⚠,Name),";"))|}
    "0:20 0:20 0:19 0:7 0:5 0:2 3:4 5:5 5:7 7:7 7:8 8:9 11:13 17:19 19:20"

let reuse_after_edit () =
  let parser =
    Parse.configure ~top:"Program" ~buffer_length:0 Lezer_php.parser
  in
  let suffix =
    String.concat "" (List.init 256 (fun _ -> "function f() { return 42; }\n"))
  in
  let before = Parse.parse parser (input ("$x = 1;\n" ^ suffix)) in
  let after = input ("$x = 20;\n" ^ suffix) in
  let fragments =
    Fragment.apply_changes (Fragment.add_tree before)
      [ { from_a = 5; to_a = 6; from_b = 5; to_b = 7 } ]
  in
  let reused = Parse.parse ~fragments parser after
  and cold = Parse.parse parser after in
  check_tree reused (Tree.to_string cold) (spans cold);
  let last_declaration tree =
    match Syntax_node.last_child (Tree.top_node tree) with
    | Some node when Syntax_node.name node = "FunctionDefinition" ->
        Syntax_node.to_tree node
    | _ -> failwith "Expected a trailing function declaration"
  in
  if last_declaration before != last_declaration reused then
    failwith "Expected the unchanged trailing function to be shared"

let highlight_contexts () =
  let tree =
    Parse.parse Lezer_php.parser
      (input
         {|<?php namespace N; class C { function m() { return $this->f(); } } ?>|})
  in
  let observed = ref [] in
  Tree.iterate tree ~enter:(fun cursor ->
      (match Highlight.get_cursor_style_tags cursor with
      | None -> ()
      | Some style ->
          observed :=
            ( Tree_cursor.from cursor,
              Tree_cursor.to_ cursor,
              List.map Highlight.Tag.to_string style.tags )
            :: !observed);
      true);
  let expected =
    [
      (0, 5, [ "processingInstruction" ]);
      (6, 15, [ "moduleKeyword" ]);
      (16, 17, [ "name" ]);
      (17, 18, [ "separator" ]);
      (19, 24, [ "definitionKeyword" ]);
      (25, 26, [ "definition(className)" ]);
      (27, 28, [ "brace" ]);
      (29, 37, [ "definitionKeyword" ]);
      (38, 39, [ "function(definition(variableName))" ]);
      (39, 40, [ "paren" ]);
      (40, 41, [ "paren" ]);
      (42, 43, [ "brace" ]);
      (44, 50, [ "controlKeyword" ]);
      (51, 56, [ "special(propertyName)" ]);
      (56, 58, [ "punctuation" ]);
      (58, 59, [ "function(propertyName)" ]);
      (59, 60, [ "paren" ]);
      (60, 61, [ "paren" ]);
      (61, 62, [ "separator" ]);
      (63, 64, [ "brace" ]);
      (65, 66, [ "brace" ]);
      (67, 69, [ "processingInstruction" ]);
    ]
  in
  let render =
    List.map (fun (from, to_, tags) ->
        Printf.sprintf "%d:%d %s" from to_ (String.concat " " tags))
  in
  check "highlight tags"
    (String.concat "\n" (render expected))
    (String.concat "\n" (render (List.rev !observed)))

let supplemental_cases =
  [
    ( "PHP close tag inserts an automatic semicolon at UTF-16 offsets",
      automatic_semicolon_and_utf16 );
    ( "Editing a heredoc terminator recovers like pinned Lezer",
      heredoc_edit_recovery );
    ( "A localized edit reuses the unchanged trailing PHP declarations",
      reuse_after_edit );
    ("Contextual tag selection follows pinned Lezer", highlight_contexts);
  ]

let () =
  run_upstream ();
  List.iter
    (fun (title, run) ->
      try run () with Failure message -> failwith (title ^ ": " ^ message))
    supplemental_cases;
  Printf.printf
    "%d pinned @lezer/php cases and %d supplemental checks passed\n%!"
    (List.length Php_corpus.upstream_cases)
    (List.length supplemental_cases)
