(* Ported from packages/view/test/webtest-hover.ts at
   139478818ccfd18b2625d3b6a7e5449087065225. MIT license. *)

module State = Codemirror_ml_state
module View = Codemirror_ml_view
module E = View.Editor_view
module T = View.Tooltip

type fixture = {
  view : E.t;
  move : int -> unit;
  sections : unit -> string list option;
  later : (unit -> unit) -> unit;
  destroy : unit -> unit;
}

type setup = State.Extension.t -> fixture

type section = {
  text : string;
  start : int;
  end_ : int;
  on_destroy : unit -> unit;
}

let section ?(start = 0) ?(end_ = 3) ?(on_destroy = fun () -> ()) text =
  { text; start; end_; on_destroy }

let source section =
  let text = State.Utf16.of_utf8_result section.text |> Result.get_ok in
  let create _ = T.contents ~destroy:section.on_destroy (T.Surface.Text text) in
  E.hover_tooltip ~hover_time:10. (fun _ pos _ ->
      T.Immediate
        (if pos < section.start || pos > section.end_ then []
         else [ T.make ~pos create ]))
  |> E.hover_extension

let expect fixture sections success =
  let rec poll attempts =
    if fixture.sections () = Some sections then success ()
    else if attempts = 0 then
      failwith
        (Printf.sprintf "Expected sections [%s], got %s"
           (String.concat ", " sections)
           (Option.fold ~none:"no visible tooltip" ~some:(String.concat ", ")
              (fixture.sections ())))
    else fixture.later (fun () -> poll (attempts - 1))
  in
  poll 20

let check setup sources movements check_end success =
  let fixture = setup (State.Extension.group (List.map source sources)) in
  let rec move = function
    | [] ->
        check_end ();
        fixture.destroy ();
        success ()
    | (pos, wanted) :: rest ->
        fixture.move pos;
        expect fixture wanted (fun () -> move rest)
  in
  move movements

let cases =
  [
    ( "hoverTooltip renders one tooltip view in container",
      fun setup success ->
        check setup [ section "test" ] [ (0, [ "test" ]) ] ignore success );
    ( "hoverTooltip renders two tooltip views in container",
      fun setup success ->
        check setup
          [ section "test1"; section "test2" ]
          [ (0, [ "test1"; "test2" ]) ]
          ignore success );
    ( "hoverTooltip adds tooltip view if mouse moves into the range",
      fun setup success ->
        check setup
          [ section ~start:2 ~end_:4 "add"; section ~end_:4 "keep" ]
          [ (0, [ "keep" ]); (3, [ "add"; "keep" ]) ]
          ignore success );
    ( "hoverTooltip removes tooltip view if mouse moves outside of the range",
      fun setup success ->
        let destroyed = ref false in
        check setup
          [
            section ~end_:2 ~on_destroy:(fun () -> destroyed := true) "remove";
            section ~end_:4 "keep";
          ]
          [ (0, [ "remove"; "keep" ]); (3, [ "keep" ]) ]
          (fun () ->
            if not !destroyed then failwith "Removed section was not destroyed")
          success );
  ]

let run setup passed finished =
  let rec next = function
    | [] -> finished ()
    | (title, run) :: rest ->
        run setup (fun () ->
            passed title;
            next rest)
  in
  next cases
