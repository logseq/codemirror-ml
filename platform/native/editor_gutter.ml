module View = Codemirror_ml_view
module State = Codemirror_ml_state
module Shared = View.Editor_gutter
module Editor = View.Editor_view
module Overlay = View.Overlay
module Gutter = View.Gutter

let active_highlighter = Gutter.active_line_highlighter ()

type column = { overlay : Overlay.t; offset : float; width : float }

let configurations state =
  let sources = State.Editor_state.facet state Shared.sources in
  let number_width () =
    let lines = State.Text.lines (State.Editor_state.doc state) in
    String.length (string_of_int (Gutter.max_line_number lines)) + 1
  in
  List.filter_map (function
      | Shared.Line_numbers -> Some (number_width (), Shared.line_number_config)
      | Shared.Text config -> Some (2, config)
      | _ -> None)
    sources

let sum_widths = List.fold_left (fun sum (width, _) -> sum + width) 0
let width_units state = sum_widths (configurations state)

let column view blocks classes index config =
  let viewport = Editor.viewport view in
  let options : Shared.marker Gutter.config =
    { markers = [];
      line_marker = (fun block _ -> Option.map (fun content -> Gutter.marker ~content ())
                        (config.Shared.marker view block));
      widget_marker = (fun _ _ -> None);
      render_empty_elements = false }
  in
  let contents =
    Gutter.rows options ~viewport_from:viewport.from ~padding_top:0.
      ~scale_y:1. ~line_classes:classes ~widget_classes:[] blocks
    |> List.map (fun ({ block; markers; _ } : Shared.marker Gutter.row) ->
        let children, attrs =
          match List.find_map (fun value -> (State.Range_value.payload value).Gutter.content)
                  markers with
          | None -> [], []
          | Some { text; title } ->
              [ Overlay.text text ], if title = "" then [] else [ ("title", title) ]
        in
        let on_click = Option.map (fun click () -> click view block) config.on_click in
        Overlay.element ~key:(string_of_int block.from)
          ~attrs:(("class", Gutter.row_class markers) :: attrs) ~anchor:block.from
          ?on_click "div" children)
  in
  Overlay.make ~key:("cm-ml-gutter:" ^ string_of_int index)
    (Overlay.Gutter `Before)
    (Overlay.element ~attrs:[ ("class", "cm-gutter " ^ config.class_name) ]
       "div" contents)

let columns view =
  let state = Editor.state view in
  match configurations state with
  | [] -> []
  | configs ->
      let doc = State.Editor_state.doc state in
      let blocks = Editor.viewport_line_blocks view in
      let classes =
        if State.Editor_state.facet state Shared.active_line then
          [ Gutter.active_lines active_highlighter
              ~line_start_at:(fun pos -> (State.Text.line_bounds_at doc pos).from)
              (State.Editor_state.selection state) ]
        else []
      in
      let total = float_of_int (sum_widths configs) in
      let offset = ref 0. in
      List.mapi (fun index (units, config) ->
          let width = float_of_int units /. total in
          let result = { overlay = column view blocks classes index config; offset = !offset; width } in
          offset := !offset +. width;
          result)
        configs
