(* Ported from @codemirror/state 6.7.6, src/change.ts, MIT.
   See change_sections.ml for the upstream copyright and license. *)

type t = Change_sections.t
type insert = String of Utf16.t | Text of Text.t

type spec =
  | Edit of { from : int; to_ : int option; insert : insert option }
  | Set of t
  | Specs of spec list

let desc t = Change_desc.Internal.of_sections (Change_sections.layout t)

(* The upstream set's inherited methods can return the set itself with the
   narrower ChangeDesc type. Preserve its payloads through that description. *)
let as_set_desc t =
  Change_desc.Internal.of_set_sections (Change_sections.layout t)
    (Change_sections.payload t)

let length t = Change_desc.length (desc t)
let new_length t = Change_desc.new_length (desc t)
let is_empty t = Change_desc.is_empty (desc t)
let iter_gaps t f = Change_desc.iter_gaps (desc t) f

let iter_changed_ranges t ?individual f =
  Change_desc.iter_changed_ranges (desc t) ?individual f

let inverted_desc t = Change_desc.inverted (desc t)
let compose_desc t other = Change_desc.compose (as_set_desc t) other
let map_pos t ?assoc pos = Change_desc.map_pos (desc t) ?assoc pos

let map_pos_tracked t ~assoc ~mode pos =
  Change_desc.map_pos_tracked (desc t) ~assoc ~mode pos

let touches_range t ~from ?to_ () =
  Change_desc.touches_range (desc t) ~from ?to_ ()

let iter_changes t ?(individual = false) f =
  Change_sections.iter_changes t ~individual
    (fun from_a to_a from_b to_b text ->
      f from_a to_a from_b to_b (Option.value text ~default:Text.empty))

type apply_batch = {
  old_start : int;
  old_end : int;
  new_start : int;
  line : Text.line;
  fragments : Text.t list;
}

let apply t doc =
  if length t <> Text.length doc then
    invalid_arg "Applying change set to a document with the wrong length";
  let output = ref doc and pending = ref None in
  let replace ~from ~old_width text =
    output := Text.replace !output ~from ~to_:(from + old_width) text
  in
  (* Rebuild each run of same-line edits once, using slices of the unchanged
     gaps. Apply structural line edits individually to preserve tree balancing. *)
  let flush batch =
    let replacement = Change_sections.concat_texts_rev batch.fragments in
    replace ~from:batch.new_start
      ~old_width:(batch.old_end - batch.old_start)
      replacement
  in
  iter_changes t (fun from_a to_a from_b _ text ->
      let on_pending = function
        | Some batch -> from_a >= batch.old_end && from_a <= batch.line.to_
        | None -> false
      in
      let previous = !pending in
      let same_line = on_pending previous in
      let candidate =
        match previous with
        | Some batch when same_line -> Some batch.line
        | _ when from_a >= 0 && from_a <= Text.length doc ->
            Some (Text.line_at doc from_a)
        | _ -> None
      in
      match candidate with
      | Some line when to_a >= from_a && to_a <= line.to_ && Text.lines text = 1
        -> (
          match previous with
          | Some batch when same_line ->
              let gap =
                Utf16.sub line.text
                  (batch.old_end - line.from)
                  (from_a - batch.old_end)
              in
              let fragments =
                if Utf16.length gap = 0 then batch.fragments
                else Text.of_lines [ gap ] :: batch.fragments
              in
              pending :=
                Some
                  { batch with old_end = to_a; fragments = text :: fragments }
          | _ ->
              Option.iter flush previous;
              pending :=
                Some
                  {
                    old_start = from_a;
                    old_end = to_a;
                    new_start = from_b;
                    line;
                    fragments = [ text ];
                  })
      | _ ->
          Option.iter flush previous;
          pending := None;
          replace ~from:from_b ~old_width:(to_a - from_a) text);
  Option.iter flush !pending;
  !output

