(* Based on CodeMirror View's keymap.ts at
   8a90c7f7cd110aab365568221c37a3faa12794b8.
   Copyright (C) 2018-2021 by Marijn Haverbeke and others. MIT license. *)

type platform = Mac | Windows | Linux | Other
type modifier = Alt | Ctrl | Meta | Shift | Mod
type modifiers = { alt : bool; ctrl : bool; meta : bool; shift : bool }

let no_modifiers = { alt = false; ctrl = false; meta = false; shift = false }

type key = Space | Character of string | Named of string

let is_isolated_surrogate name =
  String.length name = 3
  && Char.code name.[0] = 0xed
  && Char.code name.[1] >= 0xa0
  && Char.code name.[1] <= 0xbf
  && Char.code name.[2] land 0xc0 = 0x80

let single_code_point name =
  let first = String.get_utf_8_uchar name 0 in
  (Uchar.utf_decode_is_valid first
   && Uchar.utf_decode_length first = String.length name)
  || is_isolated_surrogate name

let key_of_name = function
  | " " | "Space" -> Space
  | "" -> Named "Unidentified"
  | name -> if single_code_point name then Character name else Named name

let key_name = function Space -> " " | Character name | Named name -> name

let key_of_utf16 value =
  let module U = Codemirror_ml_state.Utf16 in
  match U.to_utf8_result value with
  | Ok name -> key_of_name name
  | Error _ when U.length value = 1 ->
      let unit = U.get value 0 in
      Character
        (String.init 3 (function
           | 0 -> Char.chr 0xed
           | 1 -> Char.chr (0x80 lor ((unit lsr 6) land 0x3f))
           | _ -> Char.chr (0x80 lor (unit land 0x3f))))
  | Error _ -> Named "Unidentified"

type stroke = key * modifier list
type shortcut = stroke * stroke list

let stroke ?(modifiers = []) key = (key, modifiers)
let shortcut first rest = (first, rest)

type parse_error = Empty_shortcut | Empty_key | Unknown_modifier of string

(* CodeMirror splits only when another character follows the delimiter. *)
let split_before_end delimiter name =
  let limit = String.length name - 1 in
  let rec scan start index parts =
    if index >= limit then
      List.rev (String.sub name start (limit + 1 - start) :: parts)
    else if name.[index] = delimiter then
      let part = String.sub name start (index - start) in
      scan (index + 1) (index + 1) (part :: parts)
    else scan start (index + 1) parts
  in
  scan 0 0 []

let parse_modifier name =
  match String.lowercase_ascii name with
  | "a" | "alt" -> Ok Alt
  | "c" | "ctrl" | "control" -> Ok Ctrl
  | "m" | "cmd" | "meta" -> Ok Meta
  | "s" | "shift" -> Ok Shift
  | "mod" -> Ok Mod
  | _ -> Error (Unknown_modifier name)

let parse_stroke name =
  let rec parse modifiers = function
    | [] | [ "" ] -> Error Empty_key
    | [ key ] -> Ok (stroke ~modifiers (key_of_name key))
    | name :: rest -> (
        match parse_modifier name with
        | Ok modifier -> parse (modifier :: modifiers) rest
        | Error _ as error -> error)
  in
  parse [] (split_before_end '-' name)

let parse_shortcut name =
  let rec parse strokes = function
    | [] -> (
        match List.rev strokes with
        | [] -> Error Empty_shortcut
        | first :: rest -> Ok (shortcut first rest))
    | name :: rest -> (
        match parse_stroke name with
        | Ok stroke -> parse (stroke :: strokes) rest
        | Error _ as error -> error)
  in
  if name = "" then Error Empty_shortcut
  else parse [] (split_before_end ' ' name)

type scope = string

let editor_scope = "editor"

type command_id = string
type command_outcome = Pass | Handled
type effects = { prevent_default : bool; stop_propagation : bool }

let no_effects = { prevent_default = false; stop_propagation = false }

