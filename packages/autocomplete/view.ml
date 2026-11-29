(* Adapted from CodeMirror autocomplete 6.20.4 (MIT).
   Copyright (C) 2018-2021 by Marijn Haverbeke <marijn@haverbeke.berlin> and others. *)

module Editor = Codemirror_ml_state
module Host_view = Codemirror_ml_view
module Editor_view = Host_view.Editor_view
module Keymap = Host_view.Keymap
module Event = Host_view.View_event
module Update = Host_view.View_update
open Completion

type command = Editor_view.t -> bool

let completion_status = State.completion_status
let current_completions = State.current_completions
let selected_completion = State.selected_completion
let selected_completion_index = State.selected_completion_index
let set_selected_completion = State.set_selected_completion

let dispatch view specs =
  match Editor_view.dispatch_specs view specs with
  | Ok () -> true
  | Error _ -> false

let dispatch_effect view entry =
  dispatch view [ Editor.Transaction.spec ~effects:[ entry ] () ]

let start_completion view =
  Option.is_some (State.get (Editor_view.state view))
  && dispatch_effect view (Editor.State_effect.of_ start_effect Explicit)

let close_completion view =
  Option.fold ~none:false ~some:State.has_active
    (State.get (Editor_view.state view))
  && dispatch_effect view (Editor.State_effect.of_ close_effect ())

let option_source state (option : (_, _, _) State.ranked) =
  match
    Option.bind (State.get state) (fun field ->
        State.find_source field option.source)
  with
  | Some { value = State.Ready ready; _ } -> Some ready
  | _ -> None

let apply view state (option : (_, _, _) State.ranked) =
  match option_source state option with
  | None -> false
  | Some ready ->
      let from, to_ = State.active_range ready in
      let inserted = ref true in
      State.apply_to_range ~view
        ~insert:(fun text ~from ~to_ ~picked ->
          inserted :=
            dispatch view (insert_editor_text ~picked state text ~from ~to_))
        option.completion ~from ~to_;
      !inserted

let apply_option view ~index =
  let state = Editor_view.state view in
  match State.dialog state with
  | Some dialog when index >= 0 && index < Array.length dialog.options ->
      apply view state dialog.options.(index)
  | _ -> false

let interact view state =
  match State.dialog state with
  | Some dialog
    when (not dialog.disabled)
         && Editor_view.now_ms view -. dialog.opened_at
            >= (Config.get state).interaction_delay ->
      Some dialog
  | _ -> None

let accept_completion view =
  let state = Editor_view.state view in
  if Editor.Editor_state.read_only state then false
  else
    match interact view state with
    | Some { selected = Some index; options; _ } ->
        apply view state options.(index)
    | _ -> false

type movement = Option | Page

let move_completion_selection ~forward ?(by = Option) () view =
  let state = Editor_view.state view in
  match interact view state with
  | None -> false
  | Some dialog ->
      let last = Array.length dialog.options - 1 in
      let selected =
        match dialog.selected with
        | None -> if forward then 0 else last
        | Some index ->
            let step = if by = Page then Tooltip.page_step view dialog else 1 in
            let next = if forward then index + step else index - step in
            if next < 0 then if by = Page then 0 else last
            else if next > last then if by = Page then last else 0
            else next
      in
      dispatch_effect view (set_selected_completion selected)

let commit_characters view event =
  let state = Editor_view.state view in
  let modifiers = event.Keymap.modifiers in
  let windows_altgr =
    modifiers.alt && Editor_view.keyboard_platform view = Keymap.Windows
  in
  if (not modifiers.meta) && ((not modifiers.ctrl) || windows_altgr) then
    match State.dialog state with
    | Some { disabled = false; selected = Some index; options; _ } -> (
        let option = options.(index) in
        (* Normalized key names use WTF-8. Preserve an isolated surrogate key
           while rejecting names with more than a single UTF-16 code unit. *)
        let key = Keymap.key_name event.key in
        let code_unit =
          match Editor.Utf16.of_utf8_result key with
          | Ok units when Editor.Utf16.length units = 1 ->
              Some (Editor.Utf16.get units 0)
          | Error _ when String.length key = 3 && Char.code key.[0] = 0xed ->
              let a = Char.code key.[1] and b = Char.code key.[2] in
              if a >= 0xa0 && a < 0xc0 && b >= 0x80 && b < 0xc0 then
                Some (0xd000 lor ((a land 0x3f) lsl 6) lor (b land 0x3f))
              else None
          | _ -> None
        in
        match (code_unit, option_source state option) with
        | Some code, Some ready ->
            let chars =
              effective_commit_characters option.completion
                (State.active_result ready)
            in
            if
              List.exists
                (fun text -> Array.length text = 1 && text.(0) = code)
                chars
            then ignore (apply view state option)
        | _ -> ())
    | _ -> ()

