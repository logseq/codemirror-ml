module Editor_state = Codemirror_ml_state.Editor_state
module Text = Codemirror_ml_state.Text
module Utf16 = Codemirror_ml_state.Utf16

type ('view, 'node) editor_source =
  (Editor_state.t, 'view, 'node, Codemirror_ml_state.Change_desc.t) Completion.source

type ('view, 'node) host = {
  apply_snippet :
    Snippet.template -> 'view -> ('view, 'node) Completion.t ->
    from:int -> to_:int -> unit;
}

type source = { run : 'view 'node. ('view, 'node) host -> ('view, 'node) editor_source }

let language_data = Codemirror_ml_state.Typed_key.create ()

let sources_at state ~pos = Editor_state.language_data_at state language_data pos

let slice state ~from ~to_ =
  Editor_state.slice_doc state ~from ~to_ () |> Utf16.to_code_units

let line_start state pos = (Text.line_bounds_at (Editor_state.doc state) pos).from

let complete_from_list options =
  Completion.complete_from_list ~slice ~line_start options

let snippet_completion host template completion =
  { completion with Completion.apply = Custom (host.apply_snippet template) }