type ('command, 'catch_all) binding_data = {
  key : shortcut option;
  mac : shortcut option;
  windows : shortcut option;
  linux : shortcut option;
  run : 'command option;
  shift_command : 'command option;
  any : 'catch_all option;
  scopes : scope list;
  effects : effects;
}

type binding = (command_id, command_id) binding_data

let make_binding ?key ?mac ?windows ?linux ?run ?shift ?any
    ?(scopes = [ editor_scope ]) ?(prevent_default = false)
    ?(stop_propagation = false) () =
  let effects = { prevent_default; stop_propagation } in
  { key; mac; windows; linux; run; shift_command = shift; any; scopes; effects }

let binding = make_binding

let add_modifier platform modifiers = function
  | Alt -> { modifiers with alt = true }
  | Ctrl -> { modifiers with ctrl = true }
  | Meta -> { modifiers with meta = true }
  | Shift -> { modifiers with shift = true }
  | Mod ->
      if platform = Mac then { modifiers with meta = true }
      else { modifiers with ctrl = true }

let resolve platform (key, modifiers) =
  (key, List.fold_left (add_modifier platform) no_modifiers modifiers)

let resolved_name (key, modifiers) =
  let add enabled prefix name = if enabled then prefix ^ name else name in
  key_name key |> add modifiers.alt "Alt-" |> add modifiers.ctrl "Ctrl-"
  |> add modifiers.meta "Meta-"
  |> add modifiers.shift "Shift-"

module Scope_map = Map.Make (String)
module Node_map = Map.Make (Int)

module Edge_map = Map.Make (struct
  type t = int * (key * modifiers)

  let compare = Stdlib.compare
end)

type runner =
  | Command of command_id
  | Bound_command of int
  | Catch_all of int * int

module Runners = Set.Make (struct
  type t = runner

  let compare = Stdlib.compare
end)

type 'a registration = int * 'a

type 'command actions = {
  born_at : int;
  commands : (int * runner * 'command) list;
  effects : effects;
}

type 'command entry = Prefix | Actions of 'command actions

type ('command, 'catch_all) scope_map = {
  entries : 'command entry Node_map.t;
  catch_all : 'catch_all registration list;
}

type ('command, 'catch_all) compiled = {
  platform : platform;
  scopes : ('command, 'catch_all) scope_map Scope_map.t;
  edges : int Edge_map.t;
  identity : unit ref;
}

type t = (command_id, command_id) compiled
type compile_error = Prefix_conflict of string

let empty_scope = { entries = Node_map.empty; catch_all = [] }

let platform_shortcut platform binding =
  let specific =
    match platform with
    | Mac -> binding.mac
    | Windows -> binding.windows
    | Linux -> binding.linux
    | Other -> None
  in
  match specific with Some _ -> specific | None -> binding.key

