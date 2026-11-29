(* A test-only ASCII edit script. The transformation rules are informed by
   @codemirror/state 6.7.6, src/change.ts. Copyright (C) 2018-2023 by
   Marijn Haverbeke and others, MIT License. *)

type step = Keep of int | Replace of int * string
type t = step list
type desc = Desc of t
type state_effect = string * int

let input_size = function Keep count | Replace (count, _) -> count

let output_size = function
  | Keep count -> count
  | Replace (_, text) -> String.length text

let length = List.fold_left (fun size step -> size + input_size step) 0

let add ?(join = false) step = function
  | out when step = Keep 0 || step = Replace (0, "") -> out
  | Keep last :: rest when match step with Keep _ -> true | _ -> false ->
      Keep (last + input_size step) :: rest
  | Replace (last_size, last_text) :: rest -> (
      match step with
      | Replace (size, text)
        when join || (last_size = 0 && size = 0) || (last_text = "" && text = "")
        ->
          Replace (last_size + size, last_text ^ text) :: rest
      | _ -> step :: Replace (last_size, last_text) :: rest)
  | out -> step :: out

let empty = function [] | [ Keep _ ] -> true | _ -> false

let apply changes doc =
  let result = Buffer.create (String.length doc) in
  let consumed =
    List.fold_left
      (fun offset -> function
        | Keep size ->
            Buffer.add_substring result doc offset size;
            offset + size
        | Replace (size, text) ->
            Buffer.add_string result text;
            offset + size)
      0 changes
  in
  if consumed <> String.length doc then invalid_arg "edit script input size";
  Buffer.contents result

(* Run two edit scripts through the same intermediate document. When a
   replacement is split, its input or output belongs to the first piece;
   subsequent pieces extend that same replacement. *)
let compose first second =
  let rec loop join out first second =
    match (first, second) with
    | [], [] -> List.rev out
    | (Replace (_, "") as step) :: first, _ ->
        loop join (add ~join step out) first second
    | _, (Replace (0, _) as step) :: second ->
        loop join (add ~join step out) first second
    | a :: first, b :: second ->
        let used = min (output_size a) (input_size b) in
        let input_count =
          match a with Keep _ -> used | Replace (size, _) -> size
        in
        let output =
          match (a, b) with
          | Keep _, Keep _ -> Keep used
          | Replace (_, text), Keep _ ->
              Replace (input_count, String.sub text 0 used)
          | _, Replace (_, text) -> Replace (input_count, text)
        in
        let first, split_first =
          match a with
          | Keep size when size > used -> (Keep (size - used) :: first, false)
          | Replace (_, text) when String.length text > used ->
              let suffix = String.sub text used (String.length text - used) in
              (Replace (0, suffix) :: first, true)
          | _ -> (first, false)
        in
        let second, split_second =
          match b with
          | Keep size when size > used -> (Keep (size - used) :: second, false)
          | Replace (size, _) when size > used ->
              (Replace (size - used, "") :: second, true)
          | _ -> (second, false)
        in
        let added = add ~join output out in
        let grew = match added with _ :: tail -> tail == out | [] -> false in
        loop
          ((split_first || split_second) && (join || grew))
          added first second
    | _ ->
        invalid_arg
          "cannot compose edit scripts of different intermediate sizes"
  in
  if empty first then second
  else if empty second then first
  else loop false [] first second

type progress = Fresh | Covered | Emitted

(* Cover a prefix of the local script with a foreign edit. Local insertions
   entirely covered by that edit are emitted after its replacement text. *)
let rec cover size out local progress =
  if size = 0 then (out, local, progress)
  else
    match local with
    | [] -> invalid_arg "cannot map edit scripts of different input sizes"
    | Keep n :: rest when n > size -> (out, Keep (n - size) :: rest, Fresh)
    | Keep n :: rest -> cover (size - n) out rest Fresh
    | Replace (n, text) :: rest when n > size ->
        let progress = if progress = Emitted then Emitted else Covered in
        (out, Replace (n - size, text) :: rest, progress)
    | Replace (n, text) :: rest ->
        cover (size - n) (add (Replace (0, text)) out) rest Fresh

(* Consume a local replacement up to the next interfering edit. Count only
   bytes that survived the foreign edit as bytes to remove on the new input. *)
let rec removable size kept = function
  | Keep n :: rest when size > 0 ->
      let used = min size n in
      let rest = if n = used then rest else Keep (n - used) :: rest in
      removable (size - used) (kept + used) rest
  | Replace (n, "") :: rest when n < size -> removable (size - n) kept rest
  | rest -> (size, kept, rest)

let map ~before changes over =
  let foreign_first progress local n =
    match local with
    | Replace (m, _) :: _ ->
        progress = Emitted
        || (progress = Fresh && (n < m || (n = m && not before)))
    | _ -> true
  in
  let rec loop out progress local foreign =
    match (local, foreign) with
    | [], [] -> List.rev out
    | Keep a :: ls, Keep b :: rs ->
        let shared = min a b in
        let rest n tail =
          if n = shared then tail else Keep (n - shared) :: tail
        in
        loop (add (Keep shared) out) Fresh (rest a ls) (rest b rs)
    | _, Replace (n, text) :: rs when foreign_first progress local n ->
        let out, local, progress =
          cover n (add (Keep (String.length text)) out) local progress
        in
        loop out progress local rs
    | Replace (n, text) :: ls, _ ->
        let left, removed, foreign = removable n 0 foreign in
        let out = add (Replace (removed, text)) out in
        if left = 0 then loop out Fresh ls foreign
        else loop out Emitted (Replace (left, "") :: ls) foreign
    | _ -> invalid_arg "cannot map edit scripts of different input sizes"
  in
  if length changes <> length over then invalid_arg "edit script input size";
  if empty over then changes else loop [] Fresh changes over

let of_specs length specs =
  let flush total pos steps =
    let part = List.rev (add (Keep (length - pos)) steps) in
    compose total (map ~before:false part total)
  in
  let rec loop total pos steps = function
    | [] -> flush total pos steps
    | (from, into, text) :: rest when from = into && text = "" ->
        loop total pos steps rest
    | (from, into, text) :: rest as pending ->
        if from < 0 || into < from || into > length then
          invalid_arg "edit range";
        if from < pos then loop (flush total pos steps) 0 [] pending
        else
          let steps = add (Keep (from - pos)) steps in
          loop total into (add (Replace (into - from, text)) steps) rest
  in
  loop [ Keep length ] 0 [] specs

module Ops = struct
  type change_set = t
  type change_desc = desc
  type nonrec state_effect = state_effect
  type error = string

  let describe changes =
    Desc
      (List.map
         (function
           | Keep n -> Keep n
           | Replace (n, text) ->
               Replace (n, String.make (String.length text) '\000'))
         changes)

  let attempt f = try Ok (f ()) with Invalid_argument reason -> Error reason
  let compose_desc (Desc a) (Desc b) = attempt (fun () -> Desc (compose a b))

  let map_desc ~before (Desc a) ~over:(Desc b) =
    attempt (fun () -> Desc (map ~before a b))

  let map_changes changes ~over:(Desc over) =
    attempt (fun () -> map ~before:false changes over)

  (* Attach an effect to the following byte, or to the end of the document. *)
  let map_effect (label, pos) ~over:(Desc over) =
    let rec loop pos output = function
      | [] -> Some (label, output)
      | Keep n :: _ when pos < n -> Some (label, output + pos)
      | Replace (n, _) :: _ when pos < n -> None
      | step :: rest ->
          loop (pos - input_size step) (output + output_size step) rest
    in
    loop pos 0 over
end
