(** JavaScript and TypeScript snippet definitions from the pinned language package. *)

module Autocomplete = Codemirror_ml_autocomplete

type t = {
  template : Autocomplete.Snippet.template;
  label : Autocomplete.Completion.text;
  detail : Autocomplete.Completion.text;
}

val javascript : t list
val typescript : t list
(** TypeScript adds three snippets after the JavaScript set. *)

val completions :
  ('view, 'node) Autocomplete.Editor.host ->
  typescript:bool ->
  ('view, 'node) Autocomplete.Completion.t list
(** Snippets followed by keyword completions, in upstream order. *)

val completion_source : typescript:bool -> Autocomplete.Editor.source
(** Complete snippets and keywords in eligible syntax contexts. *)
