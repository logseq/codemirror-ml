(** RPM legacy modes from CodeMirror. *)

type changes_state
type spec_state

val rpm_changes : changes_state Mode.t
(** Highlight RPM change logs. *)

val rpm_spec : spec_state Mode.t
(** Highlight RPM spec files. The tokenizer remembers control-flow and macro
    parameter highlighting across calls and lines. *)
