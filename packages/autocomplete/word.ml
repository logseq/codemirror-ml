(* Ported from @codemirror/autocomplete src/word.ts at
   5e4c57ab8d0bfd0a8428c6c129741f4a47faa8fc.
   Copyright (C) 2018-2021 by Marijn Haverbeke and others. See LICENSE. *)

module State = Codemirror_ml_state
module Editor_state = State.Editor_state
module Text = State.Text
module Utf16 = State.Utf16
module Code_points = Set.Make (Int)

let match_window = 250
let scan_window = 50_000
let max_options = 2_000
let text_kind = [| 0x74; 0x65; 0x78; 0x74 |]
let basic_word = State.Char_category.categorizer ~word_chars:Utf16.empty

let word_predicate word_chars =
  let rec collect i extras =
    match Utf16.code_point_at word_chars i with
    | None -> extras
    | Some code ->
        collect (i + Utf16.code_point_size code) (Code_points.add code extras)
  in
  let extras = collect 0 Code_points.empty in
  fun text i ->
    let unit = Utf16.get text i in
    if unit < 0x80 then
      let word =
        (unit >= 0x41 && unit <= 0x5a)
        || (unit >= 0x61 && unit <= 0x7a)
        || (unit >= 0x30 && unit <= 0x39)
        || unit = 0x5f
        || Code_points.mem unit extras
      in
      if word then (true, 1) else (false, 1)
    else
      match Utf16.code_point_at text i with
      | None -> assert false
      | Some code ->
          let width = Utf16.code_point_size code in
          let word =
            Code_points.mem code extras
            || basic_word (Utf16.sub text i width) = State.Char_category.Word
          in
          (word, width)

let token_before doc pos word =
  let line = Text.line_bounds_at doc pos in
  let from = max line.from (pos - match_window) in
  let text = Text.slice_string doc ~from ~to_:pos () in
  let length = Utf16.length text in
  let rec scan i start =
    if i = length then Option.map (( + ) from) start
    else
      let matched, width = word text i in
      let start =
        if not matched then None
        else if Option.is_none start then Some i
        else start
      in
      scan (i + width) start
  in
  scan 0 None

module Seen = Hashtbl.MakeSeeded (struct
  type t = Utf16.t

  let equal = Utf16.equal

  (* Hash the whole word, including the suffix of identifiers with long
     common prefixes. *)
  let seeded_hash seed text =
    let hash = ref seed in
    for i = 0 to Utf16.length text - 1 do
      hash := ((!hash lsl 5) - !hash) lxor Utf16.get text i
    done;
    !hash
end)

let scan_boundary doc word =
  let length = Text.length doc in
  if length <= scan_window then (length, false)
  else if (Text.line_bounds_at doc scan_window).to_ = scan_window then
    (scan_window, false)
  else
    let boundary =
      Text.slice_string doc ~from:(scan_window - 1) ~to_:(scan_window + 2) ()
    in
    let from =
      if
        Option.fold ~none:false
          ~some:(fun code -> Utf16.code_point_size code = 2)
          (Utf16.code_point_at boundary 0)
      then 0
      else 1
    in
    (scan_window + from - 1, fst (word boundary from))

let collect_words doc word ~ignore_at =
  let limit, continues = scan_boundary doc word in
  let cursor = Text.iter_range doc ~from:0 ~to_:limit () in
  let seen = Seen.create ~random:true 64 in
  let count = ref 0 and options = ref [] in
  let store text offset from to_ =
    if offset + from <> ignore_at && (offset + to_ <> limit || not continues)
    then
      let label = Utf16.sub text from (to_ - from) in
      if not (Seen.mem seen label) then (
        Seen.add seen label ();
        incr count;
        options :=
          Completion.make ~kind:text_kind (Utf16.to_code_units label)
          :: !options)
  in
  let store_line text offset =
    let length = Utf16.length text in
    let rec scan i start =
      if !count < max_options then
        if i = length then
          Option.iter (fun from -> store text offset from i) start
        else
          let matched, width = word text i in
          let start =
            if matched then match start with Some _ -> start | None -> Some i
            else (
              Option.iter (fun from -> store text offset from i) start;
              None)
          in
          scan (i + width) start
    in
    scan 0 None
  in
  let rec scan offset =
    if !count < max_options then
      let cursor = Text.Cursor.next cursor in
      if not (Text.Cursor.done_ cursor) then (
        let text = Text.Cursor.value cursor in
        if not (Text.Cursor.line_break cursor) then store_line text offset;
        scan (offset + Utf16.length text))
  in
  scan 0;
  List.rev !options

let valid_word word units ~from:_ ~to_:_ _state =
  let text = Utf16.of_code_units units in
  let length = Utf16.length text in
  let rec scan i =
    i = length
    ||
    let matched, width = word text i in
    matched && scan (i + width)
  in
  length > 0 && scan 0

let complete_any_word (context : (_, _) Completion.context) =
  let state = context.state and pos = context.pos in
  let doc = Editor_state.doc state in
  let word_chars =
    match
      Editor_state.language_data_at state Editor_state.Language_data.word_chars
        pos
    with
    | chars :: _ -> chars
    | [] -> Utf16.empty
  in
  let word = word_predicate word_chars in
  match (token_before doc pos word, context.activation) with
  | None, Completion.Implicit -> Completion.Immediate None
  | token, _ ->
      let from = Option.value ~default:pos token in
      let options = collect_words doc word ~ignore_at:from in
      Completion.Immediate
        (Some (Completion.result ~from ~valid_for:(valid_word word) options))