type key_binding = { key : string option; mac : string option; run : command }

let completion_keymap =
  let bind key run = { key = Some key; mac = None; run } in
  let mac key = { key = None; mac = Some key; run = start_completion } in
  [
    bind "Ctrl-Space" start_completion;
    mac "Alt-`";
    mac "Alt-i";
    bind "Escape" close_completion;
    bind "ArrowDown" (move_completion_selection ~forward:true ());
    bind "ArrowUp" (move_completion_selection ~forward:false ());
    bind "PageDown" (move_completion_selection ~forward:true ~by:Page ());
    bind "PageUp" (move_completion_selection ~forward:false ~by:Page ());
    bind "Enter" accept_completion;
  ]

let compile_keymap platform bindings =
  let parse text =
    match Keymap.parse_shortcut text with
    | Ok shortcut -> shortcut
    | Error _ -> invalid_arg ("Invalid completion shortcut " ^ text)
  in
  let commands = Hashtbl.create (List.length bindings) in
  let compiled =
    List.mapi
      (fun index binding ->
        let id = string_of_int index in
        Hashtbl.add commands id binding.run;
        Keymap.binding
          ?key:(Option.map parse binding.key)
          ?mac:(Option.map parse binding.mac)
          ~run:id ())
      bindings
  in
  match Keymap.compile ~platform compiled with
  | Error (Keymap.Prefix_conflict prefix) ->
      invalid_arg ("Conflicting autocomplete shortcut " ^ prefix)
  | Ok keymap -> (keymap, commands)

let keymap bindings =
  let run (keymap, commands, context, editor) view event =
    match Event.get Event.keyboard event with
    | None -> false
    | Some event ->
        let result =
          Keymap.dispatch keymap context ~now_ms:(Editor_view.now_ms view)
            ~editor event ~run:(fun id _ ->
              if (Hashtbl.find commands id) view then Keymap.Handled
              else Keymap.Pass)
        in
        result.prevent_default
  in
  let spec =
    {
      Host_view.View_plugin.default_spec with
      event_handlers = [ ("keydown", run) ];
    }
  in
  Editor_view.Plugin.extension
    (Editor_view.Plugin.define ~spec (fun view () ->
         let keymap, commands =
           compile_keymap (Editor_view.keyboard_platform view) bindings
         in
         (keymap, commands, Keymap.create_context (), Keymap.create_editor_id ())))

type composition = Idle | Started | Changed | Changed_and_moved

type query = {
  id : int;
  activation : activation;
  time : float;
  pos : int;
  mutable listeners : (unit -> unit) list option;
  mutable abort_on_doc_change : bool;
  mutable updates : Editor.Transaction.t list;
  mutable update_count : int;
  mutable answer : editor_result option option;
}

type runner = {
  view : Editor_view.t;
  mutable stopped : bool;
  mutable composing : composition;
  mutable running : query list;
  by_id : (int, query) Hashtbl.t;
  mutable waiting : int;
  mutable pending_start : bool;
  mutable cancel_update : (unit -> unit) option;
  mutable cancel_accept : (unit -> unit) option;
}

let live runner =
  (not runner.stopped) && not (Editor_view.destroyed runner.view)

let state runner = Editor_view.state runner.view
let now runner = Editor_view.now_ms runner.view
let settings runner = Config.get (state runner)

let schedule runner delay callback =
  Editor_view.set_timeout runner.view ~delay_ms:(max 0. delay) (fun () ->
      if live runner then callback ())

let cancel_update runner =
  Option.iter (fun cancel -> cancel ()) runner.cancel_update;
  runner.cancel_update <- None

let cancel_accept runner =
  Option.iter (fun cancel -> cancel ()) runner.cancel_accept;
  runner.cancel_accept <- None

let remove runner query =
  Hashtbl.remove runner.by_id query.id;
  if Option.is_none query.answer then runner.waiting <- runner.waiting - 1

let abort runner query =
  remove runner query;
  let listeners = query.listeners in
  query.listeners <- None;
  query.updates <- [];
  Option.iter
    (fun listeners ->
      List.iter
        (fun listener ->
          try listener ()
          with exn ->
            Editor_view.log_exception runner.view "completion abort" exn)
        (List.rev listeners))
    listeners

