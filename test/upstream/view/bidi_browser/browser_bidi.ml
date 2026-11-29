(* From CodeMirror view 6.44.2, test/webtest-bidi.ts (MIT, Marijn Haverbeke
   and contributors). *)

module Browser = Codemirror_ml_melange
module Dom = Browser.Dom
module State = Codemirror_ml_state
module Bidi = Codemirror_ml_view.Bidi
module View = Codemirror_ml_view.Editor_view

external offset_left : Dom.element -> int = "offsetLeft" [@@mel.get]

let css_direction = function Bidi.Ltr -> "ltr" | Rtl -> "rtl"

let dom_utf16 text =
  Result.get_ok (Browser.Utf16.of_code_units (State.Utf16.to_code_units text))

let append_element document parent tag =
  let element = Dom.create_element document tag in
  Dom.append_child (Dom.node_of_element parent) (Dom.node_of_element element);
  element

let with_container document body direction run =
  let container = append_element document body "div" in
  Dom.set_attribute container "dir" (css_direction direction);
  Fun.protect
    ~finally:(fun () ->
      Dom.remove_child (Dom.node_of_element body)
        (Dom.node_of_element container))
    (fun () -> run container)

let browser_order document body direction text =
  with_container document body direction (fun container ->
      let line = append_element document container "div" in
      (* Al Bayan creates equal offsets inside some Arabic ligatures on current
         macOS Chromium. Tahoma keeps the upstream offsetLeft oracle observable. *)
      Dom.set_attribute line "style"
        "white-space: pre; font: 16px Tahoma, Arial, monospace";
      let dom_text = dom_utf16 text in
      let rec add_spans from spans =
        match State.Utf16.code_point_at text from with
        | None -> List.rev spans
        | Some code_point ->
            let size = State.Utf16.code_point_size code_point in
            let span = append_element document line "span" in
            let value = Browser.Utf16.sub dom_text from size in
            Dom.append_child (Dom.node_of_element span)
              (Dom.node_of_text (Dom.create_text document value));
            add_spans (from + size) ((from, size, span) :: spans)
      in
      let offsets =
        add_spans 0 []
        |> List.map (fun (from, size, span) -> (offset_left span, from, size))
        |> List.sort (fun (a, _, _) (b, _, _) -> Int.compare a b)
      in
      let rec check_offsets = function
        | (left, _, _) :: ((right, _, _) :: _ as rest) ->
            if left = right then
              failwith
                "Chromium gave adjacent character spans the same offsetLeft";
            check_offsets rest
        | _ -> ()
      in
      check_offsets offsets;
      List.concat_map
        (fun (_, from, size) -> List.init size (( + ) from))
        offsets)

let editor_order document body direction text =
  with_container document body direction (fun editor ->
      let scroller = append_element document editor "div" in
      let content = append_element document scroller "div" in
      let binding =
        Browser.Editor_host.bind_retained ~root:(Document document) ~editor
          ~scroller ~content ()
      in
      let view = View.create ~host:binding.host ~doc:(String text) () in
      binding.attach view;
      Fun.protect
        ~finally:(fun () -> Result.get_ok (View.destroy view))
        (fun () ->
          View.measure view;
          let line =
            State.Text.line (State.Editor_state.doc (View.state view)) 1
          in
          if View.text_direction_at view line.from <> direction then
            failwith "EditorView did not measure the expected text direction";
          let spans = Array.to_list (View.bidi_spans view line) in
          let spans = if direction = Bidi.Ltr then spans else List.rev spans in
          List.concat_map
            (fun (span : Bidi.span) ->
              let offset =
                if span.level mod 2 = 0 then fun i -> span.from + i
                else fun i -> span.to_ - 1 - i
              in
              List.init (span.to_ - span.from) offset)
            spans))

let check direction fixture () =
  let document = Option.get (Dom.global_document ()) in
  let body = Option.get (Dom.body document) in
  let text = State.Utf16.of_utf8 fixture in
  let expected = browser_order document body direction text in
  let actual = editor_order document body direction text in
  if expected <> actual then
    let order positions =
      String.concat "-" (List.map string_of_int positions)
    in
    failwith
      (Printf.sprintf "Chromium order %s differs from EditorView order %s"
         (order expected) (order actual))

