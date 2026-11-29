(* Ported from @codemirror/lsp-client src/references.ts (6.3.1).
   Copyright (C) 2018-2021 by Marijn Haverbeke and others. See LICENSE. *)

module State = Codemirror_ml_state
module View = Codemirror_ml_view.Editor_view
module Index = Map.Make (Int)

type entry = {
  uri : string;
  file_name : string;
  line_number : int;
  before : string;
  matched : string;
  after : string;
}

type panel = {
  label : string;
  close_label : string;
  class_name : string;
  entries : entry list;
}

type key =
  | Escape
  | Arrow_up
  | Arrow_down
  | Page_up
  | Page_down
  | Home
  | End
  | Enter
  | Space

type actions = {
  key : key -> bool;
  activate : int -> unit;
  close : unit -> unit;
}

type panel_handle = {
  set_selection : int -> unit;
  focus : unit -> unit;
  close : unit -> unit;
}

type host = Plugin.editor -> panel -> actions -> panel_handle
type reference = { file : State.Text.t Workspace.file; range : Protocol.range }

let request =
  Protocol.request "textDocument/references"
    ~encode:(fun (uri, position) ->
      Some
        (Json_rpc.Object
           [
             ("textDocument", Protocol.text_document uri);
             ("position", Protocol.encode_position position);
             ( "context",
               Json_rpc.Object [ ("includeDeclaration", Json_rpc.Bool true) ] );
           ]))
    ~decode:(function
      | Null -> Ok []
      | Array locations ->
          let rec collect acc = function
            | [] -> Ok (List.rev acc)
            | json :: rest -> (
                match Protocol.decode_location json with
                | Error _ as error -> error
                | Ok location -> collect (location :: acc) rest)
          in
          collect [] locations
      | _ -> Error "Expected a list of references")

type lease = {
  mapping : Plugin.mapping;
  mutable active : bool;
  mutable unsubscribe : unit -> unit;
}

type displayed = {
  lease : lease;
  mutable handle : panel_handle option;
  mutable selected : int;
}

type panels = {
  host : host;
  mutable leases : lease list;
  mutable current : displayed option;
}

let release panels lease =
  if lease.active then (
    lease.active <- false;
    lease.unsubscribe ();
    Client.destroy_mapping lease.mapping;
    panels.leases <- List.filter (fun other -> other != lease) panels.leases)

let close_panel panels =
  match panels.current with
  | None -> false
  | Some displayed ->
      panels.current <- None;
      release panels displayed.lease;
      Option.iter
        (fun (handle : panel_handle) -> handle.close ())
        displayed.handle;
      true

let dispose panels lease =
  match panels.current with
  | Some displayed when displayed.lease == lease -> ignore (close_panel panels)
  | _ -> release panels lease

let panel_plugin =
  let destroy panels =
    Fun.protect
      ~finally:(fun () -> List.iter (release panels) panels.leases)
      (fun () -> ignore (close_panel panels))
  in
  let spec = { Codemirror_ml_view.View_plugin.default_spec with destroy } in
  View.Plugin.define ~spec (fun _ host -> { host; leases = []; current = None })

let extension host = View.Plugin.of_ panel_plugin host

let close_reference_panel view =
  match View.plugin view panel_plugin with
  | None -> false
  | Some panels -> close_panel panels

let position plugin lease ~uri ~doc ~assoc pos =
  match Client.mapping_document lease.mapping ~uri with
  | None -> Plugin.from_position ~doc plugin pos
  | Some doc -> (
      match Plugin.from_position ~doc plugin pos with
      | Some offset when offset >= 0 && offset <= State.Text.length doc ->
          Client.map_pos lease.mapping ~uri ~assoc offset
      | _ -> None)

let preview plugin lease { file; range } =
  let uri = file.uri in
  let doc =
    match Plugin.open_view (Plugin.connection plugin) ~uri with
    | None -> file.doc
    | Some view -> State.Editor_state.doc (View.state view)
  in
  match
    ( position plugin lease ~uri ~doc ~assoc:1 range.start,
      position plugin lease ~uri ~doc ~assoc:(-1) range.end_ )
  with
  | Some from, Some to_ when from >= 0 && from <= State.Text.length doc ->
      let line = State.Text.line_bounds_at doc from in
      let start = max line.from (from - 50) in
      let to_ = max from (min line.to_ to_) in
      let slice from to_ =
        Text.encode (State.Text.slice_string doc ~from ~to_ ())
      in
      let entry =
        {
          uri;
          file_name = uri;
          line_number = line.number;
          before = slice start from;
          matched = slice from to_;
          after = slice to_ (min line.to_ (line.from + 100 - (from - start)));
        }
      in
      Some (entry, range.start)
  | _ -> None

let common_prefix (entries : entry list) =
  match entries with
  | [] -> 0
  | first :: rest ->
      let first = first.uri in
      let shared length (entry : entry) =
        let limit = min length (String.length entry.uri) in
        let rec scan index =
          if index < limit && first.[index] = entry.uri.[index] then
            scan (index + 1)
          else index
        in
        scan 0
      in
      let length = List.fold_left shared (String.length first) rest in
      let rec trim index =
        if index = 0 || first.[index - 1] = '/' then index else trim (index - 1)
      in
      trim length

