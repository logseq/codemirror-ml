(** Document word completion, using the language's [word_chars] in addition to
    Unicode Alphabetic, Number and underscore. *)

val complete_any_word :
  (Codemirror_ml_state.Editor_state.t, 'view, 'node, 'changes) Completion.source
(** Look for a token ending at the cursor in the previous 250 UTF-16 units of
    its line. Collect up to 2,000 distinct words in document order from the
    first 50,000 UTF-16 units, excluding the occurrence being completed. *)
