module State = Codemirror_ml_state
module View = Codemirror_ml_view
module Doc_view = View.Doc_view
module Tile = View.Tile
module Decoration = View.Decoration

module Widget =
  Decoration.Widget.Make
    (struct
      type t = string

      let equal a b =
        String.equal (String.uppercase_ascii a) (String.uppercase_ascii b)
    end)
    ()

let check message condition = if not condition then failwith message

let create () =
  let next = ref 0 and events = ref [] in
  let fresh () =
    incr next;
    !next
  in
  let payload widget = Option.get (Widget.content widget) in
  let record name widget = events := (name, payload widget) :: !events in
  let host : int Doc_view.host =
    {
      key = Fun.id;
      create_node = (fun _ -> fresh ());
      update_node = (fun _ _ -> ());
      set_children = (fun _ _ -> ());
      mount_widget =
        (fun ~block:_ widget ->
          record "mount" widget;
          fresh ());
      update_widget =
        (fun _ ~previous:_ widget ->
          record "update" widget;
          true);
      destroy_widget = (fun _ widget -> record "destroy" widget);
    }
  in
  (Doc_view.create host ~root:0, events)

let rec equivalent a b =
  Tile.from a = Tile.from b
  && Tile.to_ a = Tile.to_ b
  && Tile.break_after a = Tile.break_after b
  && Tile.Internal.content_equal (Tile.content a) (Tile.content b)
  && List.equal equivalent (Tile.children a) (Tile.children b)

let compare_render view ~doc ~ranges ~decorations ~block_wrappers =
  let fresh, _ = create () in
  Doc_view.update fresh ~doc ~ranges ~decorations ~block_wrappers ();
  check "decorated splice matches complete reconstruction"
    (List.equal equivalent (Doc_view.tiles view) (Doc_view.tiles fresh));
  let equal_target (a : int Doc_view.target) (b : int Doc_view.target) =
    a.offset = b.offset && equivalent a.tile b.tile
  in
  for pos = 0 to State.Text.length doc do
    List.iter
      (fun side ->
        check "retained index matches a new index for every point and affinity"
          (Option.equal equal_target
             (Doc_view.resolve view ~pos ~side)
             (Doc_view.resolve fresh ~pos ~side)))
      [ -2; -1; 1; 2 ]
  done;
  Doc_view.destroy fresh

let edit from to_ value : State.Change_set.spec =
  Edit
    { from; to_ = Some to_; insert = Some (String (State.Utf16.of_utf8 value)) }

let retained_windows () =
  let view, events = create () in
  let doc =
    State.Text.of_string
      (State.Utf16.of_utf8 "aa\nbb\ncc\ndd\nee\nff\ngg\nhh\nii\njj")
  in
  let ranges = [ (0, 11); (18, 29) ] in
  let mark =
    Decoration.range (Decoration.mark ~class_name:"token" ()) ~from:0 ~to_:29
  in
  let point widget pos =
    Decoration.range (Decoration.widget widget) ~from:pos ~to_:pos
  in
  let stable = Widget.create "stable" in
  let mark = Decoration.set [ mark ] in
  let decorations ?(stable = stable) widget =
    [ mark; Decoration.set [ point stable 6; point widget 10 ] ]
  in
  let wrapper = Tile.Block_wrapper.create ~tag_name:"section" () in
  let block_wrappers =
    [
      Tile.Block_wrapper.set
        [ Tile.Block_wrapper.range wrapper ~from:21 ~to_:26 () ];
    ]
  in
  Doc_view.update view ~doc ~ranges
    ~decorations:(decorations (Widget.create "old"))
    ~block_wrappers ();
  let block pos =
    (Option.get (Doc_view.resolve_block view ~pos ~side:1)).tile
  in
  let leaf pos = (Option.get (Doc_view.resolve view ~pos ~side:1)).tile in
  let prefix = block 0 and middle = leaf 7 and second_window = block 22 in
  let change =
    State.Change_set.of_spec ~length:(State.Text.length doc) (edit 4 5 "X")
  in
  let doc = State.Change_set.apply change doc in
  let current = Widget.create "new" in
  let updated = decorations current in
  Doc_view.update view
    ~changes:(State.Change_set.desc change)
    ~doc ~ranges ~decorations:updated ~block_wrappers ();
  compare_render view ~doc ~ranges ~decorations:updated ~block_wrappers;
  check "untouched prefix shares its tile" (block 0 == prefix);
  check "untouched decorated line shares its text tile" (leaf 7 == middle);
  check "untouched wrapped window shares its block" (block 22 == second_window);
  check "shared leaf remains indexed by handle"
    (match Doc_view.find_handle view (Tile.handle middle) with
    | Some tile -> tile == middle
    | None -> false);
  check "widget lifecycles survive the splice"
    (List.rev !events
    = [ ("mount", "stable"); ("mount", "old"); ("update", "new") ]);
  let changed = decorations ~stable:(Widget.create "STABLE") current in
  let shifted =
    State.Change_set.of_spec ~length:(State.Text.length doc)
      (Specs [ edit 7 7 "!"; edit 13 14 "" ])
  in
  let diff = State.Change_set.desc shifted in
  let doc = State.Change_set.apply shifted doc in
  let decorations = List.map (fun s -> Decoration.map s diff) changed in
  Doc_view.update view ~changes:diff ~doc ~ranges ~decorations ~block_wrappers
    ();
  compare_render view ~doc ~ranges ~decorations ~block_wrappers;
  check "balanced changes restore the following window's unchanged offsets"
    (block 22 == second_window);
  Doc_view.destroy view;
  check "destruction observes the current widget exactly once"
    (List.rev !events
    = [
        ("mount", "stable");
        ("mount", "old");
        ("update", "new");
        ("destroy", "STABLE");
        ("destroy", "new");
      ])

