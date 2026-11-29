(** Open files and pending edits from upstream [workspace.ts]. *)

type map_mode = Simple | Track_del | Track_before | Track_after

type 'doc document_ops = {
  positions : 'doc Pos.document;
  length : 'doc -> int;
  text : 'doc -> string;
}
(** Documents are immutable snapshots. Offsets and lengths count UTF-16 code
    units. The transport adapter owns conversion of document strings to JSON
    strings, including lone surrogates when the editor supports them. *)

type ('doc, 'changes) change_ops = {
  empty : 'changes -> bool;
  lengths : 'changes -> int * int;
  compose : 'changes -> 'changes -> 'changes;
  iter_changes :
    'changes -> (from:int -> to_:int -> inserted:'doc -> unit) -> unit;
  map_pos : 'changes -> int -> assoc:int -> map_mode -> int option;
}
(** An editor adapter can use its immutable ChangeSet directly.
    [compose first second] applies [first] before [second]. [iter_changes]
    visits changed ranges in increasing order, in coordinates of the original
    document. *)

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

type ('doc, 'changes) t
type 'doc snapshot
type edit_error = Not_open | Length_mismatch

val create :
  'doc document_ops -> ('doc, 'changes) change_ops -> ('doc, 'changes) t

val document_ops : ('doc, 'changes) t -> 'doc document_ops
val change_ops : ('doc, 'changes) t -> ('doc, 'changes) change_ops
val files : ('doc, 'changes) t -> 'doc file list
val get_file : ('doc, 'changes) t -> string -> 'doc file option
val snapshot : ('doc, 'changes) t -> 'doc snapshot

val snapshot_file : 'doc snapshot -> string -> 'doc file option
(** Snapshots share the persistent index of synchronized files with the
    workspace. *)

val open_file :
  ('doc, 'changes) t ->
  uri:string ->
  language_id:string ->
  'doc ->
  ('doc file, [ `Already_open ]) result
(** The first version of a URI is zero. Reopening it increments its version. *)

val close_file : ('doc, 'changes) t -> uri:string -> bool

val record_change :
  ('doc, 'changes) t ->
  uri:string ->
  doc:'doc ->
  'changes ->
  (unit, edit_error) result
(** Stage a transaction from the most recent local snapshot. *)

val pending_changes : ('doc, 'changes) t -> uri:string -> 'changes option

val sync_files : ('doc, 'changes) t -> ('doc, 'changes) update list
(** Commit the pending snapshots and increment changed file versions once, in
    file opening order. *)
