(** GNU assembler stream modes from CodeMirror Legacy Modes 6.5.5. *)

type state

val gas : state Mode.t
(** x86 registers and [#] line comments. *)

val gas_arm : state Mode.t
(** ARMv6 registers and immediates, and [@] line comments. *)
