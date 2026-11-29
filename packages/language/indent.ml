(* Ported from @codemirror/language src/indent.ts at
   21a38068286652eceb17d8e02da88cbed52f8263.
   Copyright (C) 2018-2021 by Marijn Haverbeke and others. See LICENSE. *)

module Stream = Codemirror_ml_streamparser.String_stream
module Text = Stream.Text
module Editor_state = Codemirror_ml_state.Editor_state
module Facet = Codemirror_ml_state.Facet
module Doc = Codemirror_ml_state.Text
module Column = Codemirror_ml_state.Column
module Change_set = Codemirror_ml_state.Change_set
module Selection = Codemirror_ml_state.Editor_selection
module Selection_range = Codemirror_ml_state.Selection_range
module Transaction = Codemirror_ml_state.Transaction
module Node = Lezer_common.Syntax_node
module Node_prop = Lezer_common.Node_prop
module Node_type = Lezer_common.Node_type
module Tree = Lezer_common.Tree

type indent_unit = { whitespace : int; length : int }
type unit_error = Invalid_indent_unit of Text.t

let resolve_unit = function
  | [] -> Ok { whitespace = 0x20; length = 2 }
  | candidate :: _ ->
      let length = Text.length candidate in
      if length = 0 then Error (Invalid_indent_unit candidate)
      else
        let whitespace = Text.get candidate 0 in
        let rec homogeneous index =
          index = length
          || (Text.get candidate index = whitespace && homogeneous (index + 1))
        in
        if Stream.is_whitespace_code_unit whitespace && homogeneous 1 then
          Ok { whitespace; length }
        else Error (Invalid_indent_unit candidate)

let get_indent_unit ~tab_size unit =
  if unit.whitespace = 0x09 then tab_size * unit.length else unit.length

let indent_string ~tab_size unit ~columns =
  if tab_size <= 0 then invalid_arg "Indent.indent_string: nonpositive tab size";
  let columns = max 0 columns in
  let text =
    if unit.whitespace = 0x09 then
      let tabs = columns / tab_size in
      let spaces = columns mod tab_size in
      Text.init (tabs + spaces) (fun i -> if i < tabs then 0x09 else 0x20)
    else Text.init columns (fun _ -> unit.whitespace)
  in
  Result.get_ok text

let indent_unit =
  Facet.define ~compare_input:Text.equal ~compare:( = )
    ~combine:(fun values ->
      match resolve_unit values with
      | Ok unit -> unit
      | Error _ -> invalid_arg "Invalid indent unit")
    ()

let get_state_indent_unit state =
  get_indent_unit
    ~tab_size:(Editor_state.tab_size state)
    (Editor_state.facet state indent_unit)

let state_indent_string state ~columns =
  indent_string
    ~tab_size:(Editor_state.tab_size state)
    (Editor_state.facet state indent_unit)
    ~columns

let prefix_length predicate text start =
  let length = Text.length text in
  let rec scan index =
    if index < length && predicate (Text.get text index) then scan (index + 1)
    else index - start
  in
  scan start

let whitespace_length text = prefix_length Stream.is_whitespace_code_unit text 0

module Indent_context = struct
  type t = {
    state : Editor_state.t;
    tab_size : int;
    unit : int;
    override_indentation : (int -> int option) option;
    break_position : int option;
    double_break : bool;
  }

  type bias = Before | After
  type line = { text : Text.t; from : int }

  let create ?override_indentation ?simulate_break
      ?(simulate_double_break = false) state =
    let tab_size = Editor_state.tab_size state in
    {
      state;
      tab_size;
      unit = get_indent_unit ~tab_size (Editor_state.facet state indent_unit);
      override_indentation;
      break_position = simulate_break;
      double_break = simulate_double_break;
    }

  let state context = context.state
  let unit context = context.unit
  let indentation_override context = context.override_indentation

  let line_at ?(bias = After) context pos =
    let line = Doc.line_at (Editor_state.doc context.state) pos in
    match context.break_position with
    | Some at when line.from <= at && at <= line.to_ ->
        let offset = at - line.from in
        if context.double_break && at = pos then
          { text = Text.empty; from = pos }
        else if at < pos || (at = pos && bias = After) then
          { text = Text.sub line.text offset (line.to_ - at); from = at }
        else { text = Text.sub line.text 0 offset; from = line.from }
    | _ -> { text = line.text; from = line.from }

  let at_double_break context pos =
    context.double_break && context.break_position = Some pos

  let text_after_pos ?bias context pos =
    if at_double_break context pos then Text.empty
    else
      let { text; from } = line_at ?bias context pos in
      let start = pos - from in
      Text.sub text start (min 100 (Text.length text - start))

  let count_column ?to_ context text =
    Column.count_column ?to_ ~tab_size:context.tab_size text

  let leading_column context text =
    count_column ~to_:(whitespace_length text) context text

  let override context from =
    match context.override_indentation with
    | Some lookup -> (
        match lookup from with
        | Some columns when columns >= 0 -> Some columns
        | _ -> None)
    | None -> None

  let column ?bias context pos =
    let { text; from } = line_at ?bias context pos in
    let column = count_column ~to_:(pos - from) context text in
    match override context from with
    | Some indent -> column + indent - leading_column context text
    | None -> column

  let line_indent ?bias context pos =
    let { text; from } = line_at ?bias context pos in
    match override context from with
    | Some indent -> indent
    | None -> leading_column context text

  let simulated_break context =
    match context.break_position with Some 0 -> None | other -> other
