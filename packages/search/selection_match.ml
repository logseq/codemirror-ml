(* Based on CodeMirror selection-match.ts at
   d1153bef3f36e9576108f928f0bc3251ff7ba4c9.
   Copyright (C) 2018-2021 Marijn Haverbeke and others. MIT license. *)

type span = Search_text.span = { from : int; to_ : int }
type selection = { anchor : int; head : int }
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