let compile_groups ~platform ~identify groups =
  let edges = ref Edge_map.empty in
  let prefix_kinds = ref Node_map.empty in
  let next_node = ref 0 and sequence = ref 0 in
  let next_registration () =
    incr sequence;
    !sequence
  in
  let exception Conflict of (key * modifiers) list in
  let node_for parent stroke =
    let edge = (parent, stroke) in
    match Edge_map.find_opt edge !edges with
    | Some node -> node
    | None ->
        incr next_node;
        edges := Edge_map.add edge !next_node !edges;
        !next_node
  in
  let check_kind node path is_prefix =
    match Node_map.find_opt node !prefix_kinds with
    | Some previous when previous <> is_prefix -> raise (Conflict path)
    | Some _ -> ()
    | None -> prefix_kinds := Node_map.add node is_prefix !prefix_kinds
  in
  let add_catch_all scope = function
    | None -> scope
    | Some id ->
        { scope with catch_all = (next_registration (), id) :: scope.catch_all }
  in
  (* Keep one ordered list of catch-alls per scope. Each terminal records when
     it was created so dispatch can merge registrations without copying the
     catch-alls into every terminal. *)
  let add_shortcut scope (first, rest) command effects =
    let rec add entries parent path stroke rest =
      let stroke = resolve platform stroke in
      let node = node_for parent stroke in
      let path = stroke :: path in
      match rest with
      | [] ->
          check_kind node path false;
          let previous =
            match Node_map.find_opt node entries with
            | Some (Actions actions) -> actions
            | None | Some Prefix ->
                {
                  born_at = next_registration ();
                  commands = [];
                  effects = no_effects;
                }
          in
          let commands =
            match command with
            | Some command ->
                (next_registration (), identify command, command)
                :: previous.commands
            | None -> previous.commands
          in
          let effects =
            {
              prevent_default =
                previous.effects.prevent_default || effects.prevent_default;
              stop_propagation =
                previous.effects.stop_propagation || effects.stop_propagation;
            }
          in
          Node_map.add node
            (Actions { previous with commands; effects })
            entries
      | stroke :: rest ->
          check_kind node path true;
          let entries = Node_map.add node Prefix entries in
          add entries node path stroke rest
    in
    { scope with entries = add scope.entries 0 [] first rest }
  in
  let add_binding scopes binding =
    let selected = platform_shortcut platform binding in
    let update_scope scopes name =
      let scope =
        Scope_map.find_opt name scopes |> Option.value ~default:empty_scope
      in
      Scope_map.add name (add_catch_all scope binding.any) scopes
    in
    let add_keys scopes name =
      let scope = Scope_map.find name scopes in
      let scope =
        match selected with
        | None -> scope
        | Some (((key, modifiers), rest) as shortcut) -> (
            let scope =
              add_shortcut scope shortcut binding.run binding.effects
            in
            match binding.shift_command with
            | None -> scope
            | Some id ->
                add_shortcut scope
                  ((key, Shift :: modifiers), rest)
                  (Some id) binding.effects)
      in
      Scope_map.add name scope scopes
    in
    let scopes = List.fold_left update_scope scopes binding.scopes in
    List.fold_left add_keys scopes binding.scopes
  in
  let finish_scope scope =
    let entries =
      Node_map.map
        (function
          | Prefix -> Prefix
          | Actions actions ->
              Actions { actions with commands = List.rev actions.commands })
        scope.entries
    in
    { entries; catch_all = List.rev scope.catch_all }
  in
  try
    let scopes =
      List.fold_left (List.fold_left add_binding) Scope_map.empty groups
      |> Scope_map.map finish_scope
    in
    Ok { platform; scopes; edges = !edges; identity = ref () }
  with Conflict path ->
    Error
      (Prefix_conflict (String.concat " " (List.rev_map resolved_name path)))

let compile ~platform bindings =
  compile_groups ~platform ~identify:(fun id -> Command id) [ bindings ]

type event = {
  key : key;
  modifiers : modifiers;
  base_key : key option;
  shifted_key : key option;
  is_modifier : bool;
}

type editor_id = unit ref

let create_editor_id () = ref ()

type pending = {
  editor : editor_id;
  scope : scope;
  path : (key * modifiers) list;
  node : int;
  map_identity : unit ref;
  deadline_ms : float;
}

type context = { mutable pending : pending option }

let create_context () = { pending = None }
let prefix_timeout_ms = 4_000.

let alternate_strokes platform event =
  let modifiers = event.modifiers in
  let try_base =
    (modifiers.alt || modifiers.ctrl || modifiers.meta)
    && (not (platform = Windows && modifiers.ctrl && modifiers.alt))
    && not
         (platform = Mac && modifiers.alt
         && not (modifiers.ctrl || modifiers.meta))
  in
  match event.base_key with
  | Some base when try_base && base <> event.key ->
      let shifted =
        match event.shifted_key with
        | Some shifted
          when modifiers.shift && shifted <> event.key && shifted <> base ->
            [ (shifted, { modifiers with shift = false }) ]
        | _ -> []
      in
      (base, modifiers) :: shifted
  | _ when modifiers.shift -> [ (event.key, modifiers) ]
  | _ -> []

let matching_strokes platform event =
  match event.key with
  | Space | Named _ -> [ (event.key, event.modifiers) ]
  | Character _ ->
      (event.key, { event.modifiers with shift = false })
      :: alternate_strokes platform event

