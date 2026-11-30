(* Based on CodeMirror language.ts, release 6.13.1, by Marijn Haverbeke and
   contributors (MIT). *)
module Description = struct
  module type Text = sig
    type t

    val equal : t -> t -> bool
    val lowercase : t -> t
    val length : t -> int
    val code_unit_at : t -> int -> int
    val sub : t -> int -> int -> t
    val index_of : t -> needle:t -> int option
  end

  module type Async = sig
    type 'a t

    val return : 'a -> 'a t
    val map : ('a -> 'b) -> 'a t -> 'b t
  end

  module Make (Text : Text) (Async : Async) = struct
    type filename_matcher = Text.t -> bool

    type ('support, 'error) source =
      | Ready of 'support
      | Load of {
          load : unit -> ('support, 'error) result Async.t;
          support : 'support option;
        }

    type ('support, 'error) t = {
      name : Text.t;
      aliases : Text.t list;
      extensions : Text.t list;
      filename : filename_matcher option;
      fetch : unit -> ('support, 'error) result Async.t;
      mutable support : 'support option;
      mutable loading : ('support, 'error) result Async.t option;
    }

    let create ~name ?(aliases = []) ?(extensions = []) ?filename source =
      let fetch, support =
        match source with
        | Ready support -> ((fun () -> Async.return (Ok support)), Some support)
        | Load { load; support } -> (load, support)
      in
      let aliases = List.map Text.lowercase (aliases @ [ name ]) in
      { name; aliases; extensions; filename; fetch; support; loading = None }

    let name d = d.name
    let aliases d = d.aliases
    let extensions d = d.extensions
    let filename d = d.filename
    let support d = d.support
    let set_support d support = d.support <- support

    let load d =
      match d.loading with
      | Some loading -> loading
      | None ->
          let failed = ref false in
          let loading =
            Async.map
              (function
                | Ok support as result ->
                    d.support <- Some support;
                    result
                | Error _ as result ->
                    failed := true;
                    d.loading <- None;
                    result)
              (d.fetch ())
          in
          (* [map] can run inline, so avoid caching an already-failed load. *)
          if not !failed then d.loading <- Some loading;
          loading

    let extension filename =
      let length = Text.length filename in
      let rec find index =
        if index < 0 then None
        else if Text.code_unit_at filename index <> 0x2e then find (index - 1)
        else if index = length - 1 then None
        else Some (Text.sub filename (index + 1) (length - index - 1))
      in
      find (length - 1)

    let match_filename descriptions filename =
      match
        List.find_opt
          (fun d ->
            Option.fold ~none:false ~some:(fun test -> test filename) d.filename)
          descriptions
      with
      | Some _ as matched -> matched
      | None ->
          Option.bind (extension filename) (fun ext ->
              List.find_opt
                (fun d -> List.exists (Text.equal ext) d.extensions)
                descriptions)

    let is_non_word_at text index =
      (* In JavaScript, /\w/.test(undefined) is true at a missing neighbor. *)
      if index < 0 || index >= Text.length text then false
      else
        let code = Text.code_unit_at text index in
        not
          ((code >= 0x30 && code <= 0x39)
          || (code >= 0x41 && code <= 0x5a)
          || code = 0x5f
          || (code >= 0x61 && code <= 0x7a))

    let fuzzy_match name alias =
      match Text.index_of name ~needle:alias with
      | None -> false
      | Some index ->
          let length = Text.length alias in
          length > 2
          || is_non_word_at name (index - 1)
             && is_non_word_at name (index + length)

    let match_language_name ?(fuzzy = true) descriptions name =
      let name = Text.lowercase name in
      match
        List.find_opt
          (fun d -> List.exists (Text.equal name) d.aliases)
          descriptions
      with
      | None when fuzzy ->
          List.find_opt
            (fun d -> List.exists (fuzzy_match name) d.aliases)
            descriptions
      | matched -> matched
  end
end

module State = Codemirror_ml_state
open Lezer_common

