module State = Codemirror_ml_state
module Decoration = Codemirror_ml_view.Decoration
module Tile = Codemirror_ml_view__Tile
module Build_tile = Codemirror_ml_view__Build_tile
module Doc_view = Codemirror_ml_view__Doc_view
module Utf16 = State.Utf16

module Word =
  Decoration.Widget.Make
    (struct
      type t = string

      let equal a b =
        String.equal (String.lowercase_ascii a) (String.lowercase_ascii b)
    end)
    ()

module Block = Decoration.Widget.Make (String) ()
module Other = Decoration.Widget.Make (String) ()
module Updatable = Decoration.Widget.Make (String) ()

type node = {
  id : int;
  mutable content : Tile.content option;
  mutable widget : string option;
  mutable children : node list;
}

type editor = {
  root : node;
  view : node Doc_view.t;
  mutable doc : State.Text.t;
  mutable decorations : Decoration.set list;
  mutable wrappers : Tile.Block_wrapper.set list;
  events : string list ref;
  created : int ref;
  writes : int ref;
}

let utf16 = Utf16.of_utf8
let doc string = State.Text.of_string (utf16 string)

let widget_content widget =
  match
    ( Word.content widget,
      Block.content widget,
      Other.content widget,
      Updatable.content widget )
  with
  | Some name, _, _, _ -> ("strong", name)
  | _, Some name, _, _ -> ("hr", name)
  | _, _, Some name, _ -> ("i", name)
  | _, _, _, Some name -> ("em", name)
  | _ -> failwith "unexpected fixture widget"

let create ?allow_block ?ranges ?(wrappers = []) ?(decorations = []) doc =
  let created = ref 0 and writes = ref 0 and events = ref [] in
  let record entry = events := entry :: !events in
  let fresh content widget =
    let id = !created in
    incr created;
    { id; content; widget; children = [] }
  in
  let root = fresh None None in
  let host : node Doc_view.host =
    {
      key = (fun node -> node.id);
      create_node = (fun content -> fresh (Some content) None);
      update_node =
        (fun node content ->
          incr writes;
          node.content <- Some content);
      set_children =
        (fun node children ->
          incr writes;
          node.children <- children);
      mount_widget =
        (fun ~block:_ widget ->
          let tag, name = widget_content widget in
          record ("mount " ^ name);
          fresh None (Some (tag ^ ":" ^ name)));
      update_widget =
        (fun node ~previous widget ->
          match (Updatable.content previous, Updatable.content widget) with
          | Some before, Some after ->
              record ("update " ^ before ^ " -> " ^ after);
              node.widget <- Some ("em:" ^ after);
              true
          | _ -> false);
      destroy_widget =
        (fun _ widget ->
          let _, name = widget_content widget in
          record ("destroy " ^ name));
    }
  in
  let view = Doc_view.create host ~root in
  let ranges = Option.value ranges ~default:[ (0, State.Text.length doc) ] in
  Doc_view.update view ?allow_block ~block_wrappers:wrappers ~doc ~ranges
    ~decorations ();
  { root; view; doc; decorations; wrappers; events; created; writes }

let edit from to_ insert : State.Change_set.spec =
  Edit
    {
      from;
      to_ = Some to_;
      insert =
        Option.map (fun text -> State.Change_set.String (utf16 text)) insert;
    }

let update ?ranges ?(edits = []) ?decorate ?wrappers editor =
  let changes =
    State.Change_set.of_spec
      ~length:(State.Text.length editor.doc)
      (Specs edits)
  in
  let desc = State.Change_set.desc changes in
  let doc =
    if edits = [] then editor.doc else State.Change_set.apply changes editor.doc
  in
  let decorations =
    match decorate with
    | Some fn -> fn doc
    | None -> List.map (fun set -> Decoration.map set desc) editor.decorations
  in
  let wrappers =
    match wrappers with
    | Some wrappers -> wrappers
    | None -> List.map (fun set -> State.Range_set.map set desc) editor.wrappers
  in
  let ranges = Option.value ranges ~default:[ (0, State.Text.length doc) ] in
  Doc_view.update editor.view ~changes:desc ~block_wrappers:wrappers ~doc
    ~ranges ~decorations ();
  editor.doc <- doc;
  editor.decorations <- decorations;
  editor.wrappers <- wrappers

let mark ?class_name ?attributes ?tag_name ?inclusive ?inclusive_start
    ?inclusive_end from to_ =
  Decoration.range
    (Decoration.mark ?class_name ?attributes ?tag_name ?inclusive
       ?inclusive_start ?inclusive_end ())
    ~from ~to_

let line ?class_name ?attributes from =
  Decoration.range (Decoration.line ?class_name ?attributes ()) ~from ~to_:from

let point ?(side = 0) ?(block = false) ?inline_order widget from =
  Decoration.range
    (Decoration.widget ~side ~block ?inline_order widget)
    ~from ~to_:from

let w ?side ?inline_order from name =
  point ?side ?inline_order (Word.create name) from

let bw ?(side = -1) ?inline_order from name =
  point ~block:true ~side ?inline_order (Block.create name) from