let show_references plugin panels lease locations =
  let previews = List.filter_map (preview plugin lease) locations in
  match previews with
  | [] -> release panels lease
  | _ ->
      let entries = List.map fst previews in
      let prefix = common_prefix entries in
      let entries =
        List.map
          (fun entry ->
            {
              entry with
              file_name =
                String.sub entry.uri prefix (String.length entry.uri - prefix);
            })
          entries
      in
      let count = List.length entries in
      let view = Plugin.view plugin in
      let state = View.state view in
      let panel =
        {
          label = State.Editor_state.phrase state "Reference list";
          close_label = State.Editor_state.phrase state "close";
          class_name = "cm-lsp-reference-panel";
          entries;
        }
      in
      ignore (close_panel panels);
      if lease.active && Plugin.alive plugin then (
        let displayed = { lease; handle = None; selected = 0 } in
        panels.current <- Some displayed;
        let active () = lease.active && Plugin.alive plugin in
        let select index =
          displayed.selected <- index;
          Option.iter
            (fun handle -> handle.set_selection index)
            displayed.handle
        in
        let jump index =
          let entry, pos = List.nth previews index in
          let show = function
            | Some target when active () && not (View.destroyed target) -> (
                let doc = State.Editor_state.doc (View.state target) in
                match
                  position plugin lease ~uri:entry.uri ~doc ~assoc:1 pos
                with
                | Some offset
                  when 0 <= offset && offset <= State.Text.length doc ->
                    View.focus target;
                    let spec =
                      State.Transaction.spec
                        ~selection:(State.Editor_selection.single offset)
                        ~scroll_into_view:true ()
                    in
                    ignore (View.dispatch_specs target [ spec ])
                | _ -> ())
            | _ -> ()
          in
          if entry.uri = Plugin.uri plugin then show (Some view)
          else Plugin.display_file plugin ~uri:entry.uri show
        in
        let activate index =
          if active () && index >= 0 && index < count then (
            select index;
            if active () then jump index)
        in
        let close () = if active () then ignore (close_panel panels) in
        let key key =
          if not (active ()) then false
          else (
            (match key with
            | Escape ->
                close ();
                View.focus view
            | Arrow_up | Page_up ->
                select ((displayed.selected - 1 + count) mod count)
            | Arrow_down | Page_down ->
                select ((displayed.selected + 1) mod count)
            | Home -> select 0
            | End -> select (count - 1)
            | Enter | Space -> jump displayed.selected);
            true)
        in
        try
          let handle = panels.host view panel { key; activate; close } in
          if active () then (
            displayed.handle <- Some handle;
            handle.set_selection displayed.selected;
            if active () then handle.focus ())
          else handle.close ()
        with exn ->
          dispose panels lease;
          raise exn)
      else release panels lease

let resolve_locations plugin panels lease locations =
  match locations with
  | [] -> release panels lease
  | _ ->
      let remaining = ref (List.length locations) in
      let resolved = ref Index.empty in
      List.iteri
        (fun index (location : Protocol.location) ->
          if lease.active then
            Plugin.request_file plugin ~uri:location.uri (fun file ->
                if lease.active then (
                  Option.iter
                    (fun file ->
                      let reference = { file; range = location.range } in
                      resolved := Index.add index reference !resolved)
                    file;
                  decr remaining;
                  if !remaining = 0 then
                    show_references plugin panels lease
                      (List.map snd (Index.bindings !resolved)))))
        locations

let find_references view =
  match (Plugin.get view, View.plugin view panel_plugin) with
  | Some plugin, Some panels
    when Plugin.has_capability plugin "referencesProvider" <> Some false -> (
      let client = Plugin.client plugin in
      Client.sync client;
      let head =
        State.Editor_state.selection (View.state view)
        |> State.Editor_selection.main |> State.Selection_range.head
      in
      match Plugin.to_position plugin head with
      | None -> false
      | Some position ->
          let lease =
            {
              mapping = Client.workspace_mapping client;
              active = true;
              unsubscribe = (fun () -> ());
            }
          in
          panels.leases <- lease :: panels.leases;
          lease.unsubscribe <-
            Plugin.on_destroy plugin (fun () -> dispose panels lease);
          ignore
            (Client.request client request
               (Plugin.uri plugin, position)
               (fun result ->
                 if lease.active then
                   match result with
                   | Ok locations -> (
                       match
                         resolve_locations plugin panels lease locations
                       with
                       | () -> ()
                       | exception exn ->
                           dispose panels lease;
                           raise exn)
                   | Error error ->
                       release panels lease;
                       Plugin.report_error plugin "Finding references failed"
                         error));
          true)
  | _ -> false

let find_references_keymap =
  [ ("Shift-F12", find_references); ("Escape", close_reference_panel) ]
