(* Ported from @codemirror/lsp-client 6.3.1, src/workspace.ts.
   Copyright (C) 2025 by Marijn Haverbeke and others. *)

module Uri_map = Map.Make (String)
module Open_order = Map.Make (Int)

type map_mode = Simple | Track_del | Track_before | Track_after

type 'doc document_ops = {
  positions : 'doc Pos.document;
  length : 'doc -> int;
  text : 'doc -> string;
}

type ('doc, 'changes) change_ops = {
  empty : 'changes -> bool;
  lengths : 'changes -> int * int;
  compose : 'changes -> 'changes -> 'changes;
  iter_changes :
    'changes -> (from:int -> to_:int -> inserted:'doc -> unit) -> unit;
  map_pos : 'changes -> int -> assoc:int -> map_mode -> int option;
}

type 'doc file = {
  uri : string;
  language_id : string;
  version : int;
  doc : 'doc;
}

type ('doc, 'changes) update = {
  file : 'doc file;
  prev_doc : 'doc;
  changes : 'changes;
}

type 'doc entry = { file : 'doc file; order : int }
type 'doc snapshot = 'doc entry Uri_map.t

type ('doc, 'changes) t = {
  docs : 'doc document_ops;
  edits : ('doc, 'changes) change_ops;
  mutable entries : 'doc snapshot;
  mutable open_order : string Open_order.t;
  mutable pending : (string * 'doc * 'changes) Open_order.t;
  mutable versions : int Uri_map.t;
  mutable next_order : int;
}

type edit_error = Not_open | Length_mismatch

let create docs edits =
  {
    docs;
    edits;
    entries = Uri_map.empty;
    open_order = Open_order.empty;
    pending = Open_order.empty;
    versions = Uri_map.empty;
    next_order = 0;
  }

let document_ops t = t.docs
let change_ops t = t.edits
let snapshot t = t.entries

let snapshot_file entries uri =
  Option.map (fun entry -> entry.file) (Uri_map.find_opt uri entries)

let get_file t uri = snapshot_file t.entries uri

let files t =
  Open_order.fold
    (fun _ uri files -> (Uri_map.find uri t.entries).file :: files)
    t.open_order []
  |> List.rev

let next_version t uri =
  let version =
    1 + Option.value ~default:(-1) (Uri_map.find_opt uri t.versions)
  in
  t.versions <- Uri_map.add uri version t.versions;
  version

let open_file t ~uri ~language_id doc =
  match get_file t uri with
  | Some _ -> Error `Already_open
  | None ->
      let file = { uri; language_id; version = next_version t uri; doc } in
      let order = t.next_order in
      t.next_order <- order + 1;
      t.entries <- Uri_map.add uri { file; order } t.entries;
      t.open_order <- Open_order.add order uri t.open_order;
      Ok file

let close_file t ~uri =
  match Uri_map.find_opt uri t.entries with
  | None -> false
  | Some entry ->
      t.entries <- Uri_map.remove uri t.entries;
      t.open_order <- Open_order.remove entry.order t.open_order;
      t.pending <- Open_order.remove entry.order t.pending;
      true

let record_change t ~uri ~doc changes =
  match Uri_map.find_opt uri t.entries with
  | None -> Error Not_open
  | Some entry ->
      let pending = Open_order.find_opt entry.order t.pending in
      let prev_doc =
        match pending with Some (_, doc, _) -> doc | None -> entry.file.doc
      in
      let old_length, new_length = t.edits.lengths changes in
      if old_length <> t.docs.length prev_doc || new_length <> t.docs.length doc
      then Error Length_mismatch
      else (
        (if not (t.edits.empty changes) then
           let changes =
             match pending with
             | None -> changes
             | Some (_, _, pending) -> t.edits.compose pending changes
           in
           t.pending <-
             (if t.edits.empty changes then
                Open_order.remove entry.order t.pending
              else Open_order.add entry.order (uri, doc, changes) t.pending));
        Ok ())

let pending_changes t ~uri =
  Option.bind (Uri_map.find_opt uri t.entries) (fun entry ->
      Option.map
        (fun (_, _, changes) -> changes)
        (Open_order.find_opt entry.order t.pending))

let sync_files t =
  let updates =
    Open_order.fold
      (fun order (uri, doc, changes) updates ->
        let entry = Uri_map.find uri t.entries in
        let prev_doc = entry.file.doc in
        let file = { entry.file with doc; version = next_version t uri } in
        t.entries <- Uri_map.add uri { file; order } t.entries;
        { file; prev_doc; changes } :: updates)
      t.pending []
  in
  t.pending <- Open_order.empty;
  List.rev updates
