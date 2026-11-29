module State = Codemirror_ml_state
module View = Codemirror_ml_view
module Doc_view = View.Doc_view
module Decoration = View.Decoration
module Tile = View.Tile

let updates = 120
let row = "let update = render text view\n"
let width = String.length row
let lines = 20_000
let windows = [ (0, width * 300); (width * 10_000, width * 10_300) ]

let prepare mode =
  let incremental =
    match mode with
    | "incremental" -> true
    | "full" -> false
    | _ -> invalid_arg "expected incremental or full"
  in
  let next = ref 0 in
  let fresh _ =
    incr next;
    !next
  in
  let host : int Doc_view.host =
    {
      key = Fun.id;
      create_node = fresh;
      update_node = (fun _ _ -> ());
      set_children = (fun _ _ -> ());
      mount_widget = (fun ~block:_ widget -> fresh widget);
      update_widget = (fun _ ~previous:_ _ -> false);
      destroy_widget = (fun _ _ -> ());
    }
  in
  let view = Doc_view.create host ~root:0 in
  let buffer = Buffer.create (lines * width) in
  for _ = 1 to lines do
    Buffer.add_string buffer row
  done;
  let doc =
    State.Text.of_string (State.Utf16.of_utf8 (Buffer.contents buffer))
  in
  let change from value =
    State.Change_set.of_spec ~length:(State.Text.length doc)
      (Edit
         {
           from;
           to_ = Some (from + 1);
           insert = Some (String (State.Utf16.of_utf8 value));
         })
  in
  let edit_at = (width * 150) + 12 in
  let forward = change edit_at "Z" and backward = change edit_at "r" in
  let edited = State.Change_set.apply forward doc in
  let syntax =
    let keyword = Decoration.mark ~class_name:"keyword" () in
    let value = Decoration.mark ~class_name:"value" () in
    let marks = ref [] in
    for i = lines - 1 downto 0 do
      let from = i * width in
      marks :=
        Decoration.range keyword ~from ~to_:(from + 3)
        :: Decoration.range value ~from:(from + 4) ~to_:(from + 10)
        :: !marks
    done;
    Decoration.set !marks
  in
  let cursor =
    let mark = Decoration.mark ~class_name:"selection" () in
    fun pos -> Decoration.set [ Decoration.range mark ~from:pos ~to_:(pos + 2) ]
  in
  let a = [ syntax; cursor edit_at ] and b = [ syntax; cursor (edit_at + 3) ] in
  let wrapper = Tile.Block_wrapper.create ~tag_name:"section" () in
  let block_wrappers =
    [
      Tile.Block_wrapper.set
        [
          Tile.Block_wrapper.range wrapper ~from:(width * 10_150)
            ~to_:((width * 10_160) - 1)
            ();
        ];
    ]
  in
  let update ?changes doc decorations =
    Doc_view.update view ?changes ~doc ~ranges:windows ~decorations
      ~block_wrappers ()
  in
  update doc a;
  let changes change =
    if incremental then Some (State.Change_set.desc change) else None
  in
  let forward = changes forward and backward = changes backward in
  fun () ->
    for n = 1 to updates - 1 do
      if n mod 2 = 1 then update ?changes:forward edited b
      else update ?changes:backward doc a
    done;
    let before = Doc_view.tiles view in
    update ?changes:backward doc a;
    List.fold_left2
      (fun retained a b -> if a == b then retained + 1 else retained)
      0 before (Doc_view.tiles view)
