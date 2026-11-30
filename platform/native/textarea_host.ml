module State = Codemirror_ml_state
module Utf16 = Codemirror_unicode.Utf16
module View = Codemirror_ml_view.Editor_view

type snapshot = { text : string; anchor : int; head : int; revision : Input.revision }
type edit = { from : int; to_ : int; insert : string }

type proposal_error =
  | Destroyed
  | Stale_text
  | Invalid_range
  | Invalid_utf8 of Utf16.utf8_error

type projection = { text : string; byte_offsets : int array }

type t = {
  retained : unit Retained_host.t;
  mutable cached : (State.Text.t * projection) option;
}

let create ~bounds ~clock ?(request_focus = fun ~prevent_scroll:_ -> ())
    ?keyboard_platform ?state ?doc
    ?selection ?extensions () =
  let retained =
    Retained_host.create ~bounds ~clock ~request_focus ?keyboard_platform ?state
      ?doc ?selection ?extensions ()
  in
  { retained; cached = None }

let editor t = Retained_host.editor t.retained

let project doc =
  let units = State.Text.to_string doc in
  let length = Utf16.length units in
  let text = Buffer.create length in
  let byte_offsets = Array.make (length + 1) 0 in
  let rec loop pos =
    let byte = Buffer.length text in
    byte_offsets.(pos) <- byte;
    if pos < length then (
      let point = Option.get (Utf16.code_point_at units pos) in
      let size = Utf16.code_point_size point in
      if size = 2 then byte_offsets.(pos + 1) <- byte;
      let uchar =
        if Uchar.is_valid point then Uchar.of_int point else Uchar.rep
      in
      Buffer.add_utf_8_uchar text uchar;
      loop (pos + size))
  in
  loop 0;
  { text = Buffer.contents text; byte_offsets }

let projection t doc =
  match t.cached with
  | Some (cached_doc, projection) when cached_doc == doc -> projection
  | _ ->
      let projection = project doc in
      t.cached <- Some (doc, projection);
      projection

let main state =
  State.Editor_selection.main (State.Editor_state.selection state)

let snapshot t =
  let state = View.state (editor t) in
  let { text; byte_offsets } = projection t (State.Editor_state.doc state) in
  let selection = main state in
  let revision =
    match Retained_host.surrounding_text t.retained with
    | Some surrounding -> surrounding.revision
    | None -> 0
  in
  { text; anchor = byte_offsets.(State.Selection_range.anchor selection);
    head = byte_offsets.(State.Selection_range.head selection); revision }

let utf16_offset { byte_offsets; text } byte =
  if byte < 0 || byte > String.length text then Error Invalid_range
  else
    let rec search lo hi =
      if lo = hi then
        if byte_offsets.(lo) = byte then Ok lo else Error Invalid_range
      else
        let mid = lo + ((hi - lo) / 2) in
        if byte_offsets.(mid) < byte then search (mid + 1) hi
        else search lo mid
    in
    search 0 (Array.length byte_offsets - 1)

let decode text = Result.map_error (fun e -> Invalid_utf8 e) (Utf16.of_utf8 text)
let ( let* ) = Result.bind

let selection offset anchor head =
  let* anchor = offset anchor in
  let* head = offset head in
  Ok { Geometry.anchor; head; affinity = Geometry.Neutral }

let inserted_offset source inserted offset =
  let length = Utf16.length source in
  if length = State.Text.length inserted then offset
  else
    let rec scan line removed =
      let stop = (State.Text.line_bounds inserted line).to_ in
      let raw_stop = stop + removed in
      if offset <= raw_stop then offset - removed
      else
        let width =
          if raw_stop + 1 < length && Utf16.get source raw_stop = 13
                  && Utf16.get source (raw_stop + 1) = 10 then 2
          else 1
        in
        if offset < raw_stop + width then stop
        else scan (line + 1) (removed + width - 1)
    in
    scan 1 0

let propose t ~revision ~previous_text ?edit ?(source = `Typing) ~anchor ~head () =
  let view = editor t in
  if View.destroyed view then Error Destroyed
  else
    let state = View.state view in
    let projected = projection t (State.Editor_state.doc state) in
    if previous_text <> projected.text then Error Stale_text
    else
      match Retained_host.surrounding_text t.retained with
      | None -> Error Stale_text
      | Some current when current.revision <> revision -> Error Stale_text
      | Some _ ->
          let offset = utf16_offset projected in
          let emit event = Ok (Retained_host.emit t.retained event) in
          match edit with
          | None ->
              let current = snapshot t in
              if anchor = current.anchor && head = current.head then Ok Input.pass
              else
                let* selected = selection offset anchor head in
                emit (Input.Selection_changed { revision; selection = Some selected })
          | Some { from; to_; insert } ->
              let* from_pos = offset from in
              let* to_pos = offset to_ in
              if to_pos < from_pos then Error Invalid_range
              else
                let* inserted = decode insert in
                let insert_end = from + String.length insert in
                let normalized = State.Text.of_string inserted in
                let shift = State.Text.length normalized - (to_pos - from_pos) in
                let post_length = insert_end + (String.length projected.text - to_) in
                let new_offset byte =
                  if byte < 0 || byte > post_length then Error Invalid_range
                  else if byte <= from then offset byte
                  else if byte >= insert_end then
                    let* old_pos = offset (to_ + (byte - insert_end)) in
                    Ok (old_pos + shift)
                  else
                    let prefix_length = byte - from in
                    let is_continuation =
                      Char.code insert.[prefix_length] land 0xc0 = 0x80
                    in
                    if is_continuation then Error Invalid_range
                    else
                      let* prefix = decode (String.sub insert 0 prefix_length) in
                      let pos = inserted_offset inserted normalized (Utf16.length prefix) in
                      Ok (from_pos + pos)
                in
                let* selected = selection new_offset anchor head in
                let replace = { Geometry.from = from_pos; to_ = to_pos } in
                let before =
                  if source = `Typing && State.Text.length normalized > 0
                     && State.Text.lines normalized = 1
                     && State.Editor_state.facet state View.editable
                     && not (State.Editor_state.read_only state)
                  then Retained_host.emit t.retained
                    (Input.Before_edit
                       { action = Insert_text; revision; ranges = [replace];
                         text = Some inserted; transfer = None })
                  else Input.pass
                in
                if before.prevent_default then Ok before
                else emit (Input.Text_edit_lines
                  ({ revision; replace; insert = inserted; selection = Some selected }, source))

let set_focus t ~content_focused ~window_focused =
  if not (View.destroyed (editor t)) then (
    let host = Retained_host.host t.retained in
    let focus = { Input.content_focused; window_focused } in
    if host.input.focus () <> focus then
      let target =
        if content_focused then Some (host.surface.root Surface.Content) else None
      in
      ignore (Retained_host.emit t.retained ?target (Input.Focus_changed focus)))

let key_down t key = Retained_host.emit t.retained (Input.Key_down key)
let resize t ~bounds = Retained_host.resize t.retained ~bounds
let scroll_by t delta = Retained_host.scroll_by t.retained delta

let destroy t =
  match View.destroy (editor t) with
  | Ok () -> t.cached <- None; Ok ()
  | Error _ as error -> error
