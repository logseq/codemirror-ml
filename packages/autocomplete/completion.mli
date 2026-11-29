(** Editor-neutral completion candidates, sources, and transaction planning. *)

type text = int array
(** UTF-16 code units, including isolated surrogates. Treat arrays passed to and
    returned by this module as immutable. *)

type 'a answer = Immediate of 'a | Async of ((('a, exn) result -> unit) -> unit)
(** An asynchronous producer reports success or failure to its continuation
    once. The host owns scheduling, publication and cancellation. *)

type activation = Implicit | Explicit

type 'node info_content = { node : 'node; destroy : (unit -> unit) option }
type section_rank = Default | Numeric of float | Dynamic

type 'node section =
  | Name of text
  | Section of 'node section_definition

and 'node section_definition =
  { name : text; rank : section_rank; header : ('node section_definition -> 'node) option }

type ('view, 'node) t =
  { label : text
  ; display_label : text option
  ; sort_text : text option
  ; detail : text option
  ; info : ('view, 'node) info option
  ; apply : ('view, 'node) apply
  ; kind : text option
  ; commit_characters : text list option
  ; boost : float option
  ; section : 'node section option
  }

and ('view, 'node) info =
  | Text of text
  | Render of (('view, 'node) t -> 'node info_content option answer)

and ('view, 'node) apply =
  | Default_label
  | Insert_text of text
  | Custom of ('view -> ('view, 'node) t -> from:int -> to_:int -> unit)

val make :
  ?display_label:text ->
  ?sort_text:text ->
  ?detail:text ->
  ?info:('view, 'node) info ->
  ?apply:('view, 'node) apply ->
  ?kind:text ->
  ?commit_characters:text list ->
  ?boost:float ->
  ?section:'node section ->
  text ->
  ('view, 'node) t

val displayed_label : ('view, 'node) t -> text
val sort_label : ('view, 'node) t -> text

type ('state, 'view) context =
  { state : 'state
  ; pos : int
  ; activation : activation
  ; view : 'view option
  ; aborted : unit -> bool
  ; on_abort : on_doc_change:bool -> (unit -> unit) -> unit
  }
(** Offsets refer to [state]. The view is absent for a synchronous update.
    [on_abort] requests notification, and [on_doc_change] opts the query into
    cancellation on every document edit. *)

type filter_mode = Filter | Unfiltered

type ('state, 'view, 'node, 'changes) source_result =
  { from : int
  ; to_ : int option
  ; options : ('view, 'node) t list
  ; valid_for : (text -> from:int -> to_:int -> 'state -> bool) option
  ; filter : filter_mode
  ; get_match : (('view, 'node) t -> Filter.span list option -> Filter.span list) option
  ; update :
      (('state, 'view, 'node, 'changes) source_result ->
       from:int -> to_:int -> ('state, 'view) context ->
       ('state, 'view, 'node, 'changes) source_result option) option
  ; map :
      (('state, 'view, 'node, 'changes) source_result -> 'changes ->
       ('state, 'view, 'node, 'changes) source_result option) option
  ; commit_characters : text list option
  }
(** [from] and [to_] delimit the text used to filter and apply the result.
    An absent end uses the query position. [valid_for] tests a mapped slice
    before [update] runs. Use [valid_for] with filtered results. Returning
    [None] from [map] invalidates the result on that edit. [get_match] receives
    [None] for unfiltered options or the original label highlights when a
    display label is supplied. *)

type ('state, 'view, 'node, 'changes) source =
  ('state, 'view) context -> ('state, 'view, 'node, 'changes) source_result option answer

val result :
  ?to_:int ->
  ?valid_for:(text -> from:int -> to_:int -> 'state -> bool) ->
  ?filter:filter_mode ->
  ?get_match:(('view, 'node) t -> Filter.span list option -> Filter.span list) ->
  ?update:(('state, 'view, 'node, 'changes) source_result ->
           from:int -> to_:int -> ('state, 'view) context ->
           ('state, 'view, 'node, 'changes) source_result option) ->
  ?map:(('state, 'view, 'node, 'changes) source_result -> 'changes ->
        ('state, 'view, 'node, 'changes) source_result option) ->
  ?commit_characters:text list ->
  from:int ->
  ('view, 'node) t list ->
  ('state, 'view, 'node, 'changes) source_result

val effective_commit_characters :
  ('view, 'node) t -> ('state, 'view, 'node, 'changes) source_result -> text list
(** A completion's explicit list takes precedence, including an empty list. *)

val complete_from_list :
  slice:('state -> from:int -> to_:int -> text) ->
  line_start:('state -> int -> int) ->
  ('view, 'node) t list ->
  ('state, 'view, 'node, 'changes) source
(** The supplied slice operates in UTF-16 units. The source searches at most
    the last 250 units of the line, using CodeMirror's ASCII word and
    punctuation-list prefix rules. Use [make] to supply label-only options. *)

type selection = { anchor : int; head : int }
type edit = { from : int; to_ : int; insert : text }
type range_change = { edit : edit option; selection : selection }
type 'changes insertion = { changes : 'changes; scroll_into_view : bool; user_event : string }

val insert_completion_text :
  slice:(from:int -> to_:int -> text) ->
  to_text:(text -> text) ->
  change_by_range:((is_main:bool -> selection -> range_change) -> 'changes) ->
  main:selection ->
  text ->
  from:int ->
  to_:int ->
  'changes insertion
(** [slice] reads the original document text and [to_text] performs the
    state's line-separator conversion. Supply pure callbacks. Converted text
    is shared across edits. The range mapper composes edits and
    selections exactly as the host's [changeByRange]; each returned selection
    is relative to its own edit. [is_main] denotes identity, not range equality. *)

type editor_completion =
  (Codemirror_ml_view.Editor_view.t, Codemirror_ml_view.Overlay.node) t

type editor_context =
  (Codemirror_ml_state.Editor_state.t, Codemirror_ml_view.Editor_view.t) context

type editor_result =
  ( Codemirror_ml_state.Editor_state.t,
    Codemirror_ml_view.Editor_view.t,
    Codemirror_ml_view.Overlay.node,
    Codemirror_ml_state.Change_desc.t )
  source_result

type producer = editor_context -> editor_result option answer
type editor_source

val source : producer -> editor_source
(** Construct a source identity. Reuse this handle in language data and
    configurations so edits can retain its pending or completed query. *)

val source_id : editor_source -> int
val run_source : editor_source -> producer

val language_data :
  editor_source Codemirror_ml_state.Editor_state.Language_data.key

val complete_from_editor_list : editor_completion list -> editor_source
val picked_completion : editor_completion Codemirror_ml_state.Annotation.key
val start_effect : activation Codemirror_ml_state.State_effect.key
val close_effect : unit Codemirror_ml_state.State_effect.key
val cursor : Codemirror_ml_state.Editor_state.t -> int
val slice : Codemirror_ml_state.Editor_state.t -> from:int -> to_:int -> text

type matched_text = { from : int; to_ : int; text : text }
type before_pattern

val compile_match_before :
  ?flags:string ->
  text ->
  (before_pattern, Codemirror_regexp.compile_error) result

val match_before : before_pattern -> editor_context -> matched_text option
(** Search at most the last 250 code units of the logical line. The expression
    is end-anchored, following CodeMirror's anchoring rules. *)

val compile_valid_for :
  ?flags:string ->
  text ->
  ( text -> from:int -> to_:int -> Codemirror_ml_state.Editor_state.t -> bool,
    Codemirror_regexp.compile_error )
  result
(** Compile a validity predicate with both ends anchored. Expressions already
    anchored at both ends retain the lastIndex of global or sticky matches. *)

type token = { extent : matched_text; node_type : Lezer_common.Node_type.t }

val token_before : string list -> editor_context -> token option
val if_in : string list -> editor_source -> editor_source
val if_not_in : string list -> editor_source -> editor_source

val insert_editor_text :
  ?picked:editor_completion ->
  Codemirror_ml_state.Editor_state.t ->
  text ->
  from:int ->
  to_:int ->
  Codemirror_ml_state.Transaction.spec list
(** Dispatch the returned specs together. The main and matching secondary ranges
    are updated in one transaction. *)
