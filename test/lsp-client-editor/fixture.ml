open Codemirror_ml_lsp_client
module State = Codemirror_ml_state
module View = Codemirror_ml_view

module Timers = Map.Make (struct
  type t = int * int

  let compare = compare
end)

type t = {
  connection : Plugin.connection;
  initialization : Json_rpc.json option;
  sent : Json_rpc.message Queue.t;
  deliver : Json_rpc.json -> unit;
  now : int ref;
  timers : (unit -> unit) Timers.t ref;
  scheduler : Client.scheduler;
}

let check condition message = if not condition then failwith message

let create ?(capabilities = Json_rpc.Object [ ("textDocumentSync", Int 2) ])
    ?config ?host ?(support = false) () =
  let now = ref 0 and next = ref 0 and timers = ref Timers.empty in
  let scheduler : Client.scheduler =
    {
      after =
        (fun ~ms callback ->
          let key = (!now + ms, !next) in
          incr next;
          timers := Timers.add key callback !timers;
          fun () -> timers := Timers.remove key !timers);
    }
  in
  let receiver = ref None and sent = Queue.create () in
  let initialization = ref None in
  let deliver json =
    match !receiver with
    | None -> failwith "Server has no subscribed client"
    | Some receive -> receive json
  in
  let transport : Client.transport =
    {
      subscribe =
        (fun receive ->
          receiver := Some receive;
          fun () -> receiver := None);
      send =
        (fun json ->
          let message =
            match Json_rpc.decode json with
            | Ok message -> message
            | Error reason -> failwith reason
          in
          (match message with
          | Request { id; method_ = "initialize"; params } ->
              initialization := params;
              deliver
                (Json_rpc.encode
                   (Response
                      {
                        id = Some id;
                        result = Ok (Object [ ("capabilities", capabilities) ]);
                      }))
          | Notification { method_ = "initialized"; _ } -> ()
          | message -> Queue.add message sent);
          Ok ());
    }
  in
  let connection =
    if support then Support.create ?config ?host ~scheduler ()
    else Plugin.create ?config ?host ~scheduler ()
  in
  Client.connect (Plugin.protocol_client connection) transport
    ~on_initialized:(function
    | Ok () -> ()
    | Error _ -> failwith "Could not initialize fixture");
  check
    (Client.status (Plugin.protocol_client connection) = Client.Initialized)
    "Fixture connection is not initialized";
  {
    connection;
    initialization = !initialization;
    sent;
    deliver;
    now;
    timers;
    scheduler;
  }

let connection t = t.connection
let initialization t = t.initialization
let client t = Plugin.protocol_client t.connection

let text bytes =
  match Text.decode bytes with
  | Ok value -> value
  | Error problem -> failwith problem

let editor t ?(doc = "") ?(uri = "file:///test.ts")
    ?(extensions = State.Extension.empty) () =
  let host =
    {
      View.View_host.inert with
      now_ms = (fun () -> float_of_int !(t.now));
      defer =
        (fun callback ->
          ignore (t.scheduler.after ~ms:0 callback : unit -> unit));
    }
  in
  let extensions =
    State.Extension.group [ Plugin.extension t.connection ~uri (); extensions ]
  in
  View.Editor_view.create ~host
    ~doc:(State.Change_set.String (text doc))
    ~extensions
    ~report_exception:(fun context exn ->
      failwith (context ^ ": " ^ Printexc.to_string exn))
    ()

let advance t ms =
  let stop = !(t.now) + ms in
  let rec run () =
    match Timers.min_binding_opt !(t.timers) with
    | Some (((time, _) as key), callback) when time <= stop ->
        t.timers := Timers.remove key !(t.timers);
        t.now := time;
        callback ();
        run ()
    | _ -> t.now := stop
  in
  run ()

let take_sent t =
  let messages = List.of_seq (Queue.to_seq t.sent) in
  Queue.clear t.sent;
  messages

let take_request t ~method_ =
  let rec find preceding = function
    | Json_rpc.Request req :: rest when req.method_ = method_ ->
        List.iter
          (fun item -> Queue.add item t.sent)
          (List.rev_append preceding rest);
        req
    | item :: rest -> find (item :: preceding) rest
    | [] -> failwith ("Missing request " ^ method_)
  in
  find [] (take_sent t)

let respond t (request : Json_rpc.request) result =
  t.deliver (Json_rpc.encode (Response { id = Some request.id; result }))

let reply t request json = respond t request (Ok json)
let reply_error t request error = respond t request (Error error)

let notify t ~method_ params =
  t.deliver (Json_rpc.encode (Notification { method_; params = Some params }))

let edit view ~from ~to_ insert =
  let changes =
    State.Change_set.Edit
      { from; to_ = Some to_; insert = Some (String (text insert)) }
  in
  check
    (View.Editor_view.dispatch_specs view [ State.Transaction.spec ~changes () ]
    = Ok ())
    "Could not dispatch editor changes"

let contents view =
  let doc = State.Editor_state.doc (View.Editor_view.state view) in
  Text.encode (State.Text.to_string doc)
