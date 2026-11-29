(* Based on CodeMirror View's gutter.ts, MIT licensed. *)
open Codemirror_ml_state

type 'payload marker = { element_class : string; content : 'payload option }
type 'payload value = 'payload marker Range_value.t

let marker ?kind ?(element_class = "") ?content () =
  Range_value.create ?kind ~start_side:(-1) ~end_side:(-1)
    ~map_mode:Track_before ~point:true { element_class; content }

let at from value = Range.create ~from value

type 'payload config = {
  markers : 'payload marker Range_set.t list;
  line_marker :
    Heightmap.block_info -> 'payload value list -> 'payload value option;
  widget_marker :
    Decoration.Widget.t -> Heightmap.block_info -> 'payload value option;
  render_empty_elements : bool;
}

type 'payload row = {
  block : Heightmap.block_info;
  height : float;
  above : float;
  markers : 'payload value list;
}

let markers_at cursor pos =
  (match Range_set.Cursor.current cursor with
  | Some range when range.to_ < pos -> Range_set.Cursor.goto cursor pos
  | _ -> ());
  let rec advance result =
    match Range_set.Cursor.current cursor with
    | Some range when range.from <= pos ->
        Range_set.Cursor.next cursor;
        advance (if range.from = pos then range.value :: result else result)
    | _ -> List.rev result
  in
  advance []

let widget_of (block : Heightmap.block_info) =
  match block.content with
  | Widget_before widget | Widget_after widget | Widget_range widget -> widget
  | Text _ | Composite _ -> None

let rows (config : 'payload config) ~viewport_from ~padding_top ~scale_y
    ~line_classes ~widget_classes blocks =
  let local = Range_set.iter_sets ~from:viewport_from config.markers in
  let shared = Range_set.iter_sets ~from:viewport_from line_classes in
  let result = ref [] and last_bottom = ref (-.padding_top) in
  let add (block : Heightmap.block_info) markers =
    let above = (block.top -. !last_bottom) /. scale_y in
    let height = block.height /. scale_y in
    result := { block; height; above; markers } :: !result;
    last_bottom := Heightmap.block_bottom block
  in
  let line (block : Heightmap.block_info) =
    let local = markers_at local block.from in
    let shared = markers_at shared block.from in
    let markers = local @ shared in
    let markers =
      match config.line_marker block markers with
      | None -> markers
      | Some marker -> marker :: markers
    in
    if config.render_empty_elements || markers <> [] then add block markers
  in
  let widget block =
    Option.iter
      (fun widget ->
        let main = config.widget_marker widget block in
        let markers =
          List.filter_map (fun provider -> provider widget block) widget_classes
        in
        let markers =
          match main with None -> markers | Some marker -> marker :: markers
        in
        if markers <> [] then add block markers)
      (widget_of block)
  in
  let rec composite seen_text = function
    | [] -> ()
    | (block : Heightmap.block_info) :: rest -> (
        match block.content with
        | Text _ when not seen_text ->
            line block;
            composite true rest
        | _ ->
            widget block;
            composite seen_text rest)
  in
  List.iter
    (fun (block : Heightmap.block_info) ->
      match block.content with
      | Text _ -> line block
      | Composite parts -> composite false parts
      | _ -> widget block)
    blocks;
  List.rev !result

let row_class markers =
  let classes =
    List.filter_map
      (fun value ->
        let name = (Range_value.payload value).element_class in
        if name = "" then None else Some name)
      markers
  in
  String.concat " " ("cm-gutterElement" :: classes)

type 'payload active_line_highlighter = 'payload value

let active_line_highlighter () = marker ~element_class:"cm-activeLineGutter" ()

let active_lines marker ~line_start_at selection =
  let rec collect result last = function
    | [] -> Range_set.of_ranges (List.rev result)
    | range :: rest ->
        let pos = line_start_at (Selection_range.head range) in
        if pos > last then collect (at pos marker :: result) pos rest
        else collect result last rest
  in
  collect [] (-1) (Editor_selection.ranges selection)

let line_number ~line_number_at ~format (block : Heightmap.block_info) markers =
  let has_content value = Option.is_some (Range_value.payload value).content in
  if List.exists has_content markers then None
  else Some (format (line_number_at block.from))

let max_line_number lines =
  let rec loop last =
    if last >= lines then last
    else if last > (max_int - 9) / 10 then max_int
    else loop ((last * 10) + 9)
  in
  loop 9

let covered_margins ~active ~fixed ~direction
    ~before:(owner, (before : Scroll_layout.rect))
    ~(after : Scroll_layout.rect option) =
  if (not active) || not fixed then None
  else
    let left, right =
      match direction with
      | Scroll_layout.Ltr ->
          ( Some before.right,
            Option.map (fun (rect : Scroll_layout.rect) -> rect.left) after )
      | Rtl ->
          ( Option.map (fun (rect : Scroll_layout.rect) -> rect.right) after,
            Some before.left )
    in
    Some { Scroll_layout.owner; left; right; top = None; bottom = None }

let detach_for_sync ~(before : Layer.interval) ~(after : Layer.interval) =
  let overlap = min before.to_ after.to_ - max before.from after.from in
  float_of_int overlap < float_of_int (after.to_ - after.from) *. 0.8

let event_height ~document_top ~(row_bounds : Scroll_layout.rect option)
    ~client_y =
  let y =
    match row_bounds with
    | None -> client_y
    | Some rect -> (rect.top +. rect.bottom) /. 2.
  in
  y -. document_top
