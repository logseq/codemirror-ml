open Codemirror_ml_view
module State = Codemirror_ml_state
module Editor = State.Editor_state
module Range = State.Selection_range
module Selection = State.Editor_selection
module Text = State.Text
module Utf16 = State.Utf16

let measure name count run =
  for _ = 1 to min count 1_000 do
    run ()
  done;
  Gc.full_major ();
  let start = Unix.gettimeofday () in
  let before = Gc.allocated_bytes () in
  for _ = 1 to count do
    run ()
  done;
  let allocated = Gc.allocated_bytes () -. before in
  let seconds = Unix.gettimeofday () -. start in
  Printf.printf "%-30s %11.0f ops/s %10.1f B/op\n%!" name
    (float count /. seconds)
    (allocated /. float count)

let consume result = ignore (Sys.opaque_identity result)

let text length char =
  Domchange.of_code_units (Array.make length (Char.code char))

let diff size =
  let old_text = text size 'a' in
  let update = Array.make size (Char.code 'a') in
  let pos = size / 2 in
  update.(pos) <- Char.code 'b';
  let new_text = Domchange.of_code_units update in
  let region_start = 1_000_000 in
  let main = Range.cursor (pos + region_start) in
  let count = if size > 1_000 then 20_000 else 200_000 in
  measure (Printf.sprintf "find_diff %d units" size) count (fun () ->
      consume (Domchange.find_diff ~old_text ~new_text ~preferred_pos:pos Start));
  measure (Printf.sprintf "detect_edit %d units" size) count (fun () ->
      consume
        (Domchange.detect_edit ~region_start ~old_text ~new_text ~main
           ~type_over:false Start))

let composition number_of_ranges =
  let last_slice = ref 0 in
  let original = text 1 'a' in
  let document : Domchange.document =
    {
      length = 4_000_000;
      slice =
        (fun ~from_ ~to_ ->
          incr last_slice;
          if to_ - from_ <> 1 then failwith "Expected a one-unit document read";
          original);
      line_at = (fun _ -> { from_ = 0; to_ = 8 });
      line_separator = None;
    }
  in
  let ranges =
    Array.init number_of_ranges (fun index ->
        let pos = (index * 16) + 2 in
        Range.cursor pos)
  in
  let state =
    Input.reduce Input.initial
      (Begin_or_update
         {
           read_only = false;
           selection = Selection.single (Range.head ranges.(0));
           main_spans_line_blocks = false;
         })
    |> fst
  in
  let edit : Domchange.edit =
    {
      replaced = { from_ = 1; to_ = 2 };
      inserted = Text.of_lines [ text 1 'b' ];
    }
  in
  let plan () =
    Domchange.plan_edit state ~document ~read_only:false ~ranges ~main_index:0
      ~new_main:None ~composition_span_after:None ~atomic_boundary:None edit
  in
  (match plan () with
  | Change_by_range edits when Array.length edits = number_of_ranges -> ()
  | _ -> failwith "Expected composition fan-out");
  if !last_slice <> number_of_ranges then failwith "Unexpected document reads";
  measure (Printf.sprintf "plan_edit %d ranges" number_of_ranges) 50_000
    (fun () -> consume (plan ()))

let local_transaction size =
  let pos = size / 2 in
  let source =
    Editor.create
      ~doc:(State.Change_set.String (text size 'a'))
      ~selection:(Selection.single pos) ()
  in
  let new_text = Utf16.of_utf8 "aba" in
  measure (Printf.sprintf "DOM transaction / %d units" size) 10_000 (fun () ->
      let edit =
        Domchange.detect_state_edit source ~from:(pos - 1) ~to_:(pos + 2)
          ~new_text ~type_over:false Start
        |> Option.get
      in
      let _, tr =
        Domchange.apply_edit Input.initial ~state:source ~now_ms:0.
          ~new_main:None ~composition_span_after:None ~atomic_boundary:None edit
      in
      consume (State.Transaction.new_doc (Option.get tr)))