let awaiting runner (source : State.active_source) =
  match source.value with
  | Pending _ -> not (Hashtbl.mem runner.by_id (source_id source.source))
  | Inactive | Ready _ -> false

let rec start_query runner (entry : State.active_source) =
  match entry.value with
  | Inactive | Ready _ -> ()
  | Pending activation -> (
      let state = state runner in
      let pos = cursor state in
      let id = source_id entry.source in
      let query =
        {
          id;
          activation;
          time = now runner;
          pos;
          listeners = Some [];
          abort_on_doc_change = false;
          updates = [];
          update_count = 0;
          answer = None;
        }
      in
      runner.running <- query :: runner.running;
      Hashtbl.replace runner.by_id id query;
      runner.waiting <- runner.waiting + 1;
      let context =
        {
          state;
          pos;
          activation;
          view = Some runner.view;
          aborted = (fun () -> Option.is_none query.listeners);
          on_abort =
            (fun ~on_doc_change handler ->
              match query.listeners with
              | None -> ()
              | Some listeners ->
                  query.abort_on_doc_change <-
                    query.abort_on_doc_change || on_doc_change;
                  query.listeners <- Some (handler :: listeners));
        }
      in
      let delivered = ref false in
      let deliver result =
        if not !delivered then (
          delivered := true;
          Editor_view.defer runner.view (fun () ->
              if live runner && Option.is_some query.listeners then
                match result with
                | Ok result ->
                    query.answer <- Some result;
                    runner.waiting <- runner.waiting - 1;
                    if runner.waiting = 0 then accept runner
                    else schedule_accept runner
                | Error exn ->
                    ignore (close_completion runner.view);
                    Editor_view.log_exception runner.view "completion source"
                      exn))
      in
      try
        match run_source entry.source context with
        | Immediate result -> deliver (Ok result)
        | Async start -> start deliver
      with exn -> deliver (Error exn))

and schedule_accept runner =
  if Option.is_none runner.cancel_accept then
    runner.cancel_accept <-
      Some
        (schedule runner (settings runner).update_sync_time (fun () ->
             accept runner))

and accept runner =
  cancel_accept runner;
  let state = state runner in
  match State.get state with
  | None -> ()
  | Some field ->
      let done_, waiting =
        List.partition (fun query -> Option.is_some query.answer) runner.running
      in
      runner.running <- waiting;
      let config = Config.get state in
      let updated =
        List.filter_map
          (fun query ->
            remove runner query;
            let updates = List.rev query.updates in
            query.updates <- [];
            query.listeners <- Some [];
            let replay value =
              List.fold_left
                (fun value tr ->
                  State.update_editor_active
                    (State.editor_update config tr)
                    ~id:query.id value)
                value updates
            in
            match State.find_source field query.id with
            | None -> None
            | Some current -> (
                match query.answer with
                | None -> None
                | Some None -> (
                    match (current.value, replay Inactive) with
                    | Pending _, ((Inactive | Ready _) as value) ->
                        Some (query.id, value)
                    | _ -> None)
                | Some (Some result) -> (
                    match
                      replay
                        (Ready
                           (State.receive ~activation:query.activation
                              ~query_pos:query.pos result))
                    with
                    | Ready _ as value -> Some (query.id, value)
                    | _ ->
                        if awaiting runner current then
                          start_query runner current;
                        None)))
          (List.rev done_)
      in
      let disabled =
        Option.fold ~none:false
          ~some:(fun d -> d.State.disabled)
          (State.dialog state)
      in
      if updated <> [] || disabled then
        ignore
          (dispatch_effect runner.view
             (State.publish ?compare_text:(Editor_view.compare_text runner.view)
                ~time:(now runner) updated))

let start_update runner =
  runner.cancel_update <- None;
  runner.pending_start <- false;
  let state = state runner in
  Option.iter
    (fun field ->
      List.iter
        (fun source -> if awaiting runner source then start_query runner source)
        (State.active_sources field))
    (State.get state);
  if
    runner.running <> []
    && Option.fold ~none:false
         ~some:(fun d -> d.State.disabled)
         (State.dialog state)
  then schedule_accept runner

let transaction_has key tr =
  List.exists (Editor.State_effect.is key) (Editor.Transaction.effects tr)

let update_composition runner transactions =
  if runner.composing <> Idle then
    List.iter
      (fun tr ->
        if Editor.Transaction.is_user_event tr "input.type" then
          runner.composing <- Changed
        else if
          runner.composing = Changed
          && Option.is_some (Editor.Transaction.selection tr)
        then runner.composing <- Changed_and_moved)
      transactions