end

type service_result = Defer | Inherit | Columns of int
type service = Indent_context.t -> int -> service_result

let indent_service = Facet.define_list ()

type tree_indent_context = {
  context : Indent_context.t;
  pos : int;
  stack : Tree.node_iterator;
}

let tree_node cx = cx.stack.node
let tree_text_after cx = Indent_context.text_after_pos cx.context cx.pos

let rec is_ancestor ancestor node =
  ancestor == node
  ||
  match Node.parent node with
  | Some parent -> is_ancestor ancestor parent
  | None -> false

let rec same_start_ancestor node =
  match Node.parent node with
  | Some parent when Node.from parent = Node.from node ->
      same_start_ancestor parent
  | _ -> node

let base_indent_for cx node =
  let doc = Editor_state.doc (Indent_context.state cx.context) in
  let rec reference_line pos =
    let start = (Doc.line_at doc pos).from in
    let at_break = same_start_ancestor (Node.resolve node start) in
    if is_ancestor at_break node then start
    else reference_line (Node.from at_break)
  in
  Indent_context.line_indent cx.context (reference_line (Node.from node))

let base_indent cx = base_indent_for cx (tree_node cx)
let indent_node_prop = Node_prop.create ()

let bracketed_aligned cx =
  let node = tree_node cx in
  match Node.child_after node (Node.from node) with
  | None -> None
  | Some opening ->
      let last = Node.last_child node in
      let from = Node.from opening and to_ = Node.to_ opening in
      let line =
        Doc.line_at (Editor_state.doc (Indent_context.state cx.context)) from
      in
      let line_end =
        match cx.context.break_position with
        | Some at when at > line.from -> min line.to_ at
        | _ -> line.to_
      in
      let rec find pos =
        match Node.child_after node pos with
        | Some next when not (Option.exists (fun n -> n == next) last) ->
            if Node_type.is_skipped (Node.node_type next) then
              find (Node.to_ next)
            else if Node.from next >= line_end then None
            else
              let spaces =
                prefix_length (( = ) 0x20) line.text (to_ - line.from)
              in
              Some (from, to_ + spaces)
        | _ -> None
      in
      find to_

let matches_at text offset pattern =
  let length = Text.length pattern in
  let rec matching index =
    index = length
    || Text.get text (offset + index) = Text.get pattern index
       && matching (index + 1)
  in
  length > 0 && length <= Text.length text - offset && matching 0

let delimited_strategy ~align ~units ?closing ?closed_at cx =
  let after = tree_text_after cx in
  let space = whitespace_length after in
  let closed =
    Option.exists (matches_at after space) closing
    || closed_at = Some (cx.pos + space)
  in
  match if align then bracketed_aligned cx else None with
  | Some (from, to_) ->
      Indent_context.column cx.context (if closed then from else to_)
  | None ->
      base_indent cx
      + if closed then 0 else Indent_context.unit cx.context * units

let node_strategy node =
  match Node.prop node indent_node_prop with
  | Some strategy -> Some strategy
  | None -> (
      let closing_names =
        Option.bind (Node.first_child node) (fun first ->
            Node.prop first Node_prop.closed_by)
      in
      match closing_names with
      | Some names ->
          let closed_at =
            match Node.last_child node with
            | Some last when List.mem (Node.name last) names ->
                Some (Node.from last)
            | _ -> None
          in
          Some
            (fun cx ->
              let closed_at =
                if Indent_context.at_double_break cx.context cx.pos then None
                else closed_at
              in
              Some (delimited_strategy ~align:true ~units:1 ?closed_at cx))
      | None ->
          if Option.is_none (Node.parent node) then Some (fun _ -> Some 0)
          else None)

let rec indent_for stack context pos =
  match stack with
  | None -> Some 0
  | Some (stack : Tree.node_iterator) -> (
      match node_strategy stack.node with
      | None -> indent_for (stack.next ()) context pos
      | Some strategy -> strategy { context; pos; stack })

module Tree_indent_context = struct
  type t = tree_indent_context

  let context cx = cx.context
  let pos cx = cx.pos
  let node = tree_node
  let text_after = tree_text_after
  let base_indent = base_indent
  let base_indent_for = base_indent_for
  let continue cx = indent_for (cx.stack.next ()) cx.context cx.pos
end

type strategy = Tree_indent_context.t -> int option

let delimited_indent ?(align = true) ?(units = 1) ~closing () cx =
  Some (delimited_strategy ~align ~units ~closing cx)

let flat_indent cx = Some (base_indent cx)

let continued_indent ?except ?(units = 1) () cx =
  let excepted =
    Option.exists (fun matches -> matches (tree_text_after cx)) except
  in
  Some
    (base_indent cx
    + if excepted then 0 else units * Indent_context.unit cx.context)

