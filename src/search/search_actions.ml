(* Based on CodeMirror search.ts and selection-match.ts at
   d1153bef3f36e9576108f928f0bc3251ff7ba4c9.
   Copyright (C) 2018-2021 Marijn Haverbeke and others. MIT license. *)

type span = { from : int; to_ : int }
type selection = { anchor : int; head : int }
type 'a matched = { span : span; precise : bool; content : 'a }
type 'text regex_match = { full_match : 'text; captures : 'text option array }
type 'text edit = { span : span; insert : 'text }

type 'text replace_next_plan =
  | Declined
  | Planned of { edit : 'text edit option; next : span option }

let replace_next ~read_only ~selected ~next_match ~replacement =
  let advance span = Option.map (fun (result : _ matched) -> result.span) (next_match span) in
  if read_only then Declined
  else
    match next_match { selected with to_ = selected.from } with
    | None -> Declined
    | Some { span; precise = false; _ } ->
      Planned { edit = None; next = advance span }
    | Some { span; precise = true; content } when span = selected ->
      let edit = Some { span; insert = replacement content } in
      Planned { edit; next = advance span }
    | Some { span; _ } -> Planned { edit = None; next = Some span }

let replace_all ~read_only ~matches ~replacement =
  if read_only then []
  else
    Seq.fold_left
      (fun edits { span; precise; content } ->
        if precise then { span; insert = replacement content } :: edits else edits)
      [] matches
    |> List.rev

module type Text = sig
  type t

  val length : t -> int
  val get : t -> int -> int
  val slice : t -> from:int -> to_:int -> t
  val concat : t list -> t
  val of_ascii : string -> t
end

module Replacement (Text : Text) = struct
  let expand_regex ~unquoted { full_match; captures } =
    let length = Text.length unquoted and capture_count = Array.length captures in
    let dollar = Char.code '$' and ampersand = Char.code '&' in
    let zero = Char.code '0' and nine = Char.code '9' in
    let slice from to_ = Text.slice unquoted ~from ~to_ in
    let is_digit pos =
      pos < length && let unit = Text.get unquoted pos in zero <= unit && unit <= nine
    in
    let rec digit_end pos = if is_digit pos then digit_end (pos + 1) else pos in
    let rec longest_group pos stop group =
      if pos = stop then group, pos
      else
        let digit = Text.get unquoted pos - zero in
        (* Bound the prefix before multiplying, including templates with an
           arbitrarily long run of digits. Leading zeros are significant. *)
        if group > capture_count / 10 ||
           (group = capture_count / 10 && digit > capture_count mod 10)
        then group, pos
        else longest_group (pos + 1) stop ((group * 10) + digit)
    in
    let rec scan start pos parts =
      if pos >= length - 1 then Text.concat (List.rev (slice start length :: parts))
      else if Text.get unquoted pos <> dollar then scan start (pos + 1) parts
      else
        let following = Text.get unquoted (pos + 1) in
        if following = dollar || following = ampersand then
          let insert = if following = dollar then slice pos (pos + 1) else full_match in
          scan (pos + 2) (pos + 2) (insert :: slice start pos :: parts)
        else if is_digit (pos + 1) then
          let stop = digit_end (pos + 1) in
          let group, suffix = longest_group (pos + 1) stop 0 in
          if group = 0 then scan start stop parts
          else
            let insert =
              match captures.(group - 1) with
              | Some capture -> capture
              | None -> Text.of_ascii "undefined"
            in
            scan suffix stop (insert :: slice start pos :: parts)
        else scan start (pos + 1) parts
    in
    scan 0 0 []
end

type occurrence =
  | No_occurrence
  | Expand_words of selection list
  | Append_secondary of span

let selection_span { anchor; head } = { from = min anchor head; to_ = max anchor head }

let next_occurrence ~document_length ~selections ~main ~slice ~equal ~word_at ~matches =
  match selections with
  | [] -> No_occurrence
  | _ when List.exists (fun { anchor; head } -> anchor = head) selections ->
    let expanded =
      List.map
        (fun { head; _ } ->
          match word_at head with
          | Some { from; to_ } -> { anchor = from; head = to_ }
          | None -> { anchor = head; head })
        selections
    in
    if expanded = selections then No_occurrence else Expand_words expanded
  | first :: rest ->
    let query = slice (selection_span first) in
    if not (List.for_all (fun range -> equal (slice (selection_span range)) query) rest)
    then No_occurrence
    else
      let last = selection_span (List.fold_left (fun _ range -> range) first rest) in
      let full_word = word_at main.head = Some (selection_span main) in
      let accepts ~wrapped span =
        (not wrapped ||
         not (List.exists (fun range -> (selection_span range).from = span.from) selections)) &&
        (not full_word || word_at span.from = Some span)
      in
      match Seq.find (accepts ~wrapped:false) (matches query { from = last.to_; to_ = document_length }) with
      | Some span -> Append_secondary span
      | None ->
        match Seq.find (accepts ~wrapped:true) (matches query { from = 0; to_ = max 0 (last.from - 1) }) with
        | Some span -> Append_secondary span
        | None -> No_occurrence

let select_selection_matches ~document_length ~selections ~slice ~matches =
  match selections with
  | [ range ] when range.anchor <> range.head ->
    let selected = selection_span range in
    let rec gather count main ranges cursor =
      match cursor () with
      | Seq.Nil -> Some (List.rev ranges, main)
      | Seq.Cons _ when count > 1000 -> None
      | Seq.Cons (span, rest) ->
        let main = if span.from = selected.from then count else main in
        gather (count + 1) main (span :: ranges) rest
    in
    gather 0 0 [] (matches (slice selected) { from = 0; to_ = document_length })
  | _ -> None
