(* Port of ViewPlugin and PluginInstance from CodeMirror View's extension.ts
   and event ordering from input.ts, MIT. *)

module Key = Extension.View_plugin

type ('view, 'value) spec = {
  update : 'value -> 'view View_update.t -> unit;
  doc_view_update : 'value -> 'view -> unit;
  destroy : 'value -> unit;
  event_handlers : (string * ('value -> 'view -> View_event.t -> bool)) list;
  event_observers : (string * ('value -> 'view -> View_event.t -> unit)) list;
}

let default_spec =
  {
    update = (fun _ _ -> ());
    doc_view_update = (fun _ _ -> ());
    destroy = (fun _ -> ());
    event_handlers = [];
    event_observers = [];
  }

type ('view, 'arg, 'value) t = {
  key : 'value Key.t;
  make : 'view -> 'arg -> 'value;
  spec : ('view, 'value) spec;
}

let define make spec = { key = Key.create (); make; spec }

type 'view source = Source : ('view, 'arg, 'value) t * 'arg -> 'view source

let source plugin arg = Source (plugin, arg)
let source_id (Source (plugin, _)) = Key.uid plugin.key

let unique sources =
  match sources with
  | [] | [ _ ] -> sources
  | _ ->
      let seen = Hashtbl.create (List.length sources) in
      List.filter
        (fun source ->
          let id = source_id source in
          if Hashtbl.mem seen id then false
          else (
            Hashtbl.add seen id ();
            true))
        sources

let rec same_sources a b =
  a == b
  ||
  match (a, b) with
  | x :: xs, y :: ys -> x == y && same_sources xs ys
  | _ -> false

type 'value life = Uninitialized | Creating | Live of 'value | Inactive

type ('view, 'arg, 'value) instance = {
  plugin : ('view, 'arg, 'value) t;
  arg : 'arg;
  mutable life : 'value life;
  mutable pending : 'view View_update.t option;
}

type 'view packed = Instance : ('view, 'arg, 'value) instance -> 'view packed

type 'view event_bindings = {
  observers : ('view -> View_event.t -> unit) list;
  handlers : ('view -> View_event.t -> bool) list;
}

type 'view registry = {
  mutable sources : 'view source list;
  mutable ordered : 'view packed list;
  mutable by_id : (int, 'view source * 'view packed) Hashtbl.t;
  events : (string, 'view event_bindings) Hashtbl.t;
}

let create () =
  {
    sources = [];
    ordered = [];
    by_id = Hashtbl.create 4;
    events = Hashtbl.create 8;
  }

let crash = "CodeMirror plugin crashed"

let ensure ~report view slot =
  match slot.life with
  | Creating | Inactive -> None
  | Uninitialized -> (
      slot.life <- Creating;
      slot.pending <- None;
      match slot.plugin.make view slot.arg with
      | value ->
          slot.life <- Live value;
          Some value
      | exception exn ->
          slot.life <- Inactive;
          report crash exn;
          None)
  | Live value -> (
      match slot.pending with
      | None -> Some value
      | Some update -> (
          slot.pending <- None;
          match slot.plugin.spec.update value update with
          | () -> Some value
          | exception exn ->
              slot.life <- Inactive;
              report crash exn;
              (try slot.plugin.spec.destroy value with _ -> ());
              None))

let destroy_instance ~report (Instance slot) =
  let life = slot.life in
  slot.life <- Inactive;
  slot.pending <- None;
  match life with
  | Live value -> (
      try slot.plugin.spec.destroy value with exn -> report crash exn)
  | _ -> ()

let bind_events registry =
  let empty = { observers = []; handlers = [] } in
  let bindings name =
    Option.value (Hashtbl.find_opt registry.events name) ~default:empty
  in
  Hashtbl.clear registry.events;
  List.iter
    (fun (Instance slot) ->
      List.iter
        (fun (name, callback) ->
          let found = bindings name in
          let run view event =
            match slot.life with
            | Live value -> callback value view event
            | _ -> ()
          in
          Hashtbl.replace registry.events name
            { found with observers = run :: found.observers })
        slot.plugin.spec.event_observers;
      List.iter
        (fun (name, callback) ->
          let found = bindings name in
          let run view event =
            match slot.life with
            | Live value -> callback value view event
            | _ -> false
          in
          Hashtbl.replace registry.events name
            { found with handlers = run :: found.handlers })
        slot.plugin.spec.event_handlers)
    registry.ordered;
  Hashtbl.filter_map_inplace
    (fun _ found ->
      Some
        {
          observers = List.rev found.observers;
          handlers = List.rev found.handlers;
        })
    registry.events

let synchronize registry sources ~update ~report view =
  let mark (Instance slot as instance) =
    slot.pending <- update;
    instance
  in
  (if registry.sources == sources then
     List.iter (fun instance -> ignore (mark instance)) registry.ordered
   else
     let new_by_id = Hashtbl.create (List.length sources) in
     let new_ordered =
       List.map
         (fun (Source (plugin, arg) as source) ->
           let id = source_id source in
           let instance =
             match Hashtbl.find_opt registry.by_id id with
             | Some (prev, instance) when prev == source -> mark instance
             | _ ->
                 Instance { plugin; arg; life = Uninitialized; pending = None }
           in
           Hashtbl.add new_by_id id (source, instance);
           instance)
         sources
     in
     List.iter
       (fun (Instance slot as instance) ->
         match Hashtbl.find_opt new_by_id (Key.uid slot.plugin.key) with
         | Some (_, next) when next == instance -> ()
         | _ -> destroy_instance ~report instance)
       registry.ordered;
     registry.sources <- sources;
     registry.ordered <- new_ordered;
     registry.by_id <- new_by_id;
     bind_events registry);
  List.iter
    (fun (Instance slot) -> ignore (ensure ~report view slot))
    registry.ordered

let lookup (type view arg value) registry (plugin : (view, arg, value) t)
    ~report view : value option =
  match Hashtbl.find_opt registry.by_id (Key.uid plugin.key) with
  | None -> None
  | Some (_, Instance slot) -> (
      match Key.same plugin.key slot.plugin.key with
      | Some Type.Equal -> ensure ~report view slot
      | None -> None)

let doc_view_update registry ~report view =
  List.iter
    (fun (Instance slot) ->
      match slot.life with
      | Live value -> (
          try slot.plugin.spec.doc_view_update value view
          with exn -> report "doc view update listener" exn)
      | _ -> ())
    registry.ordered

let handle_event registry ~report ~observe view event =
  match Hashtbl.find_opt registry.events (View_event.name event) with
  | None -> observe ()
  | Some { observers; handlers } ->
      List.iter
        (fun callback ->
          try callback view event with exn -> report "event observer" exn)
        observers;
      observe ();
      let rec handle = function
        | callback :: rest when not (View_event.default_prevented event) ->
            let handled =
              try callback view event
              with exn ->
                report "event handler" exn;
                false
            in
            if handled then View_event.prevent_default event else handle rest
        | _ -> ()
      in
      handle handlers

let event_names registry =
  Hashtbl.fold (fun name _ names -> name :: names) registry.events []
  |> List.sort String.compare

let destroy registry ~report =
  List.iter (destroy_instance ~report) registry.ordered;
  registry.sources <- [];
  registry.ordered <- [];
  Hashtbl.clear registry.by_id;
  Hashtbl.clear registry.events
