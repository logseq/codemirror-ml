(** Incremental generalised LR parsing with Lezer v14 tables. *)

open Lezer_common

type 'context t
type 'context spec
type table = Encoded of string | Values of int array
type 'context tokenizer = Group of int | Tokenizer of 'context Stack.t Token.t

type node_props =
  | Prop :
      (Node_prop.type_scope, 'a) Node_prop.t * (int * string) list
      -> node_props

type 'context specialize = Input.Text.t -> 'context Stack.t -> int

type 'context specializer =
  | Specializer of int * 'context specialize
  | External_specializer of int * bool * 'context specialize
      (** A static specializer returns [(term lsl 1) lor extend], or a negative
          value. An external specializer returns the term directly or [-1]. The
          boolean is whether to extend the interpretation. *)

val spec :
  version:int ->
  states:table ->
  state_data:table ->
  goto:table ->
  node_names:string ->
  max_term:int ->
  repeat_node_count:int ->
  token_data:table ->
  tokenizers:'context tokenizer list ->
  top_rules:(string * (int * int)) list ->
  token_prec:int ->
  ?context:'context Stack.tracker ->
  ?node_props:node_props list ->
  ?prop_sources:Node_type.prop_source list ->
  ?skipped_nodes:int list ->
  ?dialects:(string * int) list ->
  ?dynamic_precedences:(int * int) list ->
  ?specialized:'context specializer list ->
  ?term_names:(int * string) list ->
  unit ->
  'context spec
(** Build a descriptor from generator data. Top rules and dialects are in
    declaration order, which determines the default top and dialect IDs. *)

val deserialize : 'context spec -> ('context t, string) result
(** Prepare an immutable grammar from trusted v14 generator tables. *)

val configure :
  ?props:Node_type.prop_source list ->
  ?top:string ->
  ?tokenizers:('context Stack.t Token.t * 'context Stack.t Token.t) list ->
  ?specializers:('context specialize * 'context specialize) list ->
  ?context_tracker:'context Stack.tracker ->
  ?dialect:string ->
  ?strict:bool ->
  ?wrap:Parser.parse_wrapper ->
  ?buffer_length:int ->
  'context t ->
  'context t
(** Returns a new parser. Replacements match callback and tokenizer identity. An
    unknown top rule raises [Invalid_argument]. *)

val as_parser : 'context t -> Parser.t
val has_wrappers : 'context t -> bool
val node_set : 'context t -> Node_set.t
val top_node : 'context t -> Node_type.t
val get_name : 'context t -> int -> string option

exception Syntax_error of int
(** No strict parse was possible at this absolute UTF-16 offset. *)

val start_parse :
  ?fragments:Fragment.t list ->
  ?ranges:Range.t list ->
  'context t ->
  Input.t ->
  Partial_parse.t

val parse :
  ?fragments:Fragment.t list ->
  ?ranges:Range.t list ->
  'context t ->
  Input.t ->
  Tree.t