let next_node map parent stroke = Edge_map.find_opt (parent, stroke) map.edges

let pending_node map pending =
  if pending.map_identity == map.identity then Some pending.node
  else
    List.fold_left
      (fun node stroke ->
        Option.bind node (fun node -> next_node map node stroke))
      (Some 0) (List.rev pending.path)

type dispatch_result = {
  handled : bool;
  prevent_default : bool;
  stop_propagation : bool;
}

let dispatch_map map context ~now_ms ~editor ?(scope = editor_scope) event ~run
    ~run_any =
  let node, path, consumed =
    match context.pending with
    | Some pending when now_ms >= pending.deadline_ms ->
        context.pending <- None;
        (Some 0, [], false)
    | Some pending when pending.editor == editor && pending.scope = scope ->
        let consumed = not event.is_modifier in
        if consumed then context.pending <- None;
        (pending_node map pending, pending.path, consumed)
    | _ -> (Some 0, [], false)
  in
  let prevented = ref consumed in
  let stop_propagation = ref false in
  let ran = ref Runners.empty in
  let run_once run runner command =
    if Runners.mem runner !ran then false
    else
      match run command event with
      | Handled -> true
      | Pass ->
          ran := Runners.add runner !ran;
          false
  in
  let run_catch_all terminal (index, callback) =
    run_once run_any (Catch_all (index, terminal)) callback
  in
  let run_actions actions catch_all =
    let run_specific_catch_all ((index, _) as registration) =
      (* Upstream copies the earlier wrappers when creating a terminal.
         Later registrations create a separate wrapper for each terminal. *)
      let terminal = if index < actions.born_at then 0 else actions.born_at in
      run_catch_all terminal registration
    in
    let rec run_in_order commands catch_all =
      match (commands, catch_all) with
      | [], [] -> false
      | (index, identity, command) :: rest, ((catch_index, _) :: _ as catches)
        when index < catch_index ->
          run_once run identity command || run_in_order rest catches
      | commands, catch :: rest ->
          run_specific_catch_all catch || run_in_order commands rest
      | (_, identity, command) :: rest, [] ->
          run_once run identity command || run_in_order rest []
    in
    let handled = run_in_order actions.commands catch_all in
    if handled || actions.effects.prevent_default then (
      prevented := true;
      if actions.effects.stop_propagation then stop_propagation := true);
    handled
  in
  let run_stroke scope_map stroke =
    match Option.bind node (fun node -> next_node map node stroke) with
    | None -> false
    | Some node -> (
        match Node_map.find_opt node scope_map.entries with
        | None -> false
        | Some (Actions actions) -> run_actions actions scope_map.catch_all
        | Some Prefix ->
            context.pending <-
              Some
                {
                  editor;
                  scope;
                  path = stroke :: path;
                  node;
                  map_identity = map.identity;
                  deadline_ms = now_ms +. prefix_timeout_ms;
                };
            prevented := true;
            true)
  in
  let handled =
    match Scope_map.find_opt scope map.scopes with
    | None -> false
    | Some scope_map ->
        List.exists (run_stroke scope_map) (matching_strokes map.platform event)
        || List.exists (run_catch_all 0) scope_map.catch_all
  in
  {
    handled;
    prevent_default = handled || !prevented;
    stop_propagation = !stop_propagation;
  }

let dispatch map context ~now_ms ~editor ?scope event ~run =
  dispatch_map map context ~now_ms ~editor ?scope event ~run ~run_any:run

module State = Codemirror_ml_state

type command_source =
  | State_command of State.Editor_state.command
  | Context_command : 'a State.Typed_key.t * ('a -> bool) -> command_source

type state_command = { identity : runner; source : command_source }

let bound_command source =
  let id = State.Typed_key.id (State.Typed_key.create ()) in
  { identity = Bound_command id; source }

let state_command command = bound_command (State_command command)

type state_event_command =
  state:State.Editor_state.t ->
  dispatch:(State.Transaction.t -> unit) ->
  event ->
  command_outcome

