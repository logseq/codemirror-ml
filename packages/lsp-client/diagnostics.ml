module State = Codemirror_ml_state
module View = Codemirror_ml_view
module Lint = Codemirror_ml_lint.Lint
module Decoration = View.Decoration

module Point =
  Decoration.Widget.Make
    (struct
      type t = Lint.severity

      let equal = ( = )
    end)
    ()

let point_severity = Point.content
let method_ = "textDocument/publishDiagnostics"

let client_extension : Client.extension =
  {
    client_capabilities =
      [
        ( "textDocument",
          Json_rpc.Object
            [ ("publishDiagnostics", Object [ ("versionSupport", Bool true) ]) ]
        );
      ];
    notification_handlers = [];
  }

let publish =
  (State.State_effect.define ()
    : (Plugin.editor, unit) Lint.diagnostic list State.State_effect.key)

let assoc = function Lint.Before -> -1 | After -> 1

let map changes =
  let module C = State.Change_desc in
  let mapping : Lint.position_map =
    {
      map_pos = (fun side -> C.map_pos changes ~assoc:(assoc side));
      track_deleted =
        (fun side ->
          C.map_pos_tracked changes ~assoc:(assoc side) ~mode:Track_del);
      touches_range =
        (fun { from; to_ } ->
          match C.touches_range changes ~from ~to_ () with
          | Untouched -> Untouched
          | Touched -> Touched
          | Covered -> Covered);
    }
  in
  mapping

type state = { lint : (Plugin.editor, unit) Lint.t; markers : Decoration.set }

let decorations lint =
  Lint.markers lint
  |> List.map
       (fun ({ span = { from; to_ }; kind; strength; _ } : _ Lint.marker) ->
         let decoration =
           match kind with
           | Point -> Decoration.widget (Point.create strength)
           | Mark { classes; inclusive_end } ->
               Decoration.mark
                 ~class_name:(String.concat " " classes)
                 ~inclusive_end ()
         in
         Decoration.range decoration ~from ~to_)
  |> Decoration.set

let field =
  State.State_field.define
    ~create:(fun _ -> { lint = Lint.empty; markers = Decoration.none })
    ~update:(fun current transaction ->
      let changes =
        State.Change_set.desc (State.Transaction.changes transaction)
      in
      let published =
        List.fold_left
          (fun result entry ->
            match State.State_effect.get publish entry with
            | None -> result
            | some -> some)
          None
          (State.Transaction.effects transaction)
      in
      match published with
      | None when State.Change_desc.is_empty changes -> current
      | None ->
          {
            lint = Lint.map (map changes) current.lint;
            markers = Decoration.map current.markers changes;
          }
      | Some diagnostics ->
          let doc = State.Transaction.new_doc transaction in
          let is_line_break pos =
            (State.Text.line_bounds_at doc pos).to_ = pos
          in
          let document =
            { Lint.length = State.Text.length doc; is_line_break }
          in
          let lint = Lint.replace ~document diagnostics in
          { lint; markers = decorations lint })
    ~provide:(fun field ->
      State.Facet.from_map View.Editor_view.decorations field (fun state ->
          View.Editor_view.Static state.markers))
    ()

let get state =
  match State.Editor_state.field_opt state field with
  | Some state -> state.lint
  | None -> Lint.empty

let auto_sync =
  let cancel pending =
    Option.iter (fun cancel -> cancel ()) !pending;
    pending := None
  in
  let update pending update =
    if View.View_update.doc_changed update then (
      cancel pending;
      let view = View.View_update.view update in
      Option.iter
        (fun plugin ->
          pending :=
            Some
              (Plugin.after plugin ~ms:500 (fun () ->
                   pending := None;
                   if Plugin.alive plugin then
                     Client.sync (Plugin.client plugin))))
        (Plugin.get view))
  in
  View.Editor_view.Plugin.extension
    (View.Editor_view.Plugin.define
       ~spec:{ View.View_plugin.default_spec with update; destroy = cancel }
       (fun _ () -> ref None))

let extension =
  State.Extension.group [ State.State_field.extension field; auto_sync ]

let severity = function
  | Some (Json_rpc.Int 1 | Float 1.) | None | Some Null -> Lint.Error
  | Some (Int 2 | Float 2.) -> Warning
  | Some (Int 3 | Float 3.) -> Info
  | _ -> Hint

let diagnostic doc pending = function
  | Json_rpc.Object item -> (
      match (List.assoc_opt "range" item, List.assoc_opt "message" item) with
      | Some range, Some (String message) -> (
          match Protocol.decode_range range with
          | Error _ -> None
          | Ok range -> (
              let position pos =
                Option.map
                  (fun offset ->
                    match pending with
                    | None -> offset
                    | Some changes -> State.Change_set.map_pos changes offset)
                  (Pos.from_position_checked Plugin.positions doc pos)
              in
              match (position range.start, position range.end_) with
              | Some from, Some to_ ->
                  Result.to_option
                    (Lint.create
                       ~severity:(severity (List.assoc_opt "severity" item))
                       ~message { from; to_ })
              | _ -> None))
      | _ -> None)
  | _ -> None

let server_diagnostics connection =
  let workspace = Client.workspace (Plugin.protocol_client connection) in
  Plugin.observe_notification connection ~method_ (fun notification ->
      match notification.params with
      | Some (Json_rpc.Object fields) -> (
          match
            (List.assoc_opt "uri" fields, List.assoc_opt "diagnostics" fields)
          with
          | Some (String uri), Some (Array items) -> (
              match
                ( Workspace.get_file workspace uri,
                  Plugin.open_view connection ~uri )
              with
              | Some file, Some view ->
                  let current = View.Editor_view.state view in
                  let version_matches =
                    match List.assoc_opt "version" fields with
                    | None | Some Null -> true
                    | Some (Int version) -> version = file.version
                    | Some (Float version) ->
                        version = float_of_int file.version
                    | _ -> false
                  in
                  if
                    version_matches
                    && Option.is_some
                         (State.Editor_state.field_opt current field)
                  then
                    let pending = Workspace.pending_changes workspace ~uri in
                    let diagnostics =
                      List.filter_map (diagnostic file.doc pending) items
                    in
                    Result.is_ok
                      (View.Editor_view.dispatch_specs view
                         [
                           State.Transaction.spec
                             ~effects:
                               [ State.State_effect.of_ publish diagnostics ]
                             ();
                         ])
                  else false
              | _ -> false)
          | _ -> false)
      | _ -> false)