let composition_transaction number_of_ranges =
  let line = text 15 'a' in
  let doc = Text.of_lines (List.init number_of_ranges (fun _ -> line)) in
  let selection =
    Selection.create
      (List.init number_of_ranges (fun i -> Range.cursor ((i * 16) + 4)))
  in
  let state =
    Editor.create ~doc:(State.Change_set.Text doc) ~selection
      ~extensions:(State.Facet.of_ Editor.allow_multiple_selections true)
      ()
  in
  let input, _ =
    Input.begin_or_update Input.initial ~state ~main_spans_line_blocks:false
  in
  let edit : Domchange.edit =
    {
      replaced = { from_ = 4; to_ = 4 };
      inserted = Text.of_lines [ text 1 'b' ];
    }
  in
  measure (Printf.sprintf "IME transaction / %d ranges" number_of_ranges)
    (10_000 / number_of_ranges) (fun () ->
      let _, tr =
        Domchange.apply_edit input ~state ~now_ms:0.
          ~new_main:(Some (Range.cursor 5))
          ~composition_span_after:None ~atomic_boundary:None edit
      in
      consume (State.Transaction.new_doc (Option.get tr)))

let linewise_paste size =
  let copied =
    Editor.create ~doc:(State.Change_set.String (Utf16.of_utf8 "copy")) ()
  in
  let marker =
    match Clipboard.copy copied ~owns_selection:true Clipboard.Copy with
    | Copied { marker; _ } -> marker
    | Copy_unhandled -> failwith "Expected a linewise clipboard marker"
  in
  let doc = Text.of_lines [ text size 'a' ] in
  let state =
    Editor.create ~doc:(State.Change_set.Text doc)
      ~selection:(Selection.single (size / 2))
      ()
  in
  let payload = Utf16.of_utf8 "copy" in
  measure (Printf.sprintf "Linewise paste / %d units" size) 10_000 (fun () ->
      let tr = Clipboard.complete_paste state ~marker payload in
      consume (State.Transaction.new_doc tr))

let compile_map bindings =
  match Keymap.compile ~platform:Linux bindings with
  | Ok map -> map
  | Error (Prefix_conflict key) -> failwith key

let bindings size =
  List.init size (fun i ->
      let key = Keymap.key_of_name ("Key" ^ string_of_int i) in
      let shortcut = Keymap.shortcut (Keymap.stroke key) [] in
      if i mod 2 = 0 then Keymap.binding ~key:shortcut ~run:"handle" ()
      else Keymap.binding ~any:"pass" ())

let dispatch () =
  let key = Keymap.key_of_name "k" and chord_end = Keymap.key_of_name "x" in
  let stroke = Keymap.stroke key in
  let short =
    compile_map
      [ Keymap.binding ~key:(Keymap.shortcut stroke []) ~run:"handle" () ]
  in
  let long =
    let rest = List.init 63 (fun _ -> stroke) @ [ Keymap.stroke chord_end ] in
    compile_map
      [ Keymap.binding ~key:(Keymap.shortcut stroke rest) ~run:"handle" () ]
  in
  let editor = Keymap.create_editor_id ()
  and context = Keymap.create_context () in
  let event key : Keymap.event =
    {
      key;
      modifiers = Keymap.no_modifiers;
      base_key = None;
      shifted_key = None;
      is_modifier = false;
    }
  in
  let on_k = event key and on_x = event chord_end in
  let run _ _ = Keymap.Handled in
  let press map event =
    Keymap.dispatch map context ~now_ms:0. ~editor event ~run
  in
  measure "dispatch single key" 250_000 (fun () -> consume (press short on_k));
  measure "dispatch 65-stroke chord" 8_000 (fun () ->
      for _ = 1 to 64 do
        consume (press long on_k)
      done;
      consume (press long on_x))

let () =
  List.iter diff [ 64; 4_096 ];
  List.iter composition [ 4; 32 ];
  List.iter local_transaction [ 4_096; 4_000_000 ];
  List.iter composition_transaction [ 4; 32; 256 ];
  List.iter linewise_paste [ 4_096; 4_000_000 ];
  List.iter
    (fun size ->
      let bindings = bindings size in
      measure (Printf.sprintf "compile %d bindings" size) 1_000 (fun () ->
          consume (compile_map bindings)))
    [ 256; 512 ];
  dispatch ()