type context_value = Context : 'a State.Typed_key.t * 'a -> context_value

type event_command =
  | State_event of state_event_command
  | Context_event :
      'a State.Typed_key.t * ('a -> event -> command_outcome)
      -> event_command

type state_binding = (state_command, event_command) binding_data

let state_binding ?key ?mac ?windows ?linux ?run ?shift ?any ?scopes
    ?prevent_default ?stop_propagation () =
  make_binding ?key ?mac ?windows ?linux ?run ?shift
    ?any:(Option.map (fun callback -> State_event callback) any) ?scopes
    ?prevent_default ?stop_propagation ()

let context_binding context ?key ?mac ?windows ?linux ?run ?shift ?any ?scopes
    ?prevent_default ?stop_propagation () =
  let bind callback = bound_command (Context_command (context, callback)) in
  make_binding ?key ?mac ?windows ?linux
    ?run:(Option.map bind run) ?shift:(Option.map bind shift)
    ?any:(Option.map (fun callback -> Context_event (context, callback)) any)
    ?scopes ?prevent_default ?stop_propagation ()

type state_map = (state_command, event_command) compiled
type cached_map = (state_map, compile_error) result option Atomic.t

type state_keymaps = {
  groups : state_binding list list;
  mac_map : cached_map;
  windows_map : cached_map;
  linux_map : cached_map;
  other_map : cached_map;
}

let keymap =
  let combine groups =
    {
      groups;
      mac_map = Atomic.make None;
      windows_map = Atomic.make None;
      linux_map = Atomic.make None;
      other_map = Atomic.make None;
    }
  in
  let compare a b = List.equal ( == ) a.groups b.groups in
  State.Facet.define ~combine ~compare ()

let binding_groups keymaps = keymaps.groups

let same_context_command first second =
  match (first, second) with
  | Context_command (first_key, first_run), Context_command (second_key, second_run) -> (
      match State.Typed_key.equal first_key second_key with
      | Some State.Typed_key.Refl -> first_run == second_run
      | None -> false)
  | _ -> false

let compile_state_groups ~platform groups =
  let contextual = ref [] in
  let identify command =
    match command.source with
    | State_command _ -> command.identity
    | Context_command _ -> (
        match List.find_opt (fun known -> same_context_command known.source command.source) !contextual with
        | Some known -> known.identity
        | None ->
            contextual := command :: !contextual;
            command.identity)
  in
  compile_groups ~platform ~identify groups

let state_map ~platform state =
  let keymaps = State.Editor_state.facet state keymap in
  let cache =
    match platform with
    | Mac -> keymaps.mac_map
    | Windows -> keymaps.windows_map
    | Linux -> keymaps.linux_map
    | Other -> keymaps.other_map
  in
  let rec get () =
    match Atomic.get cache with
    | Some result -> result
    | None ->
        let result = compile_state_groups ~platform keymaps.groups in
        if Atomic.compare_and_set cache None (Some result) then result
        else get ()
  in
  get ()

let run_context (type a) context (key : a State.Typed_key.t) (run : a -> command_outcome) =
  match context with
  | None -> Pass
  | Some (Context (actual, value)) -> (
      match State.Typed_key.equal actual key with
      | Some State.Typed_key.Refl -> run value
      | None -> Pass)

let dispatch_state map context ~now_ms ~editor ?scope ?context_value event ~state
    ~dispatch_transaction =
  let run command _ =
    let outcome handled = if handled then Handled else Pass in
    match command.source with
    | State_command command ->
        outcome (command ~state:(state ()) ~dispatch:dispatch_transaction)
    | Context_command (key, command) ->
        run_context context_value key (fun view -> outcome (command view))
  in
  let run_any callback event =
    match callback with
    | State_event callback ->
        callback ~state:(state ()) ~dispatch:dispatch_transaction event
    | Context_event (key, callback) ->
        run_context context_value key (fun view -> callback view event)
  in
  dispatch_map map context ~now_ms ~editor ?scope event ~run ~run_any
