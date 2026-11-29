module Browser = Codemirror_ml_melange
module Mount = Codemirror_merge_melange
module Dom = Browser.Dom
module State = Codemirror_ml_state
module View = Codemirror_ml_view
module Editor = View.Editor_view
module Merge = Codemirror_merge
module Split = Merge.Merge_view
module Unified = Merge.Unified

external query : Dom.element -> string -> Dom.element option = "querySelector"
[@@mel.send] [@@mel.return null_to_opt]

external query_all : Dom.element -> string -> Dom.node_list = "querySelectorAll"
[@@mel.send]

external content : Dom.element -> Js.String.t = "textContent" [@@mel.get]

external attr : Dom.element -> string -> Js.String.t option = "getAttribute"
[@@mel.send] [@@mel.return null_to_opt]

let shadow : Dom.element -> Dom.shadow_root =
  [%mel.raw {|host => host.attachShadow({mode: "open"})|}]

let mouse : string -> Dom.element -> bool =
  [%mel.raw
    {|(name, element) => element.dispatchEvent(new MouseEvent(name, {
        bubbles: true, cancelable: true, buttons: 1 }))|}]

let mouse_down = mouse "mousedown"

let frame : unit -> unit Js.Promise.t =
  [%mel.raw
    {|() => new Promise(resolve => requestAnimationFrame(() => resolve()))|}]

let rec frames = function
  | 0 -> Js.Promise.resolve ()
  | count -> frame () |> Js.Promise.then_ (fun () -> frames (count - 1))

let check label ok = if not ok then failwith label
let need label = function Some value -> value | None -> failwith label
let find root selector = need selector (query root selector)
let utf16 = State.Utf16.of_utf8
let insert value = State.Change_set.String (utf16 value)

let string element =
  content element |> Browser.Utf16.of_js_string |> Browser.Utf16.to_code_units
  |> State.Utf16.of_code_units |> State.Utf16.to_utf8

let doc view =
  State.Editor_state.slice_doc (Editor.state view) () |> State.Utf16.to_utf8

let node = Dom.node_of_element
let is_same a b = Dom.same_node (node a) (node b)

let find_text root selector text =
  let matches = query_all root selector in
  let rec find index =
    match Option.bind (Dom.node_list_get matches index) Dom.as_element with
    | None -> failwith ("Missing " ^ selector ^ " with text " ^ text)
    | Some elt when string elt = text -> elt
    | Some _ -> find (index + 1)
  in
  find 0

let line_top element = Browser.Geometry.(top (element_box element))

let insert_start view text =
  let changes =
    State.Change_set.Edit { from = 0; to_ = None; insert = Some (insert text) }
  in
  Result.get_ok
    (Editor.dispatch_specs view [ State.Transaction.spec ~changes () ])

let unified document parent =
  let prefix =
    List.init 8 (fun i -> string_of_int i ^ String.make 256 'p' ^ "\n")
    |> String.concat ""
  in
  let tail = "\nkept one\nkept two\nkept end" in
  let edited = prefix ^ "new version" ^ tail in
  let original = prefix ^ "old version" ^ tail ^ "\nold eof" in
  let shadow_host = Dom.create_element document "div" in
  Dom.append_child parent (node shadow_host);
  let root = shadow shadow_host in
  let phrases =
    State.Facet.of_ State.Editor_state.phrases [ ("Accept", "Réviser") ]
  in
  let merge = Unified.unified_merge_view ~original:(insert original) () in
  let state =
    State.Editor_state.create ~doc:(insert edited)
      ~extensions:(State.Extension.group [ phrases; merge ])
      ()
  in
  let mounted =
    Mount.mount_editor ~parent:(Dom.node_of_shadow_root root) ~state ()
  in
  let element = Mount.editor_dom mounted and view = Mount.editor_view mounted in
  frames 5
  |> Js.Promise.then_ (fun () ->
      check "unified editor mounts in the inferred shadow root"
        (Dom.same_node
           (need "shadow parent" (Dom.parent (node element)))
           (Dom.node_of_shadow_root root));
      let old = find_text element ".cm-deletedLine del" "old version" in
      ignore (find_text element ".cm-deletedLine del" "old eof");
      check "initial gutter includes the changed and EOF widget rows"
        (Dom.node_list_length (query_all element ".cm-deletedLineGutter") = 2
        && Option.is_some (query element ".cm-changedLineGutter"));
      check "default unified controls use state phrases"
        (string (find element "button[name=accept]") = "Réviser");
      insert_start view "😀";
      frames 5
      |> Js.Promise.then_ (fun () ->
          let mapped = find_text element ".cm-deletedLine del" "old version" in
          check "pure UTF-16 shift retains the old deletion widget"
            (is_same old mapped);
          let widget =
            let parent = need "deleted line" (Dom.parent (node mapped)) in
            let chunk = need "deleted chunk" (Dom.parent parent) in
            need "retained deleted chunk" (Dom.as_element chunk)
          in
          check "reject cancels the widget mouse event"
            (not (mouse_down (find widget "button[name=reject]")));
          check "reject targets the current chunk position"
            (doc view = "😀" ^ prefix ^ "old version" ^ tail);
          frames 4))
  |> Js.Promise.then_ (fun () ->
      let accepts = query_all element "button[name=accept]" in
      let eof =
        Option.bind
          (Dom.node_list_get accepts (Dom.node_list_length accepts - 1))
          Dom.as_element
        |> need "EOF accept control"
      in
      check "accept cancels the widget mouse event" (not (mouse_down eof));
      let original =
        Unified.get_original_doc (Editor.state view)
        |> State.Text.to_string |> State.Utf16.to_utf8
      in
      check "accept removes the EOF difference from the original"
        (original = prefix ^ "old version" ^ tail);
      Result.get_ok (Mount.destroy_editor mounted);
      check "unified destroy detaches its outer DOM"
        (Dom.parent (node element) = None);
      Dom.remove_child parent (node shadow_host);
      Js.Promise.resolve ())

