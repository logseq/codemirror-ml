(* Adapted from @codemirror/lang-go 6.0.1, test/test-complete.ts, at
   b6aa0b765989c9bc0924def77fdef2f25be5ca70. See ../../../packages/lang-go/LICENSE. *)

open Codemirror_ml_state
open Codemirror_ml_language
open Codemirror_ml_autocomplete
module Go = Codemirror_ml_lang_go

let check label condition = if not condition then failwith label
let utf8 units = Utf16.of_code_units units |> Utf16.to_utf8
let code_units string = Utf16.of_utf8 string |> Utf16.to_code_units

let create ?selection extension source =
  Editor_state.create ~doc:(Change_set.String (Utf16.of_utf8 source)) ?selection
    ~extensions:(Extension.group [ extension; Facet.of_ Language.parse_clock (fun () -> 0.) ])
    ()

let query source state pos activation =
  let context =
    { Completion.state; pos; activation; view = None; aborted = (fun () -> false);
      on_abort = (fun ~on_doc_change:_ _ -> ()) }
  in
  match source context with
  | Completion.Immediate value -> value
  | Completion.Async _ -> failwith "Go completion unexpectedly returned an async answer"

let local_labels source explicit =
  let marker = String.index source '|' in
  let left = String.sub source 0 marker in
  let right = String.sub source (marker + 1) (String.length source - marker - 1) in
  let pos = Utf16.length (Utf16.of_utf8 left) in
  let extension = Language.extension (Language.Lr_language.language Go.go_language) in
  let state = create ~selection:(Editor_selection.single pos) extension (left ^ right) in
  let activation = if explicit then Completion.Explicit else Completion.Implicit in
  match query Go.local_completion_source state pos activation with
  | None -> ""
  | Some result ->
      List.map (fun option -> utf8 option.Completion.label) result.options
      |> List.sort String.compare |> String.concat " "

let go_completion_cases =
  [
    ("Go local completion doesn't complete from nothing unless explicit", ("var x = 1\n|", false, ""));
    ("Go local completion completes locals", ("var x = 1\n|", true, "x"));
    ("Go local completion completes locals defined in a list", ("var (x = 1; y = 2)\n|", true, "x y"));
    ("Go local completion completes locals defined as a set", ("var a, b = 1, 2\n|", true, "a b"));
    ("Go local completion completes constants", ("const (a = 1; b = 2)\na|", false, "a b"));
    ("Go local completion completes shorthand variables", ("a, b := 1, 2\na|", false, "a b"));
    ("Go local completion completes function names", ("func a() {}\na|", false, "a"));
    ("Go local completion doesn't complete method names", ("func(T) a() {}\na|", false, ""));
    ("Go local completion completes arguments", ("func foo(a, b int, c T) {\n  a|\n}", false, "a b c foo"));
    ("Go local completion completes imports", ("import a \"p1\"\nimport (b \"p2\"; c \"p3\")\na|", false, "a b c"));
    ("Go local completion completes type names", ("type a = T\ntype (b U; c V)\na|", false, "a b c"));
    ("Go local completion completes from outer scopes", ("var x = 1\nfunc y(z nil) {\na|\n}", false, "x y z"));
    ("Go local completion doesn't complete from inner or sibling scopes",
     ("func f(j int) {\n  var u = 2\n}{\n  {\n    var q = 3\n  }\na|\n}", false, "f"));
  ]

let check_language_data () =
  let state = create (Language.Support.extension (Go.go ())) "package p" in
  let data key = Editor_state.language_data_at state key 0 in
  check "Go language name"
    (Option.map Language.name (Editor_state.facet state Language.language) = Some "go");
  check "Go comment tokens"
    (data Language.Data.comment_tokens =
     [ { line = Some (Utf16.of_utf8 "//");
         block = Some { opening = Utf16.of_utf8 "/*"; closing = Utf16.of_utf8 "*/" } } ]);
  check "Go close brackets"
    (data Language.Data.close_brackets =
     [ { brackets = [ "("; "["; "{"; "'"; "\""; "`" ];
         before = None; string_prefixes = [] } ]);
  match data Indent.indent_on_input_rule with
  | [ rule ] ->
      List.iter (fun (source, expected) ->
          check ("Go indent-on-input: " ^ source) (rule (Utf16.of_utf8 source) = expected))
        [ ("case", true); ("\u{00a0}default", true); ("  }", true); ("case ", false);
          ("case:", false); ("cases", false); ("}\n", false) ]
  | _ -> failwith "Expected one Go indent-on-input rule"

