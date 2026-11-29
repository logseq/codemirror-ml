open Codemirror_ml_melange
module Editor = Codemirror_ml_view.Editor_view
module State = Codemirror_ml_state

let check message condition = if not condition then failwith message

let run () =
  let root = Dom.Document (Option.get (Dom.global_document ())) in
  let element selector = Option.get (Dom.query_selector root selector) in
  let scroller = element "#scroller" in
  let binding =
    Editor_host.bind_retained ~root ~editor:(element "#editor") ~scroller
      ~content:(element "#content") ()
  in
  let line = "target " ^ String.make 120 'x' in
  let doc = String.concat "\n" (line :: List.init 15 (fun _ -> "other")) in
  let view =
    Editor.create ~host:binding.host
      ~doc:(State.Change_set.String (State.Utf16.of_utf8 doc))
      ()
  in
  binding.attach view;
  Editor.measure view;
  let reveal () =
    let target_effect =
      Editor.scroll_into_view ~x_margin:0. ~y_margin:0.
        (State.Selection_range.cursor 0)
    in
    Result.get_ok
      (Editor.dispatch_specs view
         [ State.Transaction.spec ~effects:[ target_effect ] () ]);
    Editor.measure view
  in
  reveal ();
  check "a target inside the visual viewport does not use native reveal"
    (Dom.scroll_top scroller = 0.);
  Dom.set_attribute (element "#fixture") "data-obscured" (Js.String.make "true");
  reveal ();
  check "fallback kept the vertical movement" (Dom.scroll_top scroller = 25.);
  check "fallback restored the editor's horizontal offset"
    (Dom.scroll_left scroller = 0.);
  check "fallback restored the outer element's horizontal offset"
    (Dom.scroll_left (element "#fixture") = 0.);
  Result.get_ok (Editor.destroy view)
