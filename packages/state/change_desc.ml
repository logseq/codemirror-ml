(* Ported from @codemirror/state 6.7.6, src/change.ts, MIT.
   See change_sections.ml for the upstream copyright and license. *)

type t = Change_sections.t
type map_mode = Simple | Track_del | Track_before | Track_after
type touch = Untouched | Touched | Covered

module Internal = struct
  let of_sections = Change_sections.of_layout
  let of_set_sections = Change_sections.with_layout
  let sections = Change_sections.layout
end

let length t =
  List.fold_left
    (fun total (length, _) -> total + length)
    0 (Internal.sections t)

let new_length t =
  List.fold_left
    (fun total (length, inserted) ->
      total + if inserted < 0 then length else inserted)
    0 (Internal.sections t)

let is_empty t =
  match Internal.sections t with
  | [] -> true
  | [ (_, inserted) ] -> inserted < 0
  | _ -> false

let iter_gaps t f =
  let rec loop pos_a pos_b = function
    | [] -> ()
    | (length, inserted) :: rest ->
        let end_a = pos_a + length in
        if inserted < 0 then (
          f pos_a pos_b length;
          loop end_a (pos_b + length) rest)
        else loop end_a (pos_b + inserted) rest
  in
  loop 0 0 (Internal.sections t)

let without_payloads t = Internal.of_sections (Internal.sections t)

let iter_changed_ranges t ?(individual = false) f =
  Change_sections.iter_changes (without_payloads t) ~individual
    (fun from_a to_a from_b to_b _ -> f from_a to_a from_b to_b)

let inverted t =
  Internal.of_sections
    (List.map
       (fun (length, inserted) ->
         if inserted < 0 then (length, inserted) else (inserted, length))
       (Internal.sections t))

let compose t other =
  if is_empty t then other
  else if is_empty other then t
  else Change_sections.compose (without_payloads t) (without_payloads other)

let map t ?(before = false) other =
  if is_empty other && not (Change_sections.has_payloads t) then t
  else Change_sections.map ~before t other

let map_pos_tracked t ~assoc ~mode pos =
  let deleted start_a end_a =
    match mode with
    | Simple -> false
    | Track_del -> start_a < pos && pos < end_a
    | Track_before -> start_a < pos && pos <= end_a
    | Track_after -> pos < end_a
  in
  let rec loop pos_a pos_b = function
    | [] ->
        if pos > pos_a then
          invalid_arg
            (Printf.sprintf
               "Position %d is out of range for changeset of length %d" pos
               pos_a);
        Some pos_b
    | (length, inserted) :: rest ->
        let end_a = pos_a + length in
        if inserted < 0 then
          if end_a > pos then Some (pos_b + (pos - pos_a))
          else loop end_a (pos_b + length) rest
        else if deleted pos_a end_a then None
        else if end_a > pos || (end_a = pos && assoc < 0 && length = 0) then
          Some (if pos = pos_a || assoc < 0 then pos_b else pos_b + inserted)
        else loop end_a (pos_b + inserted) rest
  in
  loop 0 0 (Internal.sections t)

let map_pos t ?(assoc = -1) pos =
  match map_pos_tracked t ~assoc ~mode:Simple pos with
  | Some mapped -> mapped
  | None -> assert false

let touches_range t ~from ?(to_ = from) () =
  let rec loop pos = function
    | (length, inserted) :: rest when pos <= to_ ->
        let end_ = pos + length in
        if inserted >= 0 && end_ >= from then
          if pos < from && end_ > to_ then Covered else Touched
        else loop end_ rest
    | _ -> Untouched
  in
  loop 0 (Internal.sections t)

let to_string t =
  Internal.sections t
  |> List.map (fun (length, inserted) ->
      if inserted < 0 then string_of_int length
      else Printf.sprintf "%d:%d" length inserted)
  |> String.concat " "

let to_json t =
  let rec loop acc = function
    | [] -> Json.Array (List.rev acc)
    | (length, inserted) :: rest ->
        loop (Json.Int inserted :: Json.Int length :: acc) rest
  in
  if Change_sections.has_payloads t then Change_sections.to_set_json t
  else loop [] (Internal.sections t)

let of_json json =
  let invalid () = invalid_arg "Invalid JSON representation of ChangeDesc" in
  let rec read acc = function
    | [] -> List.rev acc
    | length :: inserted :: rest -> (
        match
          (Change_sections.json_int length, Change_sections.json_int inserted)
        with
        | Some length, Some inserted -> read ((length, inserted) :: acc) rest
        | _ -> invalid ())
    | _ -> invalid ()
  in
  match json with
  | Json.Array fields -> Internal.of_sections (read [] fields)
  | _ -> invalid ()
