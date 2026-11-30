open Codemirror_ml_legacy_modes
module Stream = Mode.Stream

(* Styled UTF-16 intervals from the CodeMirror 5.65.18 RST runmode. Adjacent
   intervals with the same semantic tags are merged, as in editor display. *)
let document =
  [
    ("Title 😀", []);
    ("======", [ (0, 6, "heading") ]);
    ( "😀 **bold** *em* ``literal`` 10,200 +4 -3",
      [
        (3, 11, "strong");
        (12, 16, "emphasis");
        (17, 28, "string.special");
        (29, 35, "number");
        (35, 38, "inserted");
        (38, 41, "deleted");
      ] );
    ( ":ref:`target text` and `more`:key: and ref_ |sub|__ [1]_ [key]_",
      [
        (0, 1, "meta");
        (1, 4, "keyword");
        (4, 6, "meta");
        (6, 17, "string");
        (17, 18, "meta");
        (23, 24, "meta");
        (24, 28, "string");
        (28, 30, "meta");
        (30, 33, "keyword");
        (33, 34, "meta");
        (39, 43, "link");
        (44, 49, "variableName.special");
        (49, 51, "link");
        (52, 53, "quote");
        (53, 54, "quote number");
        (54, 56, "quote");
        (57, 63, "quote");
      ] );
    ( ".. _example: https://example.com/path?q=3",
      [ (0, 3, "meta"); (3, 11, "link"); (11, 13, "meta"); (13, 41, "link") ] );
    ( ".. |sub| replace:: copy",
      [
        (0, 3, "meta");
        (3, 8, "variableName.special");
        (9, 16, "keyword");
        (16, 19, "meta");
      ] );
    ( ".. [2] second",
      [
        (0, 3, "meta"); (3, 4, "quote"); (4, 5, "quote number"); (5, 7, "quote");
      ] );
    (".. [cite] citation", [ (0, 3, "meta"); (3, 10, "quote") ]);
    (".. plain comment", [ (0, 3, "meta"); (3, 16, "comment") ]);
    ("   still *comment*", [ (0, 9, "comment"); (9, 18, "comment emphasis") ]);
    ("outside", []);
    ("source::", []);
    ( "   42 ``verbatim``",
      [
        (0, 3, "meta");
        (3, 5, "meta number");
        (5, 6, "meta");
        (6, 18, "meta string.special");
      ] );
    ("outside", []);
    ( ".. code-block:: python",
      [ (0, 3, "meta"); (3, 13, "keyword"); (13, 16, "meta") ] );
    ( "   def greet():",
      [ (3, 6, "keyword"); (7, 12, "variableName.definition") ] );
    ("", []);
    ("      return \"😀\"", [ (6, 12, "keyword"); (13, 17, "string") ]);
    ("outside **again**", [ (8, 17, "strong") ]);
    ( ":math:`\\frac{x}{2}` end",
      [
        (0, 1, "meta");
        (1, 5, "keyword");
        (5, 7, "meta");
        (7, 12, "tagName");
        (12, 13, "bracket");
        (14, 16, "bracket");
        (16, 17, "atom number");
        (17, 18, "bracket");
        (18, 19, "meta");
      ] );
    (".. math::", [ (0, 3, "meta"); (3, 7, "keyword"); (7, 9, "meta") ]);
    ( "   \\frac{x}{2}",
      [
        (3, 8, "tagName");
        (8, 9, "bracket");
        (10, 12, "bracket");
        (12, 13, "atom number");
        (13, 14, "bracket");
      ] );
    ("outside", []);
    ( "    >>> print(7)",
      [
        (4, 7, "operator");
        (8, 13, "variableName.standard");
        (14, 15, "number number");
      ] );
    ("outside", []);
    ("broken **unfinished", []);
    ( "|a|__:ref:`foo`",
      [
        (0, 3, "variableName.special");
        (3, 5, "link");
        (5, 10, "string");
        (10, 11, "meta");
      ] );
  ]

let record from stop style spans =
  match (style, spans) with
  | None, _ -> spans
  | Some style, (first, last, previous) :: rest
    when from = last && style = previous ->
      (first, stop, style) :: rest
  | Some style, _ -> (from, stop, style) :: spans

let highlights state source =
  let mode = Rst.rst in
  let stream = Stream.create ~tab_size:4 ~indent_unit:2 (Mode.text source) in
  let rec tokenize retries spans =
    if Stream.eol stream then List.rev spans
    else
      let from = Stream.pos stream in
      Stream.set_start stream from;
      let style = mode.token stream state in
      let stop = Stream.pos stream in
      if stop > from then tokenize 0 (record from stop style spans)
      else if retries < 10 then tokenize (retries + 1) spans
      else failwith ("RST tokenizer did not advance in " ^ source)
  in
  if Stream.eol stream then mode.blank_line state 2;
  tokenize 0 []

let () =
  let state = ref (Rst.rst.start_state 2) in
  List.iter
    (fun (source, expected) ->
      let actual = highlights !state source in
      if actual <> expected then (
        List.iter
          (fun (from, stop, style) ->
            Printf.eprintf "%d:%d %s\n" from stop style)
          actual;
        failwith ("Unexpected RST UTF-16 spans in " ^ source));
      state := Rst.rst.copy_state !state)
    document
