module Browser = Codemirror_ml_melange
module Dom = Browser.Dom
module State = Codemirror_ml_state
module Editor = Codemirror_ml_view.Editor_view

let create () =
  let root = Dom.Document (Option.get (Dom.global_document ())) in
  let element selector = Option.get (Dom.query_selector root selector) in
  let binding =
    Browser.Editor_host.bind_retained ~root ~editor:(element "#editor")
      ~scroller:(element "#scroller") ~content:(element "#content") ()
  in
  let phrases =
    State.Facet.of_ State.Editor_state.phrases
      [ ("Go to line", "Jump to"); ("go", "jump"); ("close", "dismiss") ]
  in
  let text = State.Utf16.of_utf8 "ab\n😀Z\nlast\nend" in
  let view =
    Editor.create ~host:binding.host ~extensions:phrases
      ~doc:(State.Change_set.String text) ~selection:(State.Editor_selection.single 5)
      ()
  in
  binding.attach view;
  view

let open_dialog = Codemirror_ml_search.Goto_line.goto_line

let head view =
  State.Editor_state.selection (Editor.state view)
  |> State.Editor_selection.main |> State.Selection_range.head

let destroy view = Result.get_ok (Editor.destroy view)
