module State = Codemirror_ml_state
module Utf16 = Codemirror_unicode.Utf16

type document = {
  text : State.Text.t;
  block : (int * Utf16.t) ref;
}

type source = String of Utf16.t | Document of document | View of (int -> int)
type t = { source : source; offset : int; length : int }
type span = { from : int; to_ : int }

let of_view ~length ~get =
  if length < 0 then invalid_arg "Search_text.of_view";
  { source = View get; offset = 0; length }

let of_utf16 text = { source = String text; offset = 0; length = Utf16.length text }
let empty = of_utf16 Utf16.empty
let length text = text.length

let of_document text =
  { source = Document { text; block = ref (0, Utf16.empty) };
    offset = 0; length = State.Text.length text }

let read_document { text; block } index =
  (* Cache one immutable rope chunk. A miss seeks to the shared backing text. *)
  let start, contents = !block in
  if index >= start && index - start < Utf16.length contents then
    Utf16.get contents (index - start)
  else
    let ((from, contents) as chunk) = State.Text.chunk_at text index in
    block := chunk;
    Utf16.get contents (index - from)

let get text index =
  if index < 0 || index >= text.length then invalid_arg "Search_text.get";
  let index = text.offset + index in
  match text.source with
  | String text -> Utf16.get text index
  | Document doc -> read_document doc index
  | View read -> read index

let slice text ~from ~to_ =
  if from < 0 || to_ < from || to_ > text.length then
    invalid_arg "Search_text.slice";
  if from = 0 && to_ = text.length then text
  else { text with offset = text.offset + from; length = to_ - from }

let of_code_units units = of_utf16 (State.Utf16.of_code_units units)

let to_code_units text = Array.init text.length (get text)

let to_utf16 text =
  match text.source with
  | String contents ->
      if text.offset = 0 && text.length = Utf16.length contents then contents
      else Utf16.sub contents text.offset text.length
  | Document doc ->
      let start, contents = !(doc.block) in
      let relative = text.offset - start in
      if relative >= 0 && text.length <= Utf16.length contents - relative then
        Utf16.sub contents relative text.length
      else
        State.Text.slice_string doc.text ~from:text.offset
          ~to_:(text.offset + text.length) ()
  | View _ -> State.Utf16.of_code_units (to_code_units text)

let concat = function
  | [] -> empty
  | [ text ] -> text
  | texts -> of_utf16 (Utf16.concat (List.map to_utf16 texts))

let equal left right =
  let rec loop index =
    index = left.length || (get left index = get right index && loop (index + 1))
  in
  left == right || (left.length = right.length && loop 0)

let line_at text pos =
  if pos < 0 || pos > text.length then invalid_arg "Search_text.line_at";
  match text.source with
  | Document doc ->
      let ({ from; to_; _ } : State.Text.line_bounds) =
        State.Text.line_bounds_at doc.text (pos + text.offset)
      in
      { from = max 0 (from - text.offset);
        to_ = min text.length (to_ - text.offset) }
  | String _ | View _ ->
      let rec start pos =
        if pos = 0 || get text (pos - 1) = 10 then pos else start (pos - 1)
      in
      let rec finish pos =
        if pos = text.length || get text pos = 10 then pos else finish (pos + 1)
      in
      { from = start pos; to_ = finish pos }