let check_indent_and_fold () =
  let source =
    {|package p
func f() {
  switch x {
  case 0:
    return
  default:
    break
  }
  select {
  case <-ch:
    f()
  }
  /* 🚀
     x */
}|}
  in
  let state = create (Language.Support.extension (Go.go ())) source in
  let text = Editor_state.doc state in
  let context = Indent.Indent_context.create state in
  let actual =
    List.init (Text.lines text) (fun line ->
        let ({ from; to_; _ } : Text.line_bounds) = Text.line_bounds text (line + 1) in
        (Indent.get_indentation context from,
         Option.map (fun { Fold.from; to_ } -> (from, to_))
           (Fold.foldable state ~line_start:from ~line_end:to_)))
  in
  let expected =
    [ (Some 0, None); (Some 0, Some (20, 134)); (Some 2, Some (33, 78));
      (Some 2, None); (Some 4, None); (Some 2, None); (Some 4, None); (Some 2, None);
      (Some 2, Some (90, 114)); (Some 2, None); (Some 4, None); (Some 2, None);
      (Some 2, Some (120, 131)); (None, None); (Some 0, None) ]
  in
  check "Go switch/select indentation and block/comment fold spans" (actual = expected)

let check_completion_support () =
  let extension = Language.Support.extension (Go.go ()) in
  let state = create extension "var 雪 = 1\nfu" in
  let get state pos = Editor_state.language_data_at state Go.completion_sources pos in
  match get state 12 with
  | [ candidates; locals ] ->
      let candidates_result = query candidates state 12 Completion.Implicit |> Option.get in
      let locals_result = query locals state 12 Completion.Implicit |> Option.get in
      let local_labels = List.map (fun item -> utf8 item.Completion.label) locals_result.options in
      check "Go support completion order and UTF-16 replacement offsets"
        (candidates_result.from = 10 && locals_result.from = 10 && local_labels = [ "雪" ]);
      let valid_for = Option.get locals_result.valid_for in
      check "Go valid-for recognizes Unicode identifiers"
        (valid_for (code_units "雪") ~from:10 ~to_:11 state
         && not (valid_for (code_units "雪-") ~from:10 ~to_:12 state));
      let describe item =
        (utf8 item.Completion.label, Option.map utf8 item.detail, Option.map utf8 item.kind)
      in
      let expected_snippets =
        [
          ("func", Some "declaration"); ("func", Some "method declaration");
          ("var", Some "declaration"); ("type", Some "declaration");
          ("const", Some "declaration"); ("type", Some "alias declaration");
          ("for", Some "loop"); ("for", Some "range"); ("select", Some "statement");
          ("case", None); ("switch", Some "statement"); ("switch", Some "type statement");
          ("if", Some "block"); ("if", Some "/ else block"); ("import", Some "declaration");
        ]
      in
      let expected_keywords =
        String.split_on_char ' '
          "interface struct chan map package go return break continue goto fallthrough else defer range true false nil"
        |> List.map (fun label -> (label, None))
      in
      let keyword_kinds items = List.map (fun (label, detail) -> (label, detail, Some "keyword")) items in
      check "Go support exposes the pinned snippet and keyword order"
        (List.map describe Go.snippets = keyword_kinds expected_snippets
         && List.map describe candidates_result.options
            = keyword_kinds (expected_snippets @ expected_keywords));
      let comment = create extension "// fu" in
      check "Go snippets and locals are suppressed in a comment"
        (query candidates comment 5 Completion.Explicit = None
         && query locals comment 5 Completion.Explicit = None);
      let first = List.hd candidates_result.options in
      let applied = ref false in
      let view : Go.completion_view =
        { apply_snippet = (fun template picked ~from ~to_ ->
            let instance =
              Snippet.instantiate template ~at:from ~line_text:[||] ~indent_unit:(code_units "  ")
            in
            check "Go completion delegates the selected snippet and replacement range"
              (picked == first && from = 10 && to_ = 12
               && List.map utf8 instance.lines = [ "func name(params) type {"; "  "; "}" ]);
            applied := true) }
      in
      (match first.apply with
       | Completion.Custom apply -> apply view first ~from:10 ~to_:12
       | _ -> failwith "Function declaration completion lost its snippet");
      check "Go snippet application reached the host" !applied
  | _ -> failwith "Expected two ordered Go completion sources"

let supplemental_cases =
  [
    ("Go State API: language identity, comments, brackets and indent triggers", check_language_data);
    ("Go State API: indentation and UTF-16 fold ranges", check_indent_and_fold);
    ("Go State API: language-data completion sources and snippet application", check_completion_support);
  ]

let () =
  List.iter (fun (name, (source, explicit, expected)) ->
      let actual = local_labels source explicit in
      if actual <> expected then failwith (Printf.sprintf "%s: expected %S, got %S" name expected actual))
    go_completion_cases;
  List.iter (fun (name, test) ->
      try test () with exn -> failwith (name ^ ": " ^ Printexc.to_string exn)) supplemental_cases;
  Printf.printf "%d/%d pinned @codemirror/lang-go completion cases and %d supplemental cases passed\n"
    (List.length go_completion_cases) (List.length go_completion_cases) (List.length supplemental_cases)
