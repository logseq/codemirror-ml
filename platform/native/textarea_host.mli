(** EditorView adapter for a retained toolkit's native multiline text leaf.
    The editor owns text, selection and transactions. The leaf shapes and
    paints the document and provides focus, caret, scrolling and text entry. *)

type t

type snapshot = { text : string; anchor : int; head : int; revision : Input.revision }
(** An immutable UTF-8 projection of the editor's document and directed
    main selection. Offsets index bytes. An unpaired UTF-16 surrogate
    paints as U+FFFD, and an endpoint inside a pair projects to the start
    of the scalar. Both remain lossless in the editor model. *)

type edit = { from : int; to_ : int; insert : string }
(** Replacement in the previous UTF-8 projection. *)

type proposal_error =
  | Destroyed
  | Stale_text
  | Invalid_range
  | Invalid_utf8 of Codemirror_unicode.Utf16.utf8_error

val create :
  bounds:Geometry.rect ->
  clock:Clock.t ->
  ?request_focus:(prevent_scroll:bool -> unit) ->
  ?keyboard_platform:Codemirror_ml_view.Keymap.platform ->
  ?state:Codemirror_ml_state.Editor_state.t ->
  ?doc:Codemirror_ml_state.Text.t ->
  ?selection:Codemirror_ml_state.Editor_selection.t ->
  ?extensions:Codemirror_ml_state.Extension.t ->
  unit -> t
(** Create on the toolkit UI domain. Drive [resize] with the allocated
    text viewport. Geometry for editor extensions is the retained host's
    reference geometry. The native leaf owns screen hit-testing and paint. *)

val editor : t -> Codemirror_ml_view.Editor_view.t
val snapshot : t -> snapshot

val propose :
  t ->
  revision:Input.revision ->
  previous_text:string ->
  ?edit:edit ->
  ?source:Input.text_edit_source ->
  anchor:int ->
  head:int ->
  unit ->
  (Input.disposition, proposal_error) result
(** Submit a synchronous native edit or selection proposal against the
    revision of the last snapshot presented to the leaf. The endpoints
    are byte offsets in the native text after the proposed edit. CR, LF and
    CRLF become logical line breaks. Offsets must be scalar boundaries.
    An endpoint inside a normalized line separator maps to the preceding line.
    Read [snapshot] afterwards even when a proposal was rejected or a
    transaction filter produced a different update. *)

val set_focus : t -> content_focused:bool -> window_focused:bool -> unit
(** Report actual toolkit focus. A focus request from [editor] only invokes
    the callback supplied to [create], if supplied. *)

val key_down : t -> Input.keyboard -> Input.disposition
(** Give CodeMirror keymaps and event handlers first refusal. The toolkit
    may apply a native fallback if the result allows the default. *)

val resize : t -> bounds:Geometry.rect -> unit
val scroll_by : t -> Geometry.point -> Geometry.point
(** Update the reference viewport after scrolling the leaf. Return the
    movement applied by the reference layout in unscaled logical pixels. *)

val destroy : t -> (unit, Codemirror_ml_view.Editor_view.update_error) result