let syntax_indentation context tree pos =
  let stack = Tree.resolve_stack tree pos in
  let inner =
    Node.enter_unfinished_nodes_before
      (Node.resolve (Tree.resolve_inner ~side:Tree.Left tree pos) pos)
      pos
  in
  let from = Node.from stack.node and to_ = Node.to_ stack.node in
  let node_type = Node.node_type stack.node in
  let stack =
    if inner == stack.node then stack
    else
      (* Walk the extra ancestors from inner to outer, and link them in the
         original order ahead of the resolved stack. *)
      let rec collect reversed = function
        | Some node
          when Node.from node >= from
               && Node.to_ node <= to_
               && (Node.from node <> from || Node.node_type node != node_type)
          ->
            collect (node :: reversed) (Node.parent node)
        | _ -> reversed
      in
      List.fold_left
        (fun stack node -> { Tree.node; next = (fun () -> Some stack) })
        stack (collect [] (Some inner))
  in
  indent_for (Some stack) context pos

let get_indentation ?tree context pos =
  let state = Indent_context.state context in
  let services = Editor_state.facet state indent_service in
  let rec find = function
    | [] ->
        let tree =
          match tree with
          | Some provide -> provide ()
          | None -> Language.syntax_tree state
        in
        if Tree.length tree >= pos then syntax_indentation context tree pos
        else None
    | service :: rest -> (
        match service context pos with
        | Defer -> find rest
        | Inherit -> None
        | Columns columns -> Some columns)
  in
  find services

let get_indentation_at ?tree state pos =
  get_indentation ?tree (Indent_context.create state) pos

let indentation_change (line : Doc.line) length normalized =
  if Text.equal (Text.sub line.text 0 length) normalized then None
  else
    Some
      (Change_set.Edit
         {
           from = line.from;
           to_ = Some (line.from + length);
           insert = Some (Change_set.String normalized);
         })

let indent_range ?tree state ~from ~to_ =
  let doc = Editor_state.doc state in
  let tree =
    Option.map
      (fun provide ->
        let tree = lazy (provide ()) in
        fun () -> Lazy.force tree)
      tree
  in
  let updated = Hashtbl.create 16 in
  let context =
    Indent_context.create ~override_indentation:(Hashtbl.find_opt updated) state
  in
  let unit = Editor_state.facet state indent_unit in
  let render = indent_string ~tab_size:context.tab_size unit in
  let rec collect changes pos =
    if pos > to_ then List.rev changes
    else
      let line = Doc.line_at doc pos in
      let changes =
        match get_indentation ?tree context line.from with
        | None -> changes
        | Some indent -> (
            let length = whitespace_length line.text in
            let indent = if length = Text.length line.text then 0 else indent in
            match indentation_change line length (render ~columns:indent) with
            | None -> changes
            | Some change ->
                Hashtbl.replace updated line.from indent;
                change :: changes)
      in
      collect changes (line.to_ + 1)
  in
  Editor_state.changes state (Change_set.Specs (collect [] from))

let indent_on_input_rule = Editor_state.Language_data.indent_on_input
let dont_indent_beyond = 200

let input_filter tr =
  let unchanged = Editor_state.Transaction tr in
  if
    (not (Transaction.doc_changed tr))
    || not
         (Transaction.is_user_event tr "input.type"
         || Transaction.is_user_event tr "input.complete")
  then unchanged
  else
    let main_head selection = Selection_range.head (Selection.main selection) in
    let start = Transaction.start_state tr in
    let rules =
      Editor_state.language_data_at start indent_on_input_rule
        (main_head (Editor_state.selection start))
    in
    match rules with
    | [] -> unchanged
    | rules -> (
        let doc = Transaction.new_doc tr in
        let head = main_head (Transaction.new_selection tr) in
        let line_start = (Doc.line_bounds_at doc head).from in
        if head - line_start > dont_indent_beyond then unchanged
        else
          let prefix = Doc.slice_string doc ~from:line_start ~to_:head () in
          if not (List.exists (fun rule -> rule prefix) rules) then unchanged
          else
            let state = Transaction.state tr in
            let context = Indent_context.create state in
            let rec collect changes last = function
              | [] -> List.rev changes
              | range :: rest ->
                  let line = Doc.line_at doc (Selection_range.head range) in
                  if line.from = last then collect changes last rest
                  else
                    let change =
                      Option.bind (get_indentation context line.from)
                        (fun columns ->
                          indentation_change line
                            (whitespace_length line.text)
                            (state_indent_string state ~columns))
                    in
                    let changes =
                      match change with
                      | Some change -> change :: changes
                      | None -> changes
                    in
                    collect changes line.from rest
            in
            let selection = Editor_state.selection state in
            match collect [] (-1) (Selection.ranges selection) with
            | [] -> unchanged
            | changes ->
                Editor_state.Specs
                  [
                    Transaction.as_spec tr;
                    Transaction.spec ~changes:(Change_set.Specs changes)
                      ~sequential:true ();
                  ])

let indent_on_input () = Facet.of_ Editor_state.transaction_filter input_filter
