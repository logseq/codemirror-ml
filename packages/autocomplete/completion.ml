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

module Editor = Codemirror_ml_state
module View = Codemirror_ml_view
module Regexp = Codemirror_regexp

type editor_completion = (View.Editor_view.t, View.Overlay.node) t
type editor_context = (Editor.Editor_state.t, View.Editor_view.t) context

type editor_result =
  ( Editor.Editor_state.t,
    View.Editor_view.t,
    View.Overlay.node,
    Editor.Change_desc.t )
  source_result

type producer = editor_context -> editor_result option answer
type editor_source = { id : int; run : producer }

let source_counter = Atomic.make 0
let source run = { id = Atomic.fetch_and_add source_counter 1; run }
let source_id source = source.id
let run_source source = source.run

let language_data : editor_source Editor.Editor_state.Language_data.key =
  Editor.Typed_key.create ()

let picked_completion : editor_completion Editor.Annotation.key =
  Editor.Annotation.define ()

let start_effect : activation Editor.State_effect.key =
  Editor.State_effect.define ()

let close_effect : unit Editor.State_effect.key = Editor.State_effect.define ()

let cursor state =
  Editor.Editor_state.selection state
  |> Editor.Editor_selection.main |> Editor.Selection_range.from

let slice state ~from ~to_ =
  Editor.Editor_state.slice_doc state ~from ~to_ ()
  |> Editor.Utf16.to_code_units

let line_start state pos =
  (Editor.Text.line_bounds_at (Editor.Editor_state.doc state) pos).from

let complete_from_editor_list options =
  source (complete_from_list ~slice ~line_start options)

type matched_text = { from : int; to_ : int; text : text }

let anchored ~both ?flags pattern =
  let n = Array.length pattern in
  let add_start = both && (n = 0 || pattern.(0) <> Char.code '^') in
  let add_end = n = 0 || pattern.(n - 1) <> Char.code '$' in
  let chars s = Array.init (String.length s) (fun i -> Char.code s.[i]) in
  let pattern =
    if not (add_start || add_end) then pattern
    else
      Array.concat
        [
          chars (if add_start then "^(?:" else "(?:");
          pattern;
          chars (if add_end then ")$" else ")");
        ]
  in
  Regexp.compile ?flags (Regexp.Utf16.of_code_units pattern)

type before_pattern = Regexp.t

let compile_match_before ?flags pattern = anchored ~both:false ?flags pattern

let match_before pattern context =
  let start = max (line_start context.state context.pos) (context.pos - 250) in
  let text = slice context.state ~from:start ~to_:context.pos in
  match Regexp.exec pattern (Regexp.Utf16.of_code_units text) with
  | None, _ -> None
  | Some m, _ ->
      let offset = (Regexp.span m).start in
      Some
        {
          from = start + offset;
          to_ = context.pos;
          text = Array.sub text offset (Array.length text - offset);
        }

let compile_valid_for ?flags pattern =
  let length = Array.length pattern in
  let reuse_index =
    length > 0
    && pattern.(0) = Char.code '^'
    && pattern.(length - 1) = Char.code '$'
  in
  Result.map
    (fun expression ->
      let last_index = ref 0 in
      fun text ~from:_ ~to_:_ _state ->
        let matched, next =
          Regexp.exec ~last_index:!last_index expression
            (Regexp.Utf16.of_code_units text)
        in
        if reuse_index then last_index := next;
        Option.is_some matched)
    (anchored ~both:true ?flags pattern)

type token = { extent : matched_text; node_type : Lezer_common.Node_type.t }

let syntax_node context =
  let tree = Codemirror_ml_language.Language.syntax_tree context.state in
  Lezer_common.Tree.resolve_inner ~side:Left tree context.pos

let token_before names context =
  let module Node = Lezer_common.Tree.Syntax_node in
  let rec find node =
    if List.mem (Node.name node) names then
      let from = Node.from node in
      let to_ = context.pos in
      Some
        {
          extent = { from; to_; text = slice context.state ~from ~to_ };
          node_type = Node.node_type node;
        }
    else Option.bind (Node.parent node) find
  in
  find (syntax_node context)

let gate ~when_inside names producer =
  let module Node = Lezer_common.Tree.Syntax_node in
  source (fun context ->
      let rec inside node =
        List.mem (Node.name node) names
        || (not (Lezer_common.Node_type.is_top (Node.node_type node)))
           && Option.fold ~none:false ~some:inside (Node.parent node)
      in
      if inside (syntax_node context) = when_inside then producer.run context
      else Immediate None)

let if_in = gate ~when_inside:true
let if_not_in = gate ~when_inside:false

let insert_editor_text ?picked state text ~from ~to_ =
  let open Editor in
  let main = Editor_selection.main (Editor_state.selection state) in
  let main_from = Selection_range.from main in
  let from_offset = from - main_from and to_offset = to_ - main_from in
  let prefix ~from ~to_ = Editor_state.slice_doc state ~from ~to_ () in
  let main_prefix = lazy (prefix ~from ~to_) in
  let inserted = Editor_state.to_text state (Utf16.of_code_units text) in
  let change =
    Editor_state.change_by_range state (fun range ->
        let range_from = Selection_range.from range in
        let start = range_from + from_offset
        and stop = range_from + to_offset in
        if
          range != main && from <> to_
          && not
               (Utf16.equal
                  (prefix ~from:start ~to_:stop)
                  (Lazy.force main_prefix))
        then { range; changes = None; effects = [] }
        else
          let stop =
            if to_ = main_from then Selection_range.to_ range else stop
          in
          {
            range = Selection_range.cursor (start + Text.length inserted);
            changes =
              Some
                (Change_set.Edit
                   {
                     from = start;
                     to_ = Some stop;
                     insert = Some (Change_set.Text inserted);
                   });
            effects = [];
          })
  in
  let annotations =
    match picked with
    | None -> []
    | Some item -> [ Annotation.of_ picked_completion item ]
  in
  [
    change;
    Transaction.spec ~annotations ~scroll_into_view:true
      ~user_event:"input.complete" ();
  ]
