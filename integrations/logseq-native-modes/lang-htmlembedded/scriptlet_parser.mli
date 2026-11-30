val create :
  ('state, 'data) Codemirror_ml_streamparser.Stream_parser.t ->
  Lezer_common.Parser.t
(** Runs a typed tokenizer on a scriptlet and exposes its highlight nodes. *)