let split document parent =
  let common =
    List.init 240 (fun index -> "\nshared " ^ string_of_int index)
    |> String.concat ""
  in
  let a_text = "head\nA1\nA2\nfirst shared" ^ common ^ "\nlast a" in
  let b_text = "head\nB1\nfirst shared" ^ common ^ "\nlast b" in
  let phrases =
    State.Facet.of_ State.Editor_state.phrases
      [ ("Revert this chunk", "Copier cette modification") ]
  in
  let config = Split.config ~revert_controls:Split.A_to_b () in
  let a : Split.editor_config =
    { doc = Some (insert a_text); selection = None; extensions = phrases }
  and b : Split.editor_config =
    {
      doc = Some (insert b_text);
      selection = None;
      extensions = State.Extension.empty;
    }
  in
  let mounted =
    Mount.mount_split ~root:(Dom.Document document) ~parent ~config ~a ~b ()
  in
  let element = Mount.split_dom mounted and merge = Mount.merge_view mounted in
  let pane_a = find element ".cm-merge-a"
  and pane_b = find element ".cm-merge-b" in
  let custom_pos = ref None in
  let render_control () =
    Merge.Merge_widget.element "button"
      [
        Merge.Merge_widget.element "span"
          ~attributes:[ ("class", "custom-control") ]
          ~on_mouse_down:(fun view ~pos ->
            if view == Split.a merge then custom_pos := Some pos;
            false)
          [ Text (utf16 "Copy") ];
      ]
  in
  Dom.set_attribute element "style"
    "height: 120px; width: 650px; transform: scaleY(1.25); transform-origin: \
     top";
  frames 8
  |> Js.Promise.then_ (fun () ->
      let top pane = line_top (find_text pane ".cm-line" "first shared") in
      check "unequal changed lines align the following common line"
        (abs_float (top pane_a -. top pane_b) < 1.);
      let first = find element ".cm-merge-revert [data-chunk='0']" in
      check "default split control carries the translated label"
        (attr first "aria-label" = Some "Copier cette modification");
      check "offscreen final split control is virtualized"
        (query element ".cm-merge-revert [data-chunk='1']" = None);
      Split.reconfigure ~orientation:Split.B_a ~gutter:false
        ~render_revert_control:(Some render_control) merge;
      frames 4)
  |> Js.Promise.then_ (fun () ->
      check "orientation moves the same panes around the control column"
        (is_same pane_b
           (find element ".cm-mergeViewEditor:first-child > .cm-merge-b")
        && is_same pane_a
             (find element ".cm-mergeViewEditor:last-child > .cm-merge-a"));
      check "gutter reconfiguration removes the merge gutter"
        (query element ".cm-changeGutter" = None);
      Dom.set_scroll_top element 10_000.;
      frames 8)
  |> Js.Promise.then_ (fun () ->
      check "both editors measure the shared outer scroll"
        (Dom.scroll_top element > 100.
        && (Editor.viewport (Split.a merge)).from > 0
        && (Editor.viewport (Split.b merge)).from > 0);
      let last =
        find element ".cm-merge-revert [data-chunk='1'] .custom-control"
      in
      let from =
        fst (Merge.Merge_state.bounds A (List.nth (Split.chunks merge) 1))
      in
      check "visible split control cancels its delegated mouse event"
        (not (mouse_down last));
      check "custom split nodes receive the current logical A position"
        (!custom_pos = Some from);
      check "split revert dispatches the source text into the correct side"
        (doc (Split.a merge) = a_text
        && doc (Split.b merge) = "head\nB1\nfirst shared" ^ common ^ "\nlast a"
        );
      Split.reconfigure ~revert_controls:None merge;
      check "disabling revert controls removes the column"
        (query element ".cm-merge-revert" = None);
      custom_pos := None;
      check "detached custom controls release their own actions"
        (mouse_down last && !custom_pos = None);
      Split.reconfigure
        ~collapse_unchanged:
          (Some (Merge.Merge_deco.collapse_config ~margin:1 ()))
        merge;
      Dom.set_scroll_top element 0.;
      frames 5
      |> Js.Promise.then_ (fun () ->
          let collapse = find pane_a ".cm-collapsedLines" in
          ignore (find pane_b ".cm-collapsedLines");
          check "collapsed-region widget handles its click"
            (not (mouse "click" collapse));
          frames 5
          |> Js.Promise.then_ (fun () ->
              check "one click reveals unchanged text in both panes"
                (query pane_a ".cm-collapsedLines" = None
                && query pane_b ".cm-collapsedLines" = None);
              Mount.destroy_split mounted;
              check "split destroy removes its shell and both editors"
                (Dom.parent (node element) = None
                && Editor.destroyed (Split.a merge)
                && Editor.destroyed (Split.b merge));
              Js.Promise.resolve ())))

let run () =
  let document = need "document" (Dom.global_document ()) in
  let parent = node (need "body" (Dom.body document)) in
  split document parent |> Js.Promise.then_ (fun () -> unified document parent)
