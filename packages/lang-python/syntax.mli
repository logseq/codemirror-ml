(** Editor-specific properties for the pinned Lezer Python grammar. *)

val indentation : Lezer_common.Node_type.prop_source
val folding : Lezer_common.Node_type.prop_source
val language_data : Codemirror_ml_language.Language.Data.t