let on_update runner update =
  let state = Update.state update in
  let current = State.get state
  and previous = State.get (Update.start_state update) in
  let doc_changed = Update.doc_changed update in
  let selection_set = Update.selection_set update in
  let transactions = Update.transactions update in
  let same =
    match (current, previous) with
    | Some a, Some b -> a == b
    | None, None -> true
    | _ -> false
  in
  if
    doc_changed || selection_set || (not same)
    || List.exists (transaction_has close_effect) transactions
  then (
    let config = Config.get state in
    let reset =
      List.exists
        (fun tr ->
          transaction_has close_effect tr
          ||
          match State.interaction config tr with
          | Reset _ -> true
          | Other ->
              Editor.Transaction.doc_changed tr
              || Option.is_some (Editor.Transaction.selection tr)
          | Typing _ | Backspace -> false)
        transactions
    in
    let count = List.length transactions and time = now runner in
    runner.running <-
      List.filter
        (fun query ->
          let missing =
            Option.is_none
              (Option.bind current (fun field ->
                   State.find_source field query.id))
          in
          if
            reset || missing
            || (query.abort_on_doc_change && doc_changed)
            || (query.update_count + count > 50 && time -. query.time > 1000.)
          then (
            abort runner query;
            false)
          else (
            query.updates <- List.rev_append transactions query.updates;
            query.update_count <- query.update_count + count;
            true))
        (List.rev runner.running)
      |> List.rev;
    cancel_update runner;
    if runner.running = [] then cancel_accept runner;
    if List.exists (transaction_has start_effect) transactions then
      runner.pending_start <- true;
    (match current with
    | Some field when List.exists (awaiting runner) (State.active_sources field)
      ->
        let delay =
          if runner.pending_start then 50. else config.activate_on_typing_delay
        in
        runner.cancel_update <-
          Some (schedule runner delay (fun () -> start_update runner))
    | _ -> ());
    update_composition runner transactions)

let destroy runner =
  runner.stopped <- true;
  cancel_update runner;
  cancel_accept runner;
  List.iter (abort runner) (List.rev runner.running);
  runner.running <- []

let create view () =
  let runner =
    {
      view;
      stopped = false;
      composing = Idle;
      running = [];
      by_id = Hashtbl.create 8;
      waiting = 0;
      pending_start = false;
      cancel_update = None;
      cancel_accept = None;
    }
  in
  (match State.get (state runner) with
  | Some field when List.exists (awaiting runner) (State.active_sources field)
    ->
      runner.cancel_update <-
        Some (schedule runner 0. (fun () -> start_update runner))
  | _ -> ());
  runner

let blur runner view _event =
  if
    Option.is_some (State.dialog (Editor_view.state view))
    && (settings runner).close_on_blur
  then
    let (_ : unit -> unit) =
      schedule runner 10. (fun () ->
          if not (Editor_view.has_overlay_focus view) then
            ignore (close_completion view))
    in
    ()

let composition_start runner _view _event = runner.composing <- Started

let composition_end runner view _event =
  (if runner.composing = Changed_and_moved then
     let (_ : unit -> unit) =
       schedule runner 20. (fun () ->
           ignore
             (dispatch_effect view
                (Editor.State_effect.of_ start_effect Implicit)))
     in
     ());
  runner.composing <- Idle

let plugin =
  let spec =
    {
      Host_view.View_plugin.default_spec with
      update = on_update;
      destroy;
      event_observers =
        [
          ("blur", blur);
          ("compositionstart", composition_start);
          ("compositionend", composition_end);
        ];
    }
  in
  Editor_view.Plugin.define ~spec create

let commit_extension =
  Editor_view.event_handlers
    [
      ( "keydown",
        fun view event ->
          Option.iter (commit_characters view) (Event.get Event.keyboard event);
          false );
    ]

let default_keymap_extension =
  let bindings =
    List.map
      (fun binding ->
        {
          binding with
          run =
            (fun view ->
              (Config.get (Editor_view.state view)).default_keymap
              && binding.run view);
        })
      completion_keymap
  in
  keymap bindings

let presentation = Tooltip.extension ~apply_option

let autocompletion ?(config = Config.make ()) () =
  Editor.Extension.group
    [
      Editor.Precedence.highest commit_extension;
      Editor.State_field.extension State.field;
      Editor.Facet.of_ Config.facet config;
      Editor_view.Plugin.extension plugin;
      presentation;
      Editor.Precedence.highest default_keymap_extension;
    ]