module Data = struct
  module Values = State.Editor_state.Language_data

  type 'a key = 'a Values.key
  type t = Values.value list

  type block_comment = Values.block_comment = {
    opening : State.Utf16.t;
    closing : State.Utf16.t;
  }

  type comment_tokens = Values.comment_tokens = {
    line : State.Utf16.t option;
    block : block_comment option;
  }

  type close_brackets = {
    brackets : State.Utf16.t list option;
    before : State.Utf16.t option;
    string_prefixes : State.Utf16.t list option;
  }

  let key = State.Typed_key.create
  let word_chars = Values.word_chars
  let comment_tokens = Values.comment_tokens
  let close_brackets : close_brackets key = key ()
  let bracket_matching_structural_only : bool key = key ()
  let empty = []

  let set key value data =
    Values.Value (key, value)
    :: List.filter
         (fun (Values.Value (other, _)) ->
           Option.is_none (State.Typed_key.equal key other))
         data

  let get (type a) (key : a key) data =
    let project (Values.Value (other, value)) : a option =
      match State.Typed_key.equal key other with
      | Some State.Typed_key.Refl -> Some value
      | None -> None
    in
    List.find_map project data

  let of_values values = values

  let combine ?base contributions =
    match base with
    | None -> contributions
    | Some base -> contributions @ [ base ]

  let get_all key = List.filter_map (get key)
end

type data_facet = (Data.t, Data.t list) State.Facet.t

let define_language_facet ?base () =
  State.Facet.define ~combine:(Data.combine ?base) ~compare:(List.equal ( == ))
    ()

let language_data_prop = Node_prop.create ()

type sublanguage_kind = Extend | Replace

type sublanguage = {
  kind : sublanguage_kind;
  test : Tree.Syntax_node.t -> State.Editor_state.t -> bool;
  facet : data_facet;
}

let sublanguage_prop = Node_prop.create ()

type t = {
  data : data_facet;
  parser : Parser.t;
  name : string;
  allows_nesting : bool;
  extension : State.Extension.t Lazy.t;
}

type language_state = { context : Parse_context.t; tree : Tree.t }

let read_tree context = { context; tree = Parse_context.tree context }
let set_state = State.State_effect.define ()
let default_apply_budget_ms = 20.

let parse_apply_budget =
  State.Facet.define
    ~combine:(function [] -> default_apply_budget_ms | first :: _ -> first)
    ()

let initial_viewport = 3_000

let parse_clock =
  State.Facet.define
    ~combine:(function [] -> Language_clock.now_ms | first :: _ -> first)
    ()

let init active state =
  let language = Option.get (State.Editor_state.facet state active) in
  let upto =
    min initial_viewport (State.Text.length (State.Editor_state.doc state))
  in
  let clock_ms = State.Editor_state.facet state parse_clock in
  let context =
    Parse_context.create ~clock_ms language.parser state
      ~viewport:(Range.make ~from:0 ~to_:upto)
  in
  if not (Parse_context.work_for ~upto context
    ~timeout_ms:(State.Editor_state.facet state parse_apply_budget)) then
    Parse_context.take_tree context;
  read_tree context

let apply value tr =
  let context = value.context in
  if
    (not (State.Transaction.doc_changed tr))
    && value.tree == Parse_context.tree context
  then value
  else
    let changes = State.Transaction.changes tr in
    let next =
      Parse_context.changes context
        (State.Change_set.desc changes)
        (State.Transaction.state tr)
    in
    let length =
      State.Text.length
        (State.Editor_state.doc (State.Transaction.start_state tr))
    in
    let upto =
      if Parse_context.tree_length context = length then None
      else
        Some
          (max
             (State.Change_set.map_pos changes
                (Parse_context.tree_length context))
             (Parse_context.viewport next).to_)
    in
    let budget =
      State.Editor_state.facet (State.Transaction.start_state tr)
        parse_apply_budget
    in
    if budget <= 0. then Parse_context.take_tree next
    else if not (Parse_context.work_for ?upto next ~timeout_ms:budget) then
      Parse_context.take_tree next;
    read_tree next

let language, language_state =
  let field = ref None in
  let enables active =
    let same_language start next =
      Option.equal ( == )
        (State.Editor_state.facet start active)
        (State.Editor_state.facet next active)
      && State.Editor_state.facet start parse_clock
         == State.Editor_state.facet next parse_clock
      && State.Editor_state.facet start parse_apply_budget
         = State.Editor_state.facet next parse_apply_budget
    in
    let update value tr =
      match
        List.find_map
          (State.State_effect.get set_state)
          (State.Transaction.effects tr)
      with
      | Some value -> value
      | None ->
          let next = State.Transaction.state tr in
          if same_language (State.Transaction.start_state tr) next then
            apply value tr
          else init active next
    in
    let state = State.State_field.define ~create:(init active) ~update () in
    field := Some state;
    State.State_field.extension state
  in
  let active =
    State.Facet.define
      ~combine:(function [] -> None | first :: _ -> Some first)
      ~compare:(Option.equal ( == )) ~enables ()
  in
  (active, Option.get !field)

