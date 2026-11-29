(* Portions adapted from CodeMirror autocomplete 6.20.4 (MIT).
   Copyright (C) 2018-2021 by Marijn Haverbeke <marijn@haverbeke.berlin> and others. *)

type text = int array
type 'a answer = Immediate of 'a | Async of ((('a, exn) result -> unit) -> unit)
type activation = Implicit | Explicit
type 'node info_content = { node : 'node; destroy : (unit -> unit) option }
type section_rank = Default | Numeric of float | Dynamic

type 'node section = Name of text | Section of 'node section_definition

and 'node section_definition =
  { name : text; rank : section_rank; header : ('node section_definition -> 'node) option }

type ('view, 'node) t =
  { label : text
  ; display_label : text option
  ; sort_text : text option
  ; detail : text option
  ; info : ('view, 'node) info option
  ; apply : ('view, 'node) apply
  ; kind : text option
  ; commit_characters : text list option
  ; boost : float option
  ; section : 'node section option
  }

and ('view, 'node) info =
  | Text of text
  | Render of (('view, 'node) t -> 'node info_content option answer)

and ('view, 'node) apply =
  | Default_label
  | Insert_text of text
  | Custom of ('view -> ('view, 'node) t -> from:int -> to_:int -> unit)

let make ?display_label ?sort_text ?detail ?info ?(apply = Default_label) ?kind
    ?commit_characters ?boost ?section label =
  { label; display_label; sort_text; detail; info; apply; kind; commit_characters; boost; section }

let label_or label = function Some text when Array.length text > 0 -> text | _ -> label
let displayed_label item = label_or item.label item.display_label
let sort_label item = label_or item.label item.sort_text

type ('state, 'view) context =
  { state : 'state
  ; pos : int
  ; activation : activation
  ; view : 'view option
  ; aborted : unit -> bool
  ; on_abort : on_doc_change:bool -> (unit -> unit) -> unit
  }

type filter_mode = Filter | Unfiltered

type ('state, 'view, 'node, 'changes) source_result =
  { from : int
  ; to_ : int option
  ; options : ('view, 'node) t list
  ; valid_for : (text -> from:int -> to_:int -> 'state -> bool) option
  ; filter : filter_mode
  ; get_match : (('view, 'node) t -> Filter.span list option -> Filter.span list) option
  ; update :
      (('state, 'view, 'node, 'changes) source_result ->
       from:int -> to_:int -> ('state, 'view) context ->
       ('state, 'view, 'node, 'changes) source_result option) option
  ; map :
      (('state, 'view, 'node, 'changes) source_result -> 'changes ->
       ('state, 'view, 'node, 'changes) source_result option) option
  ; commit_characters : text list option
  }

type ('state, 'view, 'node, 'changes) source =
  ('state, 'view) context -> ('state, 'view, 'node, 'changes) source_result option answer

let result ?to_ ?valid_for ?(filter = Filter) ?get_match ?update ?map ?commit_characters
    ~from options =
  { from; to_; options; valid_for; filter; get_match; update; map; commit_characters }

let effective_commit_characters ({ commit_characters; _ } : (_, _) t)
    ({ commit_characters = inherited; _ } : (_, _, _, _) source_result) =
  match commit_characters with
  | Some chars -> chars
  | None -> Option.value inherited ~default:[]

let ascii_word code =
  (code >= 48 && code <= 57)
  || (code >= 65 && code <= 90)
  || code = 95
  || (code >= 97 && code <= 122)

module Unit_set = Set.Make (Int)

let character_class units =
  let has_word = Unit_set.exists ascii_word units in
  fun code -> (has_word && ascii_word code) || Unit_set.mem code units

let prefix_classes options =
  let first, rest =
    List.fold_left
      (fun (first, rest) item ->
        let label = item.label in
        if Array.length label = 0 then
          (* An empty JavaScript label contributes the object key "undefined". *)
          (Unit_set.add 117 first, rest)
        else
          let tail = ref rest in
          for i = 1 to Array.length label - 1 do
            tail := Unit_set.add label.(i) !tail
          done;
          (Unit_set.add label.(0) first, !tail))
      (Unit_set.empty, Unit_set.empty) options
  in
  (character_class first, character_class rest)

let complete_from_list ~slice ~line_start options =
  let word_only =
    List.for_all (fun item -> Array.length item.label > 0 && Array.for_all ascii_word item.label) options
  in
  let first, rest = if word_only then (ascii_word, ascii_word) else prefix_classes options in
  let valid_for text ~from:_ ~to_:_ _state =
    if word_only then Array.for_all ascii_word text
    else
      let length = Array.length text in
      let rec suffix i = i >= length || (rest text.(i) && suffix (i + 1)) in
      length > 0 && first text.(0) && suffix 1
  in
  fun context ->
    let start = max (line_start context.state context.pos) (context.pos - 250) in
    let prefix = slice context.state ~from:start ~to_:context.pos in
    let rec search i best =
      if i < 0 then best
      else
        let code = prefix.(i) in
        let best = if first code then Some (start + i) else best in
        if rest code then search (i - 1) best else best
    in
    Immediate
      (match search (Array.length prefix - 1) None with
       | Some from -> Some (result ~valid_for ~from options)
       | None ->
         if context.activation = Explicit then Some (result ~valid_for ~from:context.pos options)
         else None)

type selection = { anchor : int; head : int }
type edit = { from : int; to_ : int; insert : text }
type range_change = { edit : edit option; selection : selection }
type 'changes insertion = { changes : 'changes; scroll_into_view : bool; user_event : string }

let insert_completion_text ~slice ~to_text ~change_by_range ~main text ~from ~to_ =
  let main_from = min main.anchor main.head in
  let from_offset = from - main_from and to_offset = to_ - main_from in
  let main_prefix = lazy (slice ~from ~to_) in
  let inserted_text = lazy (to_text text) in
  let changes =
    change_by_range (fun ~is_main selection ->
      let range_from = min selection.anchor selection.head in
      let range_to = max selection.anchor selection.head in
      let at = range_from + from_offset in
      let end_at = range_from + to_offset in
      if (not is_main) && from <> to_
         && slice ~from:at ~to_:end_at <> Lazy.force main_prefix then
        { edit = None; selection }
      else
        let insert = Lazy.force inserted_text in
        let to_ = if to_ = main_from then range_to else end_at in
        let cursor = at + Array.length insert in
        { edit = Some { from = at; to_; insert }; selection = { anchor = cursor; head = cursor } })
  in
  { changes; scroll_into_view = true; user_event = "input.complete" }
