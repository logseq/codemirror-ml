(* From @codemirror/legacy-modes 6.5.5, mode/mbox.js.
   Copyright (C) 2018-2021 by Marijn Haverbeke and others. See LICENSE. *)

module Stream = Mode.Stream
module Text = Mode.Text

type header = Subject | Plain | Addresses
type phase = Outside | Envelope | Header of header
type state = { mutable phase : phase }

let address_headers =
  [
    "From";
    "Sender";
    "Reply-To";
    "To";
    "Cc";
    "Bcc";
    "Message-ID";
    "In-Reply-To";
    "References";
    "Resent-From";
    "Resent-Sender";
    "Resent-To";
    "Resent-Cc";
    "Resent-Bcc";
    "Resent-Message-ID";
    "Return-Path";
    "Received";
  ]

let plain_headers = [ "Date"; "Subject"; "Comments"; "Keywords"; "Resent-Date" ]
let separator = Mode.text "From "

let standard_headers =
  let convert classify names =
    List.map (fun name -> (Mode.text name, classify name)) names
  in
  convert
    (fun name -> if name = "Subject" then Subject else Plain)
    plain_headers
  @ convert (fun _ -> Addresses) address_headers

let unit_at text index =
  if index < Text.length text then Text.get text index else -1

let line_terminator = function 10 | 13 | 0x2028 | 0x2029 -> true | _ -> false

let header_name text start =
  let rec find_colon index =
    match unit_at text index with
    | -1 -> None
    | 58 when index = start -> None
    | 58 -> Some index
    | _ -> find_colon (index + 1)
  in
  find_colon start

let read_header stream previous text start =
  let recognized =
    match header_name text start with
    | Some colon -> (
        let name = Text.sub text start (colon - start) in
        let standard =
          if unit_at text (colon + 1) = 32 then
            List.find_map
              (fun (field, kind) ->
                if Text.equal name field then Some kind else None)
              standard_headers
          else None
        in
        match (standard, previous) with
        | Some kind, _ -> Some (colon + 2, kind)
        | None, (Header _ | Envelope) -> Some (colon + 1, Addresses)
        | None, Outside -> None)
    | None -> None
  in
  match recognized with
  | Some (stop, kind) ->
      Stream.set_pos stream stop;
      (Header kind, Some "atom")
  | None ->
      Stream.skip_to_end stream;
      (Outside, None)

let email_bounds text start =
  let rec scan_run first index address dot_barrier =
    match unit_at text index with
    | -1 | 32 -> (index, address, dot_barrier)
    | unit ->
        let next = unit_at text (index + 1) in
        let address =
          address || (unit = 64 && index > first && next <> 32 && next <> -1)
        in
        scan_run first (index + 1) address (dot_barrier || line_terminator unit)
  in
  let rec find index =
    match unit_at text index with
    | -1 -> None
    | 32 -> find (index + 1)
    | _ ->
        let stop, address, dot_barrier = scan_run index index false false in
        if address then Some (index, stop)
        else if dot_barrier then None
        else find stop
  in
  find start

let bracketed_bounds text start =
  let rec find_close open_at index =
    match unit_at text index with
    | -1 -> None
    | unit when line_terminator unit -> None
    | 62 -> Some (open_at, index + 1)
    | _ -> find_close open_at (index + 1)
  in
  let rec find_open index =
    match unit_at text index with
    | -1 -> None
    | unit when line_terminator unit -> None
    | 60 -> find_close index (index + 1)
    | _ -> find_open (index + 1)
  in
  find_open start

let token stream state =
  let text = Stream.string stream in
  let start = Stream.pos stream in
  let finish style =
    Stream.skip_to_end stream;
    style
  in
  let consume stop style =
    Stream.set_pos stream stop;
    Some style
  in
  let highlight find_bounds base link =
    match find_bounds text start with
    | Some (open_at, stop) when open_at = start -> consume stop link
    | Some (open_at, _) -> consume open_at base
    | None -> finish (Some base)
  in
  if Stream.sol stream then (
    let first = unit_at text start in
    match state.phase with
    | Header _ when first = 32 || first = 9 ->
        Stream.set_pos stream (start + 1);
        None
    | previous ->
        if Stream.match_string stream separator then (
          state.phase <- Envelope;
          Some "atom")
        else
          let phase, style = read_header stream previous text start in
          state.phase <- phase;
          style)
  else
    match state.phase with
    | Outside -> finish None
    | Envelope -> highlight email_bounds "atom" "link"
    | Header Subject -> finish (Some "header")
    | Header Plain -> finish (Some "string")
    | Header Addresses -> highlight bracketed_bounds "string" "string link"

let mbox =
  Mode.Parser.create ~name:"mbox"
    ~language_data:
      (Mode.data ~autocomplete:(address_headers @ plain_headers) [])
    ~blank_line:(fun state _ -> state.phase <- Outside)
    ~start_state:(fun _ -> { phase = Outside })
    ~copy_state:(fun state -> { phase = state.phase })
    token
