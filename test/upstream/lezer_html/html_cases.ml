(* Ports the registered @lezer/html 1.3.13 tests at
   36d7e20ef97982ed97e27ab63151326b8ed2ba53. See the HTML library's upstream
   license. *)

open Lezer_common
module Parse = Lezer_lr.Parse
module Node = Syntax_node

let input text = Input.of_text (Input.Text.of_wtf8 text)

type fixture = { title : string; text : string; expected : string }

let fixtures text =
  let case title lines =
    let rec split acc = function
      | "==>" :: lines ->
          {
            title;
            text = String.trim (String.concat "\n" (List.rev acc));
            expected = String.trim (String.concat "\n" lines);
          }
      | line :: lines -> split (line :: acc) lines
      | [] -> failwith ("Missing fixture separator in " ^ title)
    in
    split [] (List.rev lines)
  in
  let rec split title lines acc = function
    | line :: rest when String.starts_with ~prefix:"# " line ->
        let acc = if title = "" then acc else case title lines :: acc in
        split (String.sub line 2 (String.length line - 2)) [] acc rest
    | line :: rest -> split title (line :: lines) acc rest
    | [] -> List.rev (case title lines :: acc)
  in
  split "" [] [] (String.split_on_char '\n' text)

let title_dialect title =
  match String.index_opt title '{' with
  | None -> (title, None)
  | Some from ->
      let config = String.sub title from (String.length title - from) in
      let dialect =
        match config with
        | {|{"dialect": "noMatch"}|} -> "noMatch"
        | {|{"dialect": "selfClosing"}|} -> "selfClosing"
        | _ -> failwith ("Unsupported fixture configuration: " ^ config)
      in
      (String.sub title 0 from, Some dialect)

type tree_spec = { name : string; children : tree_spec list option }

exception Fixture_mismatch of string

let tree_spec source =
  let length = String.length source in
  let word_char = function
    | ' ' | '\t' | '\r' | '\n' | '(' | ')' | ',' -> false
    | _ -> true
  in
  let rec name_end index =
    if index < length && word_char source.[index] then name_end (index + 1)
    else index
  in
  let rec skip index =
    if index < length then
      match source.[index] with
      | ' ' | '\t' | '\r' | '\n' | ',' -> skip (index + 1)
      | _ -> index
    else index
  in
  let rec parse index =
    let from = skip index in
    let to_ = name_end from in
    if from = to_ then failwith ("Malformed tree fixture: " ^ source);
    let name = String.sub source from (to_ - from) in
    let next = skip to_ in
    if next + 5 <= length && String.sub source next 5 = "(...)" then
      ({ name; children = None }, next + 5)
    else if next < length && source.[next] = '(' then
      let children, stop = parse_children (next + 1) in
      ({ name; children = Some children }, stop)
    else ({ name; children = Some [] }, to_)
  and parse_children index =
    let index = skip index in
    if index = length then failwith ("Unclosed tree fixture: " ^ source)
    else if source.[index] = ')' then ([], index + 1)
    else
      let child, next = parse index in
      let rest, stop = parse_children next in
      (child :: rest, stop)
  in
  let spec, next = parse 0 in
  if skip next <> length then failwith ("Trailing tree fixture text: " ^ source);
  spec

let may_ignore name =
  String.exists
    (function 'A' .. 'Z' | 'a' .. 'z' | '0' .. '9' | '_' -> false | _ -> true)
    name

let check_tree expected tree =
  let mismatch detail =
    raise (Fixture_mismatch (detail ^ "\n" ^ Tree.to_string tree))
  in
  let rec check node spec =
    let name = Node.name node in
    if name <> spec.name then
      mismatch
        (Printf.sprintf "Expected %s, got %s at %d" spec.name name
           (Node.to_ node));
    Option.iter (check_children (Node.first_child node)) spec.children
  and check_children node specs =
    match (node, specs) with
    | Some node, spec :: rest when Node.name node = spec.name ->
        check node spec;
        check_children (Node.next_sibling node) rest
    | Some node, _ when may_ignore (Node.name node) ->
        check_children (Node.next_sibling node) specs
    | None, [] -> ()
    | None, spec :: _ -> mismatch ("Missing " ^ spec.name)
    | Some node, _ ->
        mismatch
          (Printf.sprintf "Unexpected %s at %d" (Node.name node) (Node.to_ node))
  in
  check (Tree.top_node tree) expected

