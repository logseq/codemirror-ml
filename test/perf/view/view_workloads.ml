module Decoration = Codemirror_ml_view.Decoration
module Heightmap = Codemirror_ml_view.Heightmap

type batch = Batch : (unit -> 'a) * 'a ref -> batch

let batch operation = Batch (operation, ref (operation ()))

let run (Batch (operation, last)) iterations =
  (* Keep one result observable across calls on both runtimes. *)
  for _ = 1 to iterations do
    last := Sys.opaque_identity (operation ())
  done

let warmup_iterations iterations = min 1_000 (max 1 (iterations / 10))

module Document_source = struct
  type t = { lines : int; inserted_at : int }

  let columns = 80
  let stride = columns + 1
  let start index = index * stride

  let length doc =
    start doc.lines - 1 + Bool.to_int (doc.inserted_at < doc.lines)

  let line doc number : Heightmap.Document.line =
    let index = number - 1 in
    let from = start index + Bool.to_int (index > doc.inserted_at) in
    {
      from;
      to_ = from + columns + Bool.to_int (index = doc.inserted_at);
      number;
    }

  let line_at doc pos =
    (* Normalize the extended line's newline and all subsequent positions. *)
    let original = pos - Bool.to_int (pos > start doc.inserted_at + columns) in
    line doc ((original / stride) + 1)
end

let document lines inserted_at =
  Heightmap.Document.of_source (module Document_source) { lines; inserted_at }

let baseline : Heightmap.measurement = { height = 15.; space_before = 0. }
let visible = List.init 16 (fun _ -> { baseline with height = 18. })
let window_line lines = (lines * 3 / 4) + 16

let heightmap ~materialized lines =
  let doc = document lines lines in
  let oracle = Heightmap.oracle doc in
  let initial = Heightmap.create ~oracle ~decorations:[] in
  let map =
    if materialized then
      fst
        (Heightmap.measure initial ~oracle ~from:0
           (List.init lines (fun _ -> baseline)))
    else
      let anchor = [ baseline ] in
      let rec seed map index =
        if index >= lines then map
        else
          let from = Document_source.start index in
          let map, _ = Heightmap.measure map ~oracle ~from anchor in
          seed map (index + 1_024)
      in
      seed initial 512
  in
  (doc, oracle, map)

let apply ~materialized lines =
  let old_doc, _, map = heightmap ~materialized lines in
  let index = window_line lines in
  let oracle = Heightmap.oracle (document lines index) in
  let pos = Document_source.start index + (Document_source.columns / 2) in
  let change : Heightmap.changed_range =
    { from_a = pos; to_a = pos; from_b = pos; to_b = pos + 1 }
  in
  let changes = [ change ] in
  batch (fun () ->
      Heightmap.apply_changes map ~old_doc ~oracle ~decorations:[] changes)

let measure ~materialized lines =
  let _, oracle, map = heightmap ~materialized lines in
  let from = Document_source.start (window_line lines) in
  batch (fun () -> Heightmap.measure map ~oracle ~from visible)

let block_at lines =
  let _, oracle, map = heightmap ~materialized:true lines in
  let y = (float (window_line lines) +. 0.5) *. baseline.height in
  batch (fun () -> Heightmap.block_at map ~oracle y)

let dense_overlap count =
  let mark = Decoration.mark () in
  let input =
    List.init count (fun i ->
        Decoration.range mark ~from:(count - 1 - i) ~to_:count)
  in
  batch (fun () -> Decoration.set input)

let widget_stride = 8
let viewport_points = 16

let widget_points count first =
  let widget = Decoration.widget (Decoration.Widget.create ()) in
  List.init count (fun i ->
      let pos = first + (i * widget_stride) in
      Decoration.range widget ~from:pos ~to_:pos)

let sweep input ~from =
  let sets = [ Decoration.set input ] in
  let to_ = from + (viewport_points * widget_stride) in
  let events = ref 0 in
  let span ~from:_ ~to_:_ = incr events in
  let point ~from:_ ~to_:_ _ = incr events in
  batch (fun () ->
      events := 0;
      Decoration.iter_height_spans sets ~from ~to_ ~span ~point;
      !events)

let point_sweep count =
  let from = (count * 3 / 4 * widget_stride) + 1 in
  sweep (widget_points count 0) ~from

let multilayer_sweep layers =
  let bands_per_side = 8 and band_stride = 4_096 in
  let viewport_start = bands_per_side * band_stride in
  let replacement = Decoration.replace ~inclusive:true () in
  let far_ranges =
    List.init
      (2 * bands_per_side * layers)
      (fun i ->
        let band = i / layers in
        (* Reserve the middle band for the visible widgets. *)
        let slot = band + Bool.to_int (band >= bands_per_side) in
        let start = slot * band_stride in
        Decoration.range replacement
          ~from:(start + (i mod layers))
          ~to_:(start + 512))
  in
  let widgets =
    widget_points viewport_points (viewport_start + widget_stride)
  in
  sweep (widgets @ far_ranges) ~from:(viewport_start + 1)

let document_scales iterations =
  [| (16_384, iterations); (65_536, iterations); (262_144, iterations) |]

let cases =
  [|
    ("apply_sparse", document_scales 30_000, apply ~materialized:false);
    ("apply_materialized", document_scales 30_000, apply ~materialized:true);
    ("measure_sparse", document_scales 20_000, measure ~materialized:false);
    ("measure_materialized", document_scales 20_000, measure ~materialized:true);
    ("block_at_materialized", document_scales 100_000, block_at);
    ( "decoration_dense_overlap",
      [| (256, 300); (1_024, 30); (4_096, 3) |],
      dense_overlap );
    ( "decoration_point_sweep",
      [| (16_384, 30_000); (131_072, 30_000); (1_048_576, 30_000) |],
      point_sweep );
    ( "decoration_multilayer_sweep",
      [| (16, 3_000); (64, 3_000); (256, 3_000) |],
      multilayer_sweep );
  |]

let catalog = Array.map (fun (name, scales, _) -> (name, scales)) cases

let prepare name size =
  match Array.find_opt (fun (label, _, _) -> label = name) cases with
  | Some (_, _, setup) -> setup size
  | None -> invalid_arg "Unknown view workload"