let decoration_boundaries () =
  let view, _ = create () in
  let doc =
    State.Text.of_string (State.Utf16.of_utf8 "abc\ndef\nghi\njkl\nmno")
  in
  let length = State.Text.length doc in
  let ranges = [ (0, length) ] in
  let widget = Widget.create "point" in
  let point =
    Decoration.set
      [ Decoration.range (Decoration.widget ~side:(-1) widget) ~from:6 ~to_:6 ]
  in
  let decorations ?replacement ~inclusive_end () =
    let mark = Decoration.mark ~tag_name:"em" ~inclusive_end () in
    let marks = Decoration.set [ Decoration.range mark ~from:4 ~to_:6 ] in
    [ point; marks; Option.value replacement ~default:Decoration.none ]
  in
  let wrap = Tile.Block_wrapper.create ~tag_name:"section" () in
  let block_wrappers =
    [
      Tile.Block_wrapper.set
        [ Tile.Block_wrapper.range wrap ~from:8 ~to_:15 () ];
    ]
  in
  let update ?(ranges = ranges) decorations block_wrappers =
    Doc_view.update view ~doc ~ranges ~decorations ~block_wrappers ();
    compare_render view ~doc ~ranges ~decorations ~block_wrappers
  in
  update (decorations ~inclusive_end:false ()) block_wrappers;
  update (decorations ~inclusive_end:true ()) block_wrappers;
  let replacement =
    Decoration.set [ Decoration.range (Decoration.replace ()) ~from:6 ~to_:13 ]
  in
  update (decorations ~replacement ~inclusive_end:true ()) block_wrappers;
  let split_wrappers =
    [
      Tile.Block_wrapper.set
        [
          Tile.Block_wrapper.range wrap ~from:8 ~to_:11 ();
          Tile.Block_wrapper.range wrap ~from:12 ~to_:15 ();
        ];
    ]
  in
  update
    ~ranges:[ (0, 7); (8, length) ]
    (decorations ~inclusive_end:true ())
    split_wrappers;
  update (decorations ~inclusive_end:false ()) split_wrappers;
  Doc_view.destroy view

let adjacent_replacements () =
  let view, _ = create () in
  let doc = State.Text.of_string (State.Utf16.of_utf8 "abcdef\nsecond") in
  let ranges = [ (0, State.Text.length doc) ] in
  let replacement = Decoration.replace ~widget:(Widget.create "point") () in
  let update bounds =
    let decorations =
      [
        Decoration.set
          (List.map
             (fun (from, to_) -> Decoration.range replacement ~from ~to_)
             bounds);
      ]
    in
    Doc_view.update view ~doc ~ranges ~decorations ();
    compare_render view ~doc ~ranges ~decorations ~block_wrappers:[]
  in
  update [ (1, 5) ];
  update [ (1, 3); (3, 5) ];
  Doc_view.destroy view

let adopted_composition () =
  let view, _ = create () in
  let composing = State.Utf16.of_code_units [| 0xd83d; 0xde00; 0xd800 |] in
  let doc =
    State.Utf16.concat
      [
        State.Utf16.of_utf8 "one "; composing; State.Utf16.of_utf8 "two\nsecond";
      ]
    |> State.Text.of_string
  in
  let length = State.Text.length doc in
  let ranges = [ (0, length) ] in
  let changes = State.Change_set.desc (State.Change_set.empty length) in
  let word = Decoration.mark ~class_name:"word" () in
  let decorations =
    [
      Decoration.set
        [
          Decoration.range word ~from:0 ~to_:3;
          Decoration.range word ~from:7 ~to_:10;
        ];
    ]
  in
  let block pos =
    (Option.get (Doc_view.resolve_block view ~pos ~side:1)).tile
  in
  let text pos = (Option.get (Doc_view.resolve view ~pos ~side:1)).tile in
  Doc_view.update view ~doc ~ranges ~decorations ();
  let stable = block 11 in
  let composition : int Doc_view.composition =
    {
      from = 4;
      to_ = 7;
      text = Tile.handle (text 4);
      line = Tile.handle (block 0);
      marks = [ (Decoration.mark ~tag_name:"font" (), -1) ];
    }
  in
  Doc_view.update view ~changes ~composition ~doc ~ranges ~decorations ();
  let adopted = Option.get (Doc_view.find_handle view composition.text) in
  let wrapper = Option.get (Doc_view.find_handle view (-1)) in
  check "active composition keeps its native handles and editor offsets"
    (block 11 == stable
    && Tile.handle (block 0) = composition.line
    && text 5 == adopted
    && Tile.from adopted = 4
    && Tile.to_ adopted = 7
    && List.exists (( == ) adopted) (Tile.children wrapper)
    &&
    match Tile.content adopted with
    | Tile.Text value -> State.Utf16.equal value composing
    | _ -> false);
  Doc_view.update view ~changes ~doc ~ranges ~decorations ();
  check "composition cleanup removes the temporary wrapper from the index"
    (Option.is_none (Doc_view.find_handle view (-1)) && block 11 == stable);
  compare_render view ~doc ~ranges ~decorations ~block_wrappers:[];
  Doc_view.destroy view

let tests =
  [
    ("decorated windows share stable indexed subtrees", retained_windows);
    ( "mark affinity and replacement and wrapper boundaries survive a splice",
      decoration_boundaries );
    ("adjacent equal replacements keep distinct tiles", adjacent_replacements);
    ("composition handles are indexed until release", adopted_composition);
  ]

let () =
  List.iter
    (fun (name, run) ->
      run ();
      print_endline name)
    tests