let invert t doc =
  let rec loop pos acc = function
    | [] -> Change_sections.with_payloads (List.rev acc)
    | (length, inserted) :: rest ->
        let end_ = pos + length in
        let part : Change_sections.part =
          if inserted < 0 then
            { old_length = length; inserted_length = inserted; text = None }
          else
            {
              old_length = inserted;
              inserted_length = length;
              text =
                (if length = 0 then None
                 else Some (Text.slice doc ~from:pos ~to_:end_ ()));
            }
        in
        loop end_ (part :: acc) rest
  in
  loop 0 [] (Change_sections.layout t)

let as_sections desc =
  Change_sections.of_layout (Change_desc.Internal.sections desc)

let compose t other =
  if is_empty t then other
  else if is_empty other then t
  else Change_sections.compose t other

let map t ?(before = false) other =
  if Change_desc.is_empty other then t
  else Change_sections.map ~before t (as_sections other)

let map_desc t ?before other = Change_desc.map (as_set_desc t) ?before other

let filter t ranges =
  let kept, removed = Change_sections.filter t ranges in
  (kept, Change_desc.Internal.of_sections removed)

let of_spec ?line_separator ~length:doc_length spec =
  let line_separator =
    match line_separator with
    | Some separator when Utf16.length separator = 0 -> None
    | separator -> separator
  in
  let run = ref (Change_sections.builder ()) in
  let pos = ref 0 and total = ref None in
  let add_set set =
    total :=
      Some
        (match !total with
        | None -> set
        | Some previous -> compose previous (map set (desc previous)))
  in
  let flush ~force =
    if force || not (Change_sections.is_empty !run) then (
      if !pos < doc_length then
        Change_sections.add !run (doc_length - !pos) (-1) None;
      add_set (Change_sections.finish ~with_text:true !run);
      run := Change_sections.builder ();
      pos := 0)
  in
  let rec process = function
    | Specs specs -> List.iter process specs
    | Set set ->
        if length set <> doc_length then
          invalid_arg
            (Printf.sprintf "Mismatched change set length (got %d, expected %d)"
               (length set) doc_length);
        flush ~force:false;
        add_set set
    | Edit { from; to_; insert } ->
        let to_ = Option.value to_ ~default:from in
        if from > to_ || from < 0 || to_ > doc_length then
          invalid_arg
            (Printf.sprintf
               "Invalid change range %d to %d (in doc of length %d)" from to_
               doc_length);
        let text =
          match insert with
          | None -> Text.empty
          | Some (Text text) -> text
          | Some (String text) -> Text.of_string ?line_separator text
        in
        let inserted = Text.length text in
        if from <> to_ || inserted <> 0 then (
          if from < !pos then flush ~force:false;
          if from > !pos then Change_sections.add !run (from - !pos) (-1) None;
          let payload = if inserted = 0 then None else Some text in
          Change_sections.add !run (to_ - from) inserted payload;
          pos := to_)
  in
  process spec;
  flush ~force:(Option.is_none !total);
  match !total with Some set -> set | None -> assert false

let empty length =
  Change_sections.with_payloads
    (if length = 0 then []
     else [ { old_length = length; inserted_length = -1; text = None } ])

let to_string t = Change_desc.to_string (desc t)
let to_json = Change_sections.to_set_json

let of_json json =
  let invalid () = invalid_arg "Invalid JSON representation of ChangeSet" in
  let read_length field =
    match Change_sections.json_int field with
    | Some length -> length
    | None -> invalid ()
  in
  let read_line = function Json.String line -> line | _ -> invalid () in
  let read_part : Json.t -> Change_sections.part = function
    | Json.Array [ length ] ->
        { old_length = read_length length; inserted_length = 0; text = None }
    | Json.Array (length :: lines) ->
        let old_length = read_length length in
        let text = Text.of_lines (List.map read_line lines) in
        { old_length; inserted_length = Text.length text; text = Some text }
    | field ->
        { old_length = read_length field; inserted_length = -1; text = None }
  in
  match json with
  | Json.Array parts -> Change_sections.with_payloads (List.map read_part parts)
  | _ -> invalid ()
