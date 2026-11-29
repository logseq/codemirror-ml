(* Adapted from CodeMirror view's input.ts and domobserver.ts.
   Copyright (C) 2018-2026 by Marijn Haverbeke and others. MIT license.
   https://code.haverbeke.berlin/codemirror/view/commit/8a90c7f7cd110aab365568221c37a3faa12794b8 *)

type bounds = { from_ : int; to_ : int }
type range = { anchor : int; head : int }
type phase = Idle | Active of { changed : bool; first : bool }
type ending = { at_ms : float; pending_key : bool; pending_change : bool }
type t = { phase : phase; ending : ending option }

let initial = { phase = Idle; ending = None }

type flush_timing = Microtask | Next_frame

type directive =
  | Delete_selection of bounds list
  | Flush_changes of flush_timing
  | Refresh_composition_view of { delay_ms : int }

type event =
  | Begin_or_update of {
      read_only : bool;
      selection : range list;
      main_spans_line_blocks : bool;
    }
  | End_observed of {
      now_ms : float;
      pending_changes : bool;
      android_chrome : bool;
    }
  | End_direct
  | Abandon
  | Record_change

type key_route = Dispatch | Ignore_for_composition
type origin = Type | Compose_start | Compose

let bounds { anchor; head } = { from_ = min anchor head; to_ = max anchor head }
let started t = match t.phase with Idle -> false | Active _ -> true
let composing t = match t.phase with Idle -> false | Active a -> a.changed

let reduce t event =
  match event with
  | Begin_or_update { read_only; selection; main_spans_line_blocks } ->
      if started t then (t, [])
      else
        let directives =
          if read_only || not main_spans_line_blocks then []
          else
            let deletions =
              List.filter_map
                (fun range ->
                  if range.anchor = range.head then None
                  else Some (bounds range))
                selection
            in
            if deletions = [] then [] else [ Delete_selection deletions ]
        in
        ({ t with phase = Active { changed = false; first = true } }, directives)
  | End_observed { now_ms; pending_changes; android_chrome } ->
      let ending =
        Some
          {
            at_ms = now_ms;
            pending_key = true;
            pending_change = pending_changes;
          }
      in
      let directive =
        if android_chrome then Flush_changes Next_frame
        else if pending_changes then Flush_changes Microtask
        else Refresh_composition_view { delay_ms = 50 }
      in
      ({ phase = Idle; ending }, [ directive ])
  | End_direct -> ({ t with phase = Idle }, [])
  | Abandon -> (initial, [])
  | Record_change ->
      let phase =
        match t.phase with
        | Idle -> Idle
        | Active active -> Active { active with changed = true }
      in
      ({ t with phase }, [])

let route_key t ~now_ms ~safari_desktop ~synthetic =
  if synthetic then (t, Dispatch)
  else if composing t then (t, Ignore_for_composition)
  else
    match t.ending with
    | Some ending
      when safari_desktop && ending.pending_key && now_ms -. ending.at_ms < 100.
      ->
        ( { t with ending = Some { ending with pending_key = false } },
          Ignore_for_composition )
    | _ -> (t, Dispatch)

let user_event = function
  | Type -> "input.type"
  | Compose -> "input.type.compose"
  | Compose_start -> "input.type.compose.start"

let classify_default_insert t ~now_ms =
  let recent_end =
    match t.ending with
    | Some ending -> ending.pending_change && now_ms -. ending.at_ms < 50.
    | None -> false
  in
  if not (composing t || recent_end) then (t, Type)
  else
    let ending =
      Option.map (fun ending -> { ending with pending_change = false }) t.ending
    in
    match t.phase with
    | Active active when active.first ->
        ({ ending; phase = Active { active with first = false } }, Compose_start)
    | phase -> ({ ending; phase }, Compose)

let has_pending_change t =
  Option.fold ~none:false ~some:(fun ending -> ending.pending_change) t.ending
