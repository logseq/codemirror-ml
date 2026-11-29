(** Verilog, SystemVerilog, and TL-Verilog stream tokenizers. *)

type verilog_state
type tlv_state

val verilog : verilog_state Mode.t
(** Verilog and SystemVerilog. *)

val tlv : tlv_state Mode.t
(** TL-Verilog with embedded SystemVerilog regions. *)