let contains text fragment =
  let length = String.length fragment in
  let rec search i =
    i + length <= String.length text
    && (String.sub text i length = fragment || search (i + 1))
  in
  search 0

let released_recovery_tree =
  "Document(Element(OpenTag(StartTag,TagName,⚠),Element(OpenTag(StartTag,TagName,⚠),Element(OpenTag(StartTag,TagName,⚠)))))"

let check_fixture parser suite fixture =
  let title, dialect = title_dialect fixture.title in
  let strict =
    not (contains fixture.expected "⚠" || contains fixture.expected "...")
  in
  let parser = Parse.configure ~strict ?dialect parser in
  let tree = Parse.parse parser (input fixture.text) in
  let expected = tree_spec fixture.expected in
  let known_recovery_mismatch =
    suite = "tags" && title = "Parses multiple unfinished tags in a row"
  in
  if known_recovery_mismatch then (
    (* The pinned fixture expects three extra Element-level errors. Verify
       both the authored assertion's discrepancy and the exact npm tree. *)
    (match check_tree expected tree with
    | () -> failwith "The recorded upstream fixture mismatch no longer occurs"
    | exception Fixture_mismatch _ -> ());
    let observed = Tree.to_string tree in
    if observed <> released_recovery_tree then
      failwith ("Released @lezer/html recovery tree differs: " ^ observed);
    Printf.printf "XFAIL %s %s (released recovery tree matched)\n%!" suite title;
    false)
  else (
    check_tree expected tree;
    true)

let js_script_type attrs =
  match Lezer_html.Attributes.find_opt "type" attrs with
  | None -> true
  | Some value -> (
      match String.lowercase_ascii value with
      | "" | "module" -> true
      | value -> (
          match String.split_on_char '/' value with
          | [
           ("text" | "application");
           ("javascript" | "ecmascript" | "x-javascript" | "x-ecmascript");
          ] ->
              true
          | _ -> false))

type edit = Delete | Insert of string | Replace of string

let check_incremental doc pos edit =
  let parser = Parse.configure ~buffer_length:2 Lezer_html.parser in
  let parts from to_ =
    let length = String.length doc in
    let from = min from length and to_ = min to_ length in
    String.sub doc from (to_ - from)
  in
  let added, deleted =
    match edit with
    | Delete -> ("", 1)
    | Insert text -> (text, 0)
    | Replace text -> (text, 1)
  in
  let updated =
    parts 0 pos ^ added ^ parts (pos + deleted) (String.length doc)
  in
  (* Preserve the endpoints passed by the pinned test's check helper. *)
  let change =
    Fragment.
      {
        from_a = pos;
        to_a = pos + String.length added;
        from_b = pos;
        to_b = pos + deleted;
      }
  in
  let fragments =
    Parse.parse parser (input doc) |> Fragment.add_tree |> fun fragments ->
    Fragment.apply_changes ~min_gap:2 fragments [ change ]
  in
  let updated = input updated in
  let incremental = Tree.to_string (Parse.parse ~fragments parser updated) in
  let fresh = Tree.to_string (Parse.parse parser updated) in
  if incremental <> fresh then
    failwith
      (Printf.sprintf "Incremental tree %s differs from fresh tree %s"
         incremental fresh)

let incremental_cases =
  [
    ( "doesn't get confused by reused opening tags",
      [ ("<code><code>mgnbni</code></code>", 29, Delete) ] );
    ( "can handle a renamed opening tag after a self-closing",
      [ ("<p>one two three four five six seven<p>eight", 37, Replace "a") ] );
    ( "is okay with nameless elements",
      [
        ("<body><code><img></code><>body>", 14, Replace ">");
        ("abcde<>fghij<", 12, Replace ">");
      ] );
    ( "doesn't get confused by an invalid close tag receiving a matching open \
       tag",
      [ ("<div><p>foo</body>", 0, Insert "<body>") ] );
  ]

let check_nesting_api () =
  let parser = Parse.as_parser Lezer_json.parser in
  let wrap =
    Lezer_html.configure_nesting
      ~tags:
        [
          { tag = "style"; attrs = None; parser };
          { tag = "textarea"; attrs = None; parser };
          {
            tag = "x-code";
            attrs =
              Some
                (fun attrs ->
                  let get name = Lezer_html.Attributes.find_opt name attrs in
                  get "a" = Some "1" && get "flag" = Some "");
            parser;
          };
        ]
      ~attributes:
        [
          { name = "x"; tag_name = Some "div"; parser };
          { name = "y"; tag_name = None; parser };
          { name = "z"; tag_name = None; parser };
        ]
      ()
  in
  let html =
    {|😀<style>0</style><textarea>1</textarea><x-code a=0 a=1 flag>2</x-code><DIV x=3></DIV><div x="4" y=5 z="6|}
  in
  let tree =
    Parse.parse (Parse.configure ~wrap Lezer_html.parser) (input html)
  in
  let mounts = ref [] in
  Tree.iterate ~mode:(Tree.mode ~ignore_mounts:true ()) tree
    ~enter:(fun cursor ->
      let node = Tree_cursor.node cursor in
      Option.iter
        (fun (mount : Tree.mount) ->
          let ranges =
            Option.map
              (List.map (fun range -> (range.Range.from, range.to_)))
              mount.overlay
          in
          if Tree.to_string mount.tree <> "JsonText(Number)" then
            failwith "Embedded JSON was parsed outside its content range";
          mounts :=
            ( Node.name node,
              Node.from node,
              Node.to_ node,
              mount.bracketed,
              ranges )
            :: !mounts)
        (Node.prop node Tree.mounted);
      true);
  let expected =
    [
      ("StyleText", 9, 10, true, None);
      ("TextareaText", 28, 29, true, None);
      ("Element", 40, 71, false, Some [ (21, 22) ]);
      ("Attribute", 91, 96, true, Some [ (3, 4) ]);
      ("Attribute", 97, 100, false, Some [ (2, 3) ]);
    ]
  in
  let actual = List.rev !mounts in
  (if actual <> expected then
     let show (name, from, to_, bracketed, ranges) =
       let ranges =
         match ranges with
         | None -> "replacement"
         | Some ranges ->
             List.map (fun (a, b) -> Printf.sprintf "%d-%d" a b) ranges
             |> String.concat ", "
       in
       Printf.sprintf "%s %d-%d, bracketed %b, %s" name from to_ bracketed
         ranges
     in
     failwith
       ("Nested mount ranges differ from @lezer/html 1.3.13. Actual:\n"
       ^ String.concat "\n" (List.map show actual)));
  Printf.printf "1 supplemental nesting API oracle case passed\n%!"

let () =
  let passed = ref 0 and failed = ref 0 and xfail = ref 0 and skipped = ref 0 in
  let run title check =
    try if check () then incr passed else incr xfail
    with exn ->
      incr failed;
      let detail =
        match exn with
        | Fixture_mismatch detail -> detail
        | exn -> Printexc.to_string exn
      in
      Printf.eprintf "FAIL %s: %s\n%!" title detail
  in
  let run_fixtures suite parser cases =
    List.iter
      (fun fixture ->
        run
          (suite ^ " " ^ fixture.title)
          (fun () -> check_fixture parser suite fixture))
      cases
  in
  let tags = fixtures Html_fixtures.tags in
  let vue = fixtures Html_fixtures.vue in
  let mixed = fixtures Html_fixtures.mixed in
  if
    List.length tags <> 35
    || List.length vue <> 5
    || List.length mixed <> 7
    || List.length incremental_cases <> 4
  then failwith "Pinned HTML test count changed";
  run_fixtures "tags" Lezer_html.parser tags;
  run_fixtures "vue" Lezer_html.parser vue;
  (match Javascript_parser.parser with
  | Some parser ->
      let wrap =
        Lezer_html.configure_nesting
          ~tags:[ { tag = "script"; attrs = Some js_script_type; parser } ]
          ()
      in
      run_fixtures "mixed" (Parse.configure ~wrap Lezer_html.parser) mixed
  | None ->
      skipped := List.length mixed;
      Printf.printf
        "SKIP %d mixed cases: OCaml Lezer JavaScript library unavailable\n%!"
        !skipped);
  List.iter
    (fun (title, edits) ->
      run ("Incremental parsing " ^ title) (fun () ->
          List.iter
            (fun (doc, pos, edit) -> check_incremental doc pos edit)
            edits;
          true))
    incremental_cases;
  Printf.printf
    "@lezer/html 1.3.13: %d passed, %d upstream xfail, %d skipped, %d failed \
     (51 registered)\n\
     %!"
    !passed !xfail !skipped !failed;
  if !failed <> 0 then exit 1;
  check_nesting_api ()
