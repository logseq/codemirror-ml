(* Adapted from @lezer/python 1.1.20, test/test-python.js and
   test/test-incremental.js. See lezer/python/LICENSE. *)

open Lezer_common

let input text = Input.of_text (Input.Text.of_wtf8 text)

let check_grammar_cases () =
  let parser = Lezer_python.parser in
  let strict_parser = Lezer_lr.Parse.configure ~strict:true parser in
  List.iter
    (fun (name, (text, strict, expected_tree, expected_spans)) ->
      let parser = if strict then strict_parser else parser in
      let tree =
        try Lezer_lr.Parse.parse parser (input text)
        with Lezer_lr.Parse.Syntax_error pos ->
          failwith (Printf.sprintf "%s: syntax error at %d" name pos)
      in
      let actual_tree = Tree.to_string tree in
      if actual_tree <> expected_tree then
        failwith
          (Printf.sprintf "%s: expected %s, got %s" name expected_tree
             actual_tree);
      let spans = Buffer.create (String.length expected_spans) in
      Tree.iterate tree ~enter:(fun node ->
          if Buffer.length spans > 0 then Buffer.add_char spans ' ';
          Printf.bprintf spans "%d:%d" (Tree_cursor.from node)
            (Tree_cursor.to_ node);
          true);
      let actual_spans = Buffer.contents spans in
      if actual_spans <> expected_spans then
        failwith
          (Printf.sprintf "%s: expected spans %s, got %s" name expected_spans
             actual_spans))
    Python_data.cases

let check_incremental_indentation () =
  let before = "class StreamWriter:\n    def __init__(self):\n        " in
  let after =
    "pass\n\ndef a():\n    pass\n\ndef b(self):\n    \"\"\" "
    ^ String.concat ""
        (List.init 150 (fun _ ->
             "big block comment to fill up the reuse size quota\n  "))
    ^ " \"\"\"\n    pass\n"
  in
  let ast = Lezer_lr.Parse.parse Lezer_python.parser (input (before ^ after)) in
  let at = String.length before in
  let fragments =
    Fragment.apply_changes (Fragment.add_tree ast)
      [ { from_a = at; to_a = at; from_b = at; to_b = at + 1 } ]
  in
  let ast2 =
    Lezer_lr.Parse.parse ~fragments Lezer_python.parser
      (input (before ^ " " ^ after))
  in
  if Tree.to_string ast2 <> Tree.to_string ast then
    failwith "Malformed incremental tree";
  let last_function tree =
    let cursor = Tree.cursor_at tree (Tree.length tree) in
    while Tree_cursor.name cursor <> "FunctionDefinition" do
      if not (Tree_cursor.prev cursor) then
        failwith "No FunctionDefinition"
    done;
    match Tree_cursor.tree cursor with
    | Some tree -> tree
    | None -> failwith "Final FunctionDefinition is not a heap tree"
  in
  if last_function ast != last_function ast2 then failwith "No reuse"

let check_highlight_spans () =
  let open Codemirror_ml_lezer_highlight.Highlight in
  let parser = Lezer_lr.Parse.configure ~strict:true Lezer_python.parser in
  let source =
    "class C:\n\
    \    def f(self, **kwargs):\n\
    \        with lock:\n\
    \            return f\"🙂 {self.method(2*3)!r}\" # done"
  in
  let spans = ref [] in
  let tree = Lezer_lr.Parse.parse parser (input source) in
  Tree.iterate tree ~enter:(fun node ->
      Option.iter
        (fun style ->
          spans :=
            ( Tree_cursor.from node,
              Tree_cursor.to_ node,
              List.map Tag.to_string style.tags,
              style.opaque )
            :: !spans)
        (get_cursor_style_tags node);
      true);
  (* @lezer/highlight getStyleTags against the pinned Python parser. *)
  let expected =
    [
      (0, 5, [ "definitionKeyword" ], false);
      (6, 7, [ "definition(className)" ], false);
      (13, 16, [ "definitionKeyword" ], false);
      (17, 18, [ "function(definition(variableName))" ], false);
      (18, 19, [ "paren" ], false);
      (19, 23, [ "variableName" ], false);
      (23, 24, [ "separator" ], false);
      (25, 27, [ "modifier" ], false);
      (27, 33, [ "variableName" ], false);
      (33, 34, [ "paren" ], false);
      (44, 48, [ "controlKeyword" ], false);
      (49, 53, [ "variableName" ], false);
      (67, 73, [ "controlKeyword" ], false);
      (74, 100, [ "special(string)" ], false);
      (79, 80, [ "brace" ], false);
      (80, 84, [ "variableName" ], false);
      (84, 85, [ "derefOperator" ], false);
      (85, 91, [ "function(propertyName)" ], false);
      (91, 92, [ "paren" ], false);
      (92, 93, [ "number" ], false);
      (93, 94, [ "arithmeticOperator" ], true);
      (93, 94, [ "modifier" ], false);
      (94, 95, [ "number" ], false);
      (95, 96, [ "paren" ], false);
      (96, 98, [ "modifier" ], false);
      (98, 99, [ "brace" ], false);
      (101, 107, [ "lineComment" ], false);
    ]
  in
  let actual = List.rev !spans in
  if actual <> expected then
    let describe (from, to_, tags, opaque) =
      Printf.sprintf "%d:%d %s%s" from to_ (String.concat "," tags)
        (if opaque then " (opaque)" else "")
    in
    failwith
      ("Python highlight spans differ: "
      ^ String.concat "; " (List.map describe actual))

let incremental_cases = [ ("test/test-incremental.js / doesn't reuse statements in the wrong body", check_incremental_indentation) ]

let () =
  check_grammar_cases ();
  List.iter
    (fun (title, run) ->
      try run () with Failure error -> failwith (title ^ ": " ^ error))
    incremental_cases;
  let count = List.length Python_data.cases + List.length incremental_cases in
  Printf.printf "%d/%d pinned @lezer/python parser cases passed\n%!" count count;
  check_highlight_spans ();
  Printf.printf "1 supplemental Python highlighting/UTF-16 case passed\n%!"
