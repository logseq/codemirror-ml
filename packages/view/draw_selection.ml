(* Based on CodeMirror View's draw-selection.ts, MIT licensed. *)
open Codemirror_ml_state

type config = {
  cursor_blink_rate : int;
  draw_range_cursor : bool;
  ios_selection_handles : bool;
}

type options = {
  blink_rate : int option;
  range_cursor : bool option;
  selection_handles : bool option;
}

let combine_options combine left right =
  match (left, right) with
  | None, value | value, None -> value
  | Some left, Some right -> Some (combine left right)

let combine choices =
  let result =
    List.fold_left
      (fun current choice ->
        {
          blink_rate = combine_options min current.blink_rate choice.blink_rate;
          range_cursor =
            combine_options ( || ) current.range_cursor choice.range_cursor;
          selection_handles =
            combine_options
              (fun left right ->
                if left = right then left
                else
                  invalid_arg
                    "Draw_selection: conflicting ios_selection_handles")
              current.selection_handles choice.selection_handles;
        })
      { blink_rate = None; range_cursor = None; selection_handles = None }
      choices
  in
  {
    cursor_blink_rate = Option.value result.blink_rate ~default:1200;
    draw_range_cursor = Option.value result.range_cursor ~default:true;
    ios_selection_handles = Option.value result.selection_handles ~default:true;
  }

let config_facet = Facet.define ~combine ()
let enabled_facet = Facet.define ~combine:(List.exists Fun.id) ()
let enable = Facet.of_ enabled_facet true
let cursor_order = Layer.order_key ()
let background_order = Layer.order_key ()
let cursor_registration = Layer.register_order cursor_order
let background_registration = Layer.register_order background_order

let extension ?cursor_blink_rate ?draw_range_cursor ?ios_selection_handles () =
  Extension.group
    [
      Facet.of_ config_facet
        {
          blink_rate = cursor_blink_rate;
          range_cursor = draw_range_cursor;
          selection_handles = ios_selection_handles;
        };
      enable;
      cursor_registration;
      background_registration;
    ]

let config state = Editor_state.facet state config_facet
let enabled state = Editor_state.facet state enabled_facet

type blink = Initial | Blink | Blink_again

let next_blink ~selection_transaction current =
  if selection_transaction then
    match current with Blink -> Blink_again | Initial | Blink_again -> Blink
  else current

let cursor_changed ~doc_changed ~selection_set ~config_changed =
  doc_changed || selection_set || config_changed

let selection_changed ~doc_changed ~selection_set ~viewport_changed
    ~config_changed =
  cursor_changed ~doc_changed ~selection_set ~config_changed || viewport_changed

let cursors ~ios config geometry selection =
  let main = Editor_selection.main_index selection in
  let rec collect index result = function
    | [] -> List.rev result
    | range :: rest ->
        let primary = index = main in
        let empty = Selection_range.is_empty range in
        let result =
          if
            empty
            || config.draw_range_cursor
               && not (primary && ios && config.ios_selection_handles)
          then
            let class_name =
              if primary then "cm-cursor cm-cursor-primary"
              else "cm-cursor cm-cursor-secondary"
            in
            let cursor =
              if empty then range
              else
                Selection_range.cursor
                  ~assoc:(Selection_range.assoc range)
                  (Selection_range.head range)
            in
            List.rev_append
              (Layer.rectangles_for_range geometry ~class_name cursor)
              result
          else result
        in
        collect (index + 1) result rest
  in
  collect 0 [] (Editor_selection.ranges selection)

let backgrounds ~ios config geometry selection =
  let main = Editor_selection.main selection in
  let main_index = Editor_selection.main_index selection in
  let rec collect index result = function
    | [] -> result
    | range :: rest ->
        let result =
          if
            (not (Selection_range.is_empty range))
            && ((not ios) || index <> main_index)
          then
            List.rev_append
              (Layer.rectangles_for_range geometry
                 ~class_name:"cm-selectionBackground" range)
              result
          else result
        in
        collect (index + 1) result rest
  in
  let result = collect 0 [] (Editor_selection.ranges selection) in
  let handle class_name pos =
    Layer.rectangles_for_range geometry ~class_name
      (Selection_range.cursor ~assoc:1 pos)
  in
  if ios && config.ios_selection_handles && not (Selection_range.is_empty main)
  then
    let start =
      handle "cm-selectionHandle cm-selectionHandle-start"
        (Selection_range.from main)
    in
    let stop =
      handle "cm-selectionHandle cm-selectionHandle-end"
        (Selection_range.to_ main)
    in
    List.rev_append result (start @ stop)
  else List.rev result