let language_state_opt state = State.Editor_state.field_opt state language_state

let syntax_tree state =
  match language_state_opt state with
  | Some field -> field.tree
  | None -> Tree.empty

(* CodeMirror Language, matchbrackets.ts (MIT, see LICENSE). *)
let bracket_matching_handle = Lezer_common.Node_prop.create ()

let parse_context state =
  Option.map (fun field -> field.context) (language_state_opt state)

let ensure_syntax_tree ?(timeout_ms = 50.) state upto =
  match parse_context state with
  | None -> None
  | Some context ->
      let previous = Parse_context.viewport context in
      ignore
        (Parse_context.update_viewport context (Range.make ~from:0 ~to_:upto));
      Fun.protect
        ~finally:(fun () ->
          ignore (Parse_context.update_viewport context previous))
        (fun () ->
          if
            Parse_context.is_done context upto
            || Parse_context.work_for ~upto context ~timeout_ms
          then Some (Parse_context.tree context)
          else None)

let syntax_tree_available ?upto state =
  match parse_context state with
  | None -> false
  | Some context ->
      let upto =
        match upto with
        | Some pos -> pos
        | None -> State.Text.length (State.Editor_state.doc state)
      in
      Parse_context.is_done context upto

let force_parsing ?(timeout_ms = 100.) ~dispatch state upto =
  let result = ensure_syntax_tree ~timeout_ms state upto in
  if not (Option.exists (fun tree -> tree == syntax_tree state) result) then
    dispatch (State.Transaction.spec ());
  Option.is_some result

let top_search_mode = Tree.mode ~exclude_buffers:true ~enter_bracketed:true ()

let tree_side = function
  | State.Editor_state.Language_data.Before -> Tree.Left
  | At -> Tree.Neutral
  | After -> Tree.Right

let top_node_at state pos side =
  let module Node = Tree.Syntax_node in
  let top = Tree.top_node (syntax_tree state) in
  match State.Editor_state.facet state language with
  | Some lang when not lang.allows_nesting -> top
  | _ ->
      let rec search top node =
        let top =
          if Node_type.is_top (Node.node_type node) then node else top
        in
        match Node.enter node pos ~side ~mode:top_search_mode with
        | Some child -> search top child
        | None -> top
      in
      search top top

let data_at state pos side =
  let side = tree_side side in
  let module Node = Tree.Syntax_node in
  let top = top_node_at state pos side in
  match Node.prop top language_data_prop with
  | None -> []
  | Some facet -> (
      let base = State.Editor_state.facet state facet in
      match Node.prop top sublanguage_prop with
      | None | Some [] -> base
      | Some sublanguages -> (
          let inner = Node.resolve ~side top (pos - Node.from top) in
          match
            List.find_opt (fun sub -> sub.test inner state) sublanguages
          with
          | None -> base
          | Some sub -> (
              let data = State.Editor_state.facet state sub.facet in
              match sub.kind with Replace -> data | Extend -> data @ base)))

let create ?(name = "") ?(extra_extensions = []) ?(allows_nesting = true) data
    parser =
  let data_provider =
    State.Facet.of_ State.Editor_state.language_data data_at
  in
  let rec self =
    {
      data;
      parser;
      name;
      allows_nesting;
      extension =
        lazy
          (State.Extension.group
             (State.Facet.of_ language self :: data_provider :: extra_extensions));
    }
  in
  self

let data lang = lang.data
let parser lang = lang.parser
let name lang = lang.name
let extension lang = Lazy.force lang.extension
let allows_nesting lang = lang.allows_nesting

let is_active_at ?(side = State.Editor_state.Language_data.Before) lang state
    pos =
  let top = top_node_at state pos (tree_side side) in
  Option.exists
    (fun facet -> facet == lang.data)
    (Tree.Syntax_node.prop top language_data_prop)

