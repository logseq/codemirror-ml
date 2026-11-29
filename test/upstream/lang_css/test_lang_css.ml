(* Supplemental references from @codemirror/lang-css at
   253b0baa868d87d0a57fd9e1ac5415b20881ccaf. The package has no runnable
   upstream CodeMirror tests. *)

open Codemirror_ml_autocomplete
open Codemirror_ml_lang_css
open Codemirror_ml_language
open Codemirror_ml_state
open Lezer_common
module Highlight = Codemirror_ml_lezer_highlight.Highlight

let text = Input.Text.of_utf8
let units s = Input.Text.to_code_units (text s)
let string units = Input.Text.to_wtf8 (Input.Text.of_code_units units)
let check label expected actual = if expected <> actual then failwith label

let editor ?(extra = []) doc =
  Editor_state.create
    ~doc:(Change_set.String (text doc))
    ~extensions:
      (Extension.group
         (Language.Support.extension (css ())
         :: Facet.of_ Language.parse_clock (fun () -> 0.)
         :: extra))
    ()

let reference =
  ":root {\n\
  \  --brand: #abC;\n\
  \  color:\n\
  \    red;\n\
   }\n\
   @keyframes drift {\n\
  \  50% { inset: 2px; }\n\
   }\n"

let metadata () =
  let editor = editor reference in
  let language = Language.Lr_language.language css_language in
  check "CSS language name" "css" (Language.name language);
  check "support keeps the LR language" true
    (Language.Support.language (css ()) == language);
  let at key = Editor_state.language_data_at editor key 1 in
  check "CSS comment delimiters"
    [
      {
        Language.Data.line = None;
        block = Some { opening = text "/*"; closing = text "*/" };
      };
    ]
    (at Language.Data.comment_tokens);
  check "CSS custom word character" [ text "-" ] (at Language.Data.word_chars);
  check "CSS uses default bracket configuration" []
    (at Language.Data.close_brackets);
  match at Indent.indent_on_input_rule with
  | [ trigger ] ->
      check "CSS indentation regex"
        [ true; true; false; false; false; false ]
        (List.map
           (fun s -> trigger (text s))
           [ "}"; "\u{a0}}"; "\u{85}}"; "} "; "}\n"; "" ])
  | _ -> failwith "missing CSS indentation trigger"

let indentation_and_folding () =
  let editor = editor reference in
  let doc = Editor_state.doc editor in
  let lines =
    List.init (Text.lines doc) (fun i -> Text.line_bounds doc (i + 1))
  in
  check "CSS declaration and block indentation"
    (List.map Option.some [ 0; 2; 2; 4; 0; 0; 2; 0; 0 ])
    (List.map
       (fun (line : Text.line_bounds) ->
         Indent.get_indentation_at editor line.from)
       lines);
  check "CSS Block and KeyframeList fold ranges"
    [
      Some { Range.from = 7; to_ = 43 };
      None;
      None;
      None;
      None;
      Some { Range.from = 63; to_ = 86 };
      None;
      None;
      None;
    ]
    (List.map
       (fun (line : Text.line_bounds) ->
         Fold.foldable editor ~line_start:line.from ~line_end:line.to_)
       lines)

let highlighting () =
  let editor = editor reference in
  let spans = ref [] in
  Highlight.highlight_tree (Language.syntax_tree editor)
    [ Highlight.Highlighter.class_ ] ~put_style:(fun from to_ tag ->
      spans := (from, to_, tag) :: !spans);
  check "CSS upstream class highlight spans"
    [
      (0, 1, "tok-punctuation");
      (1, 5, "tok-className");
      (6, 7, "tok-punctuation");
      (10, 17, "tok-variableName");
      (17, 18, "tok-punctuation");
      (19, 23, "tok-literal");
      (23, 24, "tok-punctuation");
      (27, 32, "tok-propertyName");
      (32, 33, "tok-punctuation");
      (38, 41, "tok-atom");
      (41, 42, "tok-punctuation");
      (43, 44, "tok-punctuation");
      (45, 55, "tok-keyword");
      (56, 61, "tok-labelName");
      (62, 63, "tok-punctuation");
      (66, 68, "tok-number");
      (68, 69, "tok-keyword");
      (70, 71, "tok-punctuation");
      (72, 77, "tok-propertyName");
      (77, 78, "tok-punctuation");
      (79, 80, "tok-number");
      (80, 82, "tok-keyword");
      (82, 83, "tok-punctuation");
      (84, 85, "tok-punctuation");
      (86, 87, "tok-punctuation");
    ]
    (List.rev !spans)

let host =
  { Editor.apply_snippet = (fun _ () _ ~from:_ ~to_:_ -> assert false) }

let query ?(activation = Completion.Implicit) editor pos =
  let source =
    match Editor.sources_at editor ~pos with
    | [ source ] -> source
    | _ -> failwith "expected a single registered CSS completion source"
  in
  check "CSS source identity" true (source == css_completion_source);
  match
    source.run host
      {
        state = editor;
        pos;
        activation;
        view = None;
        aborted = (fun () -> false);
        on_abort = (fun ~on_doc_change:_ _ -> ());
      }
  with
  | Completion.Immediate result -> result
  | Completion.Async _ -> failwith "CSS completions must be synchronous"