let cases =
  [
    ("bidi LTR context   foo  ", check Ltr "  foo  ");
    ("bidi LTR context   مرآة  ", check Ltr "  مرآة  ");
    ("bidi LTR context (([^ء-ي]|^)و)", check Ltr "(([^ء-ي]|^)و)");
    ("bidi LTR context (ء)و)", check Ltr "(ء)و)");
    ("bidi LTR context [foo(barء)]", check Ltr "[foo(barء)]");
    ("bidi LTR context ab مرآة10 cde 20مرآة!", check Ltr "ab مرآة10 cde 20مرآة!");
    ("bidi LTR context ab12-34%م", check Ltr "ab12-34%م");
    ("bidi LTR context code123مرآة157abc", check Ltr "code123مرآة157abc");
    ("bidi LTR context codemirror", check Ltr "codemirror");
    ("bidi LTR context codeمرآة", check Ltr "codeمرآة");
    ("bidi LTR context codeمرآةabc", check Ltr "codeمرآةabc");
    ( "bidi LTR context xyאהxyאהxyאהxyאהxyאהxyאהxyאה",
      check Ltr "xyאהxyאהxyאהxyאהxyאהxyאהxyאה" );
    ("bidi LTR context ء(و)", check Ltr "ء(و)");
    ("bidi LTR context الشفرةmirror", check Ltr "الشفرةmirror");
    ("bidi LTR context ر12:34ر", check Ltr "ر12:34ر");
    ("bidi LTR context كو,", check Ltr "كو,");
    ("bidi LTR context كود1234المرآة", check Ltr "كود1234المرآة");
    ("bidi LTR context كودabcالمرآة", check Ltr "كودabcالمرآة");
    ("bidi LTR context كودالمرآة", check Ltr "كودالمرآة");
    ("bidi LTR context م1234%bc", check Ltr "م1234%bc");
    ("bidi RTL context   foo  ", check Rtl "  foo  ");
    ("bidi RTL context   مرآة  ", check Rtl "  مرآة  ");
    ("bidi RTL context (([^ء-ي]|^)و)", check Rtl "(([^ء-ي]|^)و)");
    ("bidi RTL context (ء)و)", check Rtl "(ء)و)");
    ("bidi RTL context [foo(barء)]", check Rtl "[foo(barء)]");
    ("bidi RTL context ab مرآة10 cde 20مرآة!", check Rtl "ab مرآة10 cde 20مرآة!");
    ("bidi RTL context ab12-34%م", check Rtl "ab12-34%م");
    ("bidi RTL context code123مرآة157abc", check Rtl "code123مرآة157abc");
    ("bidi RTL context codemirror", check Rtl "codemirror");
    ("bidi RTL context codeمرآة", check Rtl "codeمرآة");
    ("bidi RTL context codeمرآةabc", check Rtl "codeمرآةabc");
    ( "bidi RTL context xyאהxyאהxyאהxyאהxyאהxyאהxyאה",
      check Rtl "xyאהxyאהxyאהxyאהxyאהxyאהxyאה" );
    ("bidi RTL context ء(و)", check Rtl "ء(و)");
    ("bidi RTL context الشفرةmirror", check Rtl "الشفرةmirror");
    ("bidi RTL context ر12:34ر", check Rtl "ر12:34ر");
    ("bidi RTL context كو,", check Rtl "كو,");
    ("bidi RTL context كود1234المرآة", check Rtl "كود1234المرآة");
    ("bidi RTL context كودabcالمرآة", check Rtl "كودabcالمرآة");
    ("bidi RTL context كودالمرآة", check Rtl "كودالمرآة");
    ("bidi RTL context م1234%bc", check Rtl "م1234%bc");
  ]

let run () =
  let failures =
    List.filter_map
      (fun (title, test) ->
        match test () with
        | () -> None
        | exception exn -> Some (title ^ ": " ^ Printexc.to_string exn))
      cases
  in
  if failures <> [] then
    String.concat "\n" failures
    |> State.Utf16.of_utf8 |> dom_utf16 |> Browser.Utf16.to_js_string
    |> failwith;
  List.length cases