let find_regions lang state =
  match State.Editor_state.facet state language with
  | Some active when active.data == lang.data ->
      [
        Range.make ~from:0
          ~to_:(State.Text.length (State.Editor_state.doc state));
      ]
  | None | Some { allows_nesting = false; _ } -> []
  | Some _ ->
      let has_data tree =
        Option.exists
          (fun facet -> facet == lang.data)
          (Tree.prop tree language_data_prop)
      in
      let rec explore regions tree from =
        if has_data tree then
          Range.make ~from ~to_:(from + Tree.length tree) :: regions
        else
          match Tree.prop tree Tree.mounted with
          | Some mount when has_data mount.tree -> (
              match mount.overlay with
              | None ->
                  Range.make ~from ~to_:(from + Tree.length tree) :: regions
              | Some ranges ->
                  List.fold_left
                    (fun regions (r : Range.t) ->
                      Range.make ~from:(r.from + from) ~to_:(r.to_ + from)
                      :: regions)
                    regions ranges)
          | Some { overlay = Some (first :: _); tree = mounted; _ } ->
              let nested = explore regions mounted (first.from + from) in
              if nested != regions then nested
              else explore_children regions tree from
          | _ -> explore_children regions tree from
      and explore_children regions tree from =
        let rec visit regions i =
          if i = Tree.child_count tree then regions
          else
            let offset, child = Tree.child tree i in
            let regions =
              match child with
              | Tree.Node child -> explore regions child (from + offset)
              | Tree.Buffer _ -> regions
            in
            visit regions (i + 1)
        in
        visit regions 0
      in
      List.rev (explore [] (syntax_tree state) 0)

module Support = struct
  type language = t

  type t = {
    language : language;
    support : State.Extension.t;
    extension : State.Extension.t;
  }

  let create ?(support = State.Extension.empty) language =
    {
      language;
      support;
      extension = State.Extension.group [ extension language; support ];
    }

  let language bundle = bundle.language
  let support bundle = bundle.support
  let extension bundle = bundle.extension
end

module Lr_language = struct
  module Lr = Lezer_lr.Parse

  type language = t
  type 'context t = { language : language; parser : 'context Lr.t }

  let create_from_data ?name data parser =
    {
      language =
        create ?name ~allows_nesting:(Lr.has_wrappers parser) data
          (Lr.as_parser parser);
      parser;
    }

  let define ?name ?language_data parser =
    let data = define_language_facet ?base:language_data () in
    let source =
      Node_prop.add language_data_prop (fun node ->
          if Node_type.is_top node then Some data else None)
    in
    create_from_data ?name data (Lr.configure ~props:[ source ] parser)

  let configure ?name:next_name ?props ?top ?tokenizers ?specializers
      ?context_tracker ?dialect ?strict ?wrap ?buffer_length lang =
    let name =
      match next_name with
      | Some name when name <> "" -> name
      | _ -> name lang.language
    in
    create_from_data ~name lang.language.data
      (Lr.configure ?props ?top ?tokenizers ?specializers ?context_tracker
         ?dialect ?strict ?wrap ?buffer_length lang.parser)

  let language lang = lang.language
  let parser lang = lang.parser
end