let marked ?extra ?activation doc =
  let index = String.index doc '|' in
  let left = String.sub doc 0 index in
  let right = String.sub doc (index + 1) (String.length doc - index - 1) in
  let editor = editor ?extra (left ^ right) in
  (editor, query ?activation editor (Input.Text.length (text left)))

let option_ option =
  (string option.Completion.label, Option.map string option.kind)

let check_catalog doc activation expected_from expected_count selected =
  let editor, answer = marked ~activation doc in
  let answer = Option.get answer in
  check "completion start" expected_from answer.from;
  check "completion count" expected_count (List.length answer.options);
  let present = List.map option_ answer.options in
  List.iter (fun option -> check doc true (List.mem option present)) selected;
  let valid = Option.get answer.valid_for in
  check "identifier completion validity"
    [ true; true; true; true; false; false; false; false; false ]
    (List.map
       (fun s -> valid (units s) ~from:0 ~to_:0 editor)
       [ ""; "red"; "_x"; "two-words"; "-"; "--"; "--brand"; "é"; "@layer" ])

let completion_catalog () =
  check_catalog "a { col|or: red; }" Completion.Implicit 4 0 [];
  check_catalog "a { color: re|; }" Completion.Implicit 11 561
    [
      ("color", Some "keyword");
      ("inherit", Some "keyword");
      ("red", Some "constant");
    ];
  check_catalog "a { color:|; }" Completion.Explicit 10 0 [];
  check_catalog "a:nth-|child(2) {}" Completion.Implicit 2 63
    [ ("nth-child", Some "class") ];
  check_catalog "art|icle {}" Completion.Implicit 0 78
    [ ("article", Some "type") ];
  check_catalog "@lay|er utilities {}" Completion.Implicit 0 19
    [ ("@layer", Some "keyword") ];
  check "implicit completion in blank block" None (snd (marked "a { | }"))

let properties () =
  let calls = ref 0 in
  let provider =
    property_names (fun () ->
        incr calls;
        if !calls = 1 then None
        else
          Some
            [
              "inherited";
              "color";
              "borderRadius";
              "border-radius";
              "WebkitMaskImage";
              "cssFloat";
              "cssText";
            ])
  in
  let get ?activation doc =
    Option.get (snd (marked ~extra:[ provider ] ?activation doc))
  in
  check "unavailable CSSOM" [] (get "a { col|or: red; }").options;
  let expected =
    [
      ("-webkit-mask-image", "-webkit-mask-image: ");
      ("border-radius", "border-radius: ");
      ("color", "color: ");
      ("inherited", "inherited: ");
    ]
  in
  let applies option =
    match option.Completion.apply with
    | Completion.Insert_text text -> (string option.label, string text)
    | _ -> failwith "property completion must insert a declaration prefix"
  in
  List.iter
    (fun (doc, activation, from) ->
      let result = get ~activation doc in
      check doc from result.from;
      check doc expected (List.map applies result.options))
    [
      ("a { col|or: red; }", Completion.Implicit, 4);
      ("a { | }", Completion.Explicit, 4);
      ("a { back| }", Completion.Implicit, 4);
      ("a { -| }", Completion.Implicit, 4);
    ];
  check "first available CSSOM is cached" 2 !calls

let variables () =
  let expected =
    [ ("--brand", Some "variable"); ("--accent", Some "variable") ]
  in
  let prefix =
    ":root { --brand: red; --brand: green; --accent: blue } a { color: "
  in
  List.iter
    (fun (doc, activation, from) ->
      let editor, answer = marked ~activation (prefix ^ doc) in
      let answer = Option.get answer in
      check "variable completion start" from answer.from;
      check "unique variables in source order" expected
        (List.map option_ answer.options);
      let valid = Option.get answer.valid_for in
      check "variable completion validity"
        [ false; true; true; true; false ]
        (List.map
           (fun s -> valid (units s) ~from:0 ~to_:0 editor)
           [ ""; "-"; "--"; "--brand"; "--é" ]))
    [
      ("var(--br|) }", Completion.Implicit, 70);
      ("var(|) }", Completion.Explicit, 70);
      ("var(-|) }", Completion.Implicit, 70);
    ];
  check "implicit completion in empty var()" None
    (snd (marked (prefix ^ "var(|) }")))

let supplemental_cases =
  [
    ("API: State language metadata and indent-on-input", metadata);
    ( "API: declaration indentation and block/keyframe folding",
      indentation_and_folding );
    ("API: pinned Lezer class highlight spans", highlighting);
    ("API: selector, at-rule, and value completion catalog", completion_catalog);
    ("API: host property completion and caching", properties);
    ("API: custom property names and var() completion", variables);
  ]

let () =
  List.iter
    (fun (title, run) ->
      try run () with Failure reason -> failwith (title ^ ": " ^ reason))
    supplemental_cases;
  Printf.printf
    "0 pinned CodeMirror CSS registrations and %d supplemental API cases passed\n\
     %!"
    (List.length supplemental_cases)
