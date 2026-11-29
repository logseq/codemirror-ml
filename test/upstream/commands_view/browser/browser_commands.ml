module Browser = Codemirror_ml_melange
module Dom = Browser.Dom
module State = Codemirror_ml_state
module View = Codemirror_ml_view
module Editor = View.Editor_view
module Decoration = View.Decoration
module Cases = Webtest_commands_cases

type widget = Tall | Wide

module Widget = Decoration.Widget.Make (struct
  type t = widget
  let equal = ( = )
end) ()

let tall = Widget.create Tall
let wide = Widget.create Wide

let widgets document : Browser.Editor_render.widget_host =
  let mount widget =
    Option.map
      (function
        | Tall ->
            let element = Dom.create_element document "div" in
            Dom.set_attribute element "style" "color: blue; height: 4em";
            element
        | Wide ->
            let element = Dom.create_element document "span" in
            let text = Browser.Utf16.of_js_string (String.make 100 'x') in
            Dom.append_child (Dom.node_of_element element)
              (Dom.node_of_text (Dom.create_text document text));
            element)
      (Widget.content widget)
  in
  { mount; update = (fun _ ~previous:_ _ -> false); destroy = (fun _ _ -> ());
    editable = (fun _ -> false); coords = (fun _ _ ~offset:_ ~side:_ -> None) }

let decoration : Cases.option_ -> Decoration.range option = function
  | Fold (from, to_) -> Some (Decoration.range (Decoration.replace ()) ~from ~to_)
  | Tall_block (from, to_) ->
      Some (Decoration.range (Decoration.replace ~block:true ~widget:tall ()) ~from ~to_)
  | Wide_inline pos -> Some (Decoration.range (Decoration.widget ~side:1 wide) ~from:pos ~to_:pos)
  | Line_style (pos, style) ->
      Some (Decoration.range (Decoration.line ~attributes:[("style", style)] ()) ~from:pos ~to_:pos)
  | _ -> None

let configure options state =
  let extensions =
    [
      State.Facet.of_ Editor.decorations
        (Editor.Static (Decoration.set (List.filter_map decoration options)));
      (if List.mem Cases.Wrap options then Editor.line_wrapping else State.Extension.group []);
      (if List.mem Cases.Rtl options then
         State.Facet.of_ Editor.content_attributes
           (Editor.Static_attributes [("style", "direction: rtl")])
       else State.Extension.group []);
      (if List.mem Cases.Triple_line_height options then
         let rule : Style_mod.spec = [
           (".cm-command-test .cm-line", Some [("line-height", Style_mod.Value "3")])
         ] in
         State.Facet.of_ Editor.style_modules (Result.get_ok (Style_mod.create rule))
       else State.Extension.group []);
    ]
  in
  let append = State.State_effect.of_ State.State_effect.append_config (State.Extension.group extensions) in
  State.Editor_state.update state [ State.Transaction.spec ~effects:[append] () ]
  |> State.Transaction.state

let run_assertion commands (test : Cases.assertion) =
  let document = Option.get (Dom.global_document ()) in
  let root = Dom.Document document in
  let body = Dom.node_of_element (Option.get (Dom.body document)) in
  let add parent =
    let element = Dom.create_element document "div" in
    Dom.append_child parent (Dom.node_of_element element);
    element
  in
  let editor = add body in
  let scroller = add (Dom.node_of_element editor) in
  let content = add (Dom.node_of_element scroller) in
  Dom.set_attribute editor "class" "cm-command-test";
  Dom.set_attribute editor "style"
    (if List.mem Cases.Narrow test.options then "width: 13ch; font-family: monospace"
     else "width: 400px; font-family: monospace");
  let binding =
    Browser.Editor_host.bind_retained ~root ~editor ~scroller ~content
      ~widgets:(widgets document) ()
  in
  let state = configure test.options (Cases.state test) in
  let view = Editor.create ~host:binding.host ~state () in
  binding.attach view;
  let cleanup () =
    Result.get_ok (Editor.destroy view);
    Dom.remove_child body (Dom.node_of_element editor)
  in
  let run () =
    List.iter (fun command -> ignore (Codemirror_ml_commands.Command_view.find command view)) commands;
    Cases.selection_string (Editor.state view)
  in
  match run () with
  | actual -> cleanup (); actual
  | exception error -> cleanup (); raise error

let run () =
  let errors =
    List.concat_map
      (fun (_, ({ suite; title; commands; assertions } : Cases.case)) ->
        List.filter_map
          (fun (test : Cases.assertion) ->
            let actual = run_assertion commands test in
            if test.after = actual then None
            else Some (Printf.sprintf "%s / %s\nexpected %S\nactual   %S"
                         suite title test.after actual))
          assertions)
      Cases.cases
  in
  if errors <> [] then failwith (String.concat "\n" errors);
  Printf.sprintf "Commands Chromium: %d upstream cases passed" (List.length Cases.cases)
