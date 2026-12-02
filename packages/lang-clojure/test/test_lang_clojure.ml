open Codemirror_ml_language
open Codemirror_ml_state
module Highlight = Codemirror_ml_lezer_highlight.Highlight

let () =
  let source =
    Utf16.of_utf8
      ({|(defn render [x] {:emoji "🚀" :value #?(:cljs 42 :clj nil)}) ; note
#_[:ignored 7] #inst "2026" #js {:ok true}|}
      ^ "\n(全map\u{3000}:色 42) (🚀map\u{feff}nil)")
  in
  let state =
    Editor_state.create ~doc:(Change_set.String source)
      ~extensions:
        (Extension.group
           [
             Language.Support.extension (Codemirror_ml_lang_clojure.clojure ());
             Facet.of_ Language.parse_clock (fun () -> 0.);
           ])
      ()
  in
  let open Highlight.Tags in
  let highlighter =
    Highlight.Highlighter.of_tags
      [
        ([ keyword ], "keyword");
        ([ atom ], "atom");
        ([ bool ], "bool");
        ([ number ], "number");
        ([ string ], "string");
        ([ null ], "null");
        ([ comment ], "comment");
        ([ meta ], "meta");
      ]
  in
  let tree = Language.syntax_tree state in
  let spans = ref [] in
  Highlight.highlight_tree tree [ highlighter ] ~put_style:(fun from to_ tag ->
      let text = Utf16.to_utf8 (Utf16.sub source from (to_ - from)) in
      spans := (from, to_, text, tag) :: !spans);
  let expected =
    [
      (1, 5, "defn", "keyword");
      (18, 24, ":emoji", "atom");
      (25, 29, {|"🚀"|}, "string");
      (30, 36, ":value", "atom");
      (40, 45, ":cljs", "atom");
      (46, 48, "42", "number");
      (49, 53, ":clj", "atom");
      (54, 57, "nil", "null");
      (61, 67, "; note", "comment");
      (68, 82, "#_[:ignored 7]", "comment");
      (83, 88, "#inst", "meta");
      (89, 95, {|"2026"|}, "string");
      (96, 99, "#js", "meta");
      (101, 104, ":ok", "atom");
      (105, 109, "true", "bool");
      (112, 116, "全map", "keyword");
      (117, 119, ":色", "atom");
      (120, 122, "42", "number");
      (125, 130, "🚀map", "keyword");
      (131, 134, "nil", "null");
    ]
  in
  let actual = List.rev !spans in
  if expected <> actual then (
    Printf.eprintf "%s\n" (Lezer_common.Tree.to_string tree);
    List.iter
      (fun (from, to_, text, tag) ->
        Printf.eprintf "%d-%d %s %S\n" from to_ tag text)
      actual;
    failwith "Clojure reader highlighting differs from the expected UTF-16 spans")