let replace ?inclusive ?(block = false) ?widget from to_ =
  Decoration.range (Decoration.replace ?inclusive ~block ?widget ()) ~from ~to_

let br ?inclusive from to_ name =
  replace ?inclusive ~block:true ~widget:(Block.create name) from to_

let set = Decoration.set
let sets ranges = [ set ranges ]
let simple input ranges = create ~decorations:(sets ranges) (doc input)
let update_set editor ranges = update ~decorate:(fun _ -> sets ranges) editor
let check label condition = if not condition then failwith label

let eq expected actual =
  if expected <> actual then
    failwith (Printf.sprintf "expected %S, got %S" expected actual)

let count expected actual =
  if expected <> actual then
    failwith (Printf.sprintf "expected %d, got %d" expected actual)

let case name run =
  try run () with exn -> failwith (name ^ ": " ^ Printexc.to_string exn)

let rec all_nodes node = node :: List.concat_map all_nodes node.children
let matching predicate editor = List.filter predicate (all_nodes editor.root)

let tags tag editor =
  matching
    (fun node ->
      match (node.content, node.widget) with
      | Some (Tile.Mark deco), _ -> Decoration.tag_name deco = Some tag
      | Some (Tile.Block_wrapper wrap), _ ->
          Tile.Block_wrapper.tag_name wrap = tag
      | _, Some widget -> String.starts_with ~prefix:(tag ^ ":") widget
      | _ -> false)
    editor

let classes cls editor =
  matching
    (fun node ->
      match node.content with
      | Some (Tile.Mark deco) -> (
          match List.assoc_opt "class" (Decoration.attributes deco) with
          | None -> false
          | Some value -> List.mem cls (String.split_on_char ' ' value))
      | _ -> false)
    editor

let lines editor =
  matching
    (fun node ->
      match node.content with Some (Tile.Line _) -> true | _ -> false)
    editor

let line_classes editor =
  List.map
    (fun node ->
      match node.content with
      | Some (Tile.Line attrs) ->
          List.assoc "class" attrs |> String.split_on_char ' ' |> List.tl
          |> String.concat " "
      | _ -> assert false)
    (lines editor)

let buffers editor =
  matching
    (fun node ->
      match node.content with Some (Tile.Buffer _) -> true | _ -> false)
    editor

let root_gaps editor =
  List.filter
    (fun node ->
      match node.content with Some (Tile.Gap _) -> true | _ -> false)
    editor.root.children

let has_node editor node =
  List.exists (fun elem -> elem.id = node.id) (all_nodes editor.root)

let is_child parent child =
  List.exists (fun elem -> elem.id = child.id) parent.children

let rec text ?(show_buffers = false) node =
  match (node.content, node.widget) with
  | Some (Tile.Text chars), _ -> Utf16.to_utf8 chars
  | Some (Tile.Buffer _), _ when show_buffers -> "#"
  | _, Some value ->
      let split = String.index value ':' in
      String.sub value (split + 1) (String.length value - split - 1)
  | _ -> String.concat "" (List.map (text ~show_buffers) node.children)

let displayed_text editor = String.concat "\n" (List.map text (lines editor))

let widget_groups editor =
  let rec find current reversed = function
    | [] -> List.rev (List.rev current :: reversed)
    | { widget = Some widget; _ } :: more
      when String.starts_with ~prefix:"hr:" widget ->
        find
          (String.sub widget 3 (String.length widget - 3) :: current)
          reversed more
    | _ :: more -> find [] (List.rev current :: reversed) more
  in
  find [] [] editor.root.children

let html node =
  let rec serialize node =
    let wrap ?(attrs = []) tag =
      let attrs =
        String.concat ""
          (List.map
             (fun (name, value) -> " " ^ name ^ "=\"" ^ value ^ "\"")
             attrs)
      in
      "<" ^ tag ^ attrs ^ ">" ^ children node ^ "</" ^ tag ^ ">"
    in
    match (node.content, node.widget) with
    | Some (Tile.Text chars), _ -> Utf16.to_utf8 chars
    | Some (Tile.Line _), _ -> wrap "div"
    | Some (Tile.Mark deco), _ ->
        wrap
          ~attrs:(Decoration.attributes deco)
          (Option.get (Decoration.tag_name deco))
    | Some (Tile.Block_wrapper wrap_desc), _ ->
        wrap (Tile.Block_wrapper.tag_name wrap_desc)
    | Some Tile.Break, _ -> "<br>"
    | Some (Tile.Widget { value = None; block = false; _ }), _ ->
        "<span></span>"
    | Some (Tile.Buffer _ | Tile.Gap _), _ -> ""
    | _, Some value ->
        let split = String.index value ':' in
        let tag = String.sub value 0 split in
        "<" ^ tag ^ ">" ^ text node ^ "</" ^ tag ^ ">"
    | _ -> children node
  and children node = String.concat "" (List.map serialize node.children) in
  serialize node

let invalid expected run =
  match run () with
  | exception Invalid_argument message -> eq expected message
  | _ -> failwith "expected Invalid_argument"