module Parse_worker = struct
  type idle_deadline = { time_remaining_ms : unit -> float }

  type host = {
    state : unit -> State.Editor_state.t;
    viewport : unit -> Range.t;
    has_focus : unit -> bool;
    now_ms : unit -> float;
    input_pending : (unit -> bool) option;
    schedule_idle :
      min_pause_ms:float ->
      max_pause_ms:float ->
      (idle_deadline option -> unit) ->
      unit ->
      unit;
    dispatch : State.Transaction.spec -> unit;
    report_error : exn -> unit;
  }

  type t = {
    host : host;
    readiness_target : t option ref;
    mutable working : (unit -> unit) option;
    mutable work_scheduled : int;
    mutable chunk_end : float;
    mutable chunk_budget : float;
    mutable destroyed : bool;
  }

  let min_slice_ms = 25.
  let slice_ms = 100.
  let min_pause_ms = 100.
  let max_pause_ms = 500.
  let chunk_budget_ms = 3_000.
  let chunk_time_ms = 30_000.
  let change_bonus_ms = 50.
  let max_parse_ahead = 100_000

  let rec schedule_work t =
    if (not t.destroyed) && Option.is_none t.working then
      let state = t.host.state () in
      match language_state_opt state with
      | None -> ()
      | Some field ->
          let length = State.Text.length (State.Editor_state.doc state) in
          if
            field.tree != Parse_context.tree field.context
            || not (Parse_context.is_done field.context length)
          then
            t.working <-
              Some (t.host.schedule_idle ~min_pause_ms ~max_pause_ms (work t))

  and work t deadline =
    t.working <- None;
    if not t.destroyed then (
      let now = t.host.now_ms () in
      if t.chunk_end < now && (t.chunk_end < 0. || t.host.has_focus ()) then (
        t.chunk_end <- now +. chunk_time_ms;
        t.chunk_budget <- chunk_budget_ms);
      if t.chunk_budget > 0. then
        let state = t.host.state () in
        let vp_to = (t.host.viewport ()).to_ in
        match language_state_opt state with
        | None -> ()
        | Some field ->
            let context = field.context in
            let max_pos = vp_to + max_parse_ahead in
            if
              field.tree != Parse_context.tree context
              || not (Parse_context.is_done context max_pos)
            then (
              let idle_budget =
                match (deadline, t.host.input_pending) with
                | Some idle, None ->
                    max min_slice_ms (idle.time_remaining_ms () -. 5.)
                | _ -> infinity
              in
              let end_time =
                t.host.now_ms ()
                +. min t.chunk_budget (min slice_ms idle_budget)
              in
              let length = State.Text.length (State.Editor_state.doc state) in
              let viewport_first =
                Parse_context.tree_length context < vp_to
                && length - vp_to > 1_000
              in
              let upto = if viewport_first then vp_to else max_pos in
              let done_ =
                Parse_context.work ~upto context ~stop:(fun () ->
                    Option.exists
                      (fun pending -> pending ())
                      t.host.input_pending
                    || t.host.now_ms () > end_time)
              in
              t.chunk_budget <- t.chunk_budget -. (t.host.now_ms () -. now);
              if done_ || t.chunk_budget <= 0. then (
                Parse_context.take_tree context;
                t.host.dispatch
                  (State.Transaction.spec
                     ~effects:
                       [ State.State_effect.of_ set_state (read_tree context) ]
                     ()));
              if t.chunk_budget > 0. && not (done_ && not viewport_first) then
                schedule_work t;
              check_async_schedule t context))

  and check_async_schedule t context =
    match Parse_context.take_readiness context with
    | [] -> ()
    | pending ->
        t.work_scheduled <- t.work_scheduled + 1;
        (* A loader may outlive the editor. Its completion only retains this
           cell, which is cleared when the worker is destroyed. *)
        let target = t.readiness_target in
        let remaining = ref (List.length pending) in
        let settled = ref false in
        let finish result =
          settled := true;
          match !target with
          | None -> ()
          | Some t -> (
              t.work_scheduled <- t.work_scheduled - 1;
              match result with
              | Ok () -> schedule_work t
              | Error error -> t.host.report_error error)
        in
        let subscribe readiness =
          let called = ref false in
          let completed result =
            if (not !called) && not !settled then (
              called := true;
              match result with
              | Error _ -> finish result
              | Ok () ->
                  decr remaining;
                  if !remaining = 0 then finish result)
          in
          match readiness completed with
          | () -> ()
          | exception error -> completed (Error error)
        in
        List.iter subscribe pending

  let create host =
    let readiness_target = ref None in
    let t =
      {
        host;
        readiness_target;
        working = None;
        work_scheduled = 0;
        chunk_end = -1.;
        chunk_budget = -1.;
        destroyed = false;
      }
    in
    readiness_target := Some t;
    schedule_work t;
    t

  let update t ~doc_changed ~selection_set =
    if not t.destroyed then
      match parse_context (t.host.state ()) with
      | None ->
          let working = t.working in
          t.working <- None;
          Option.iter (fun cancel -> cancel ()) working
      | Some context ->
          let viewport = t.host.viewport () in
          if
            Parse_context.update_viewport context viewport
            || viewport.to_ > Parse_context.tree_length context
          then schedule_work t;
          if doc_changed || selection_set then (
            if t.host.has_focus () then
              t.chunk_budget <- t.chunk_budget +. change_bonus_ms;
            schedule_work t);
          check_async_schedule t context

  let focus = schedule_work

  let destroy t =
    if not t.destroyed then (
      t.destroyed <- true;
      t.readiness_target := None;
      let working = t.working in
      t.working <- None;
      Option.iter (fun cancel -> cancel ()) working)

  let is_running t =
    (not t.destroyed) && (Option.is_some t.working || t.work_scheduled > 0)
end
