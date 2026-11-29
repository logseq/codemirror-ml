(* Ported from @lezer/lr 1.4.13, constants.ts. See LICENSE. *)
let reduce_flag = 1 lsl 16
let value_mask = 0xffff
let reduce_depth_shift = 19
let repeat_flag = 1 lsl 17
let goto_flag = repeat_flag
let stay_flag = 1 lsl 18
let skipped = 1
let accepting = 2
let err = 0
let seq_end = 0xffff
let seq_next = 1
let seq_other = 2
let state_size = 6
let lookahead_margin = 25
let version = 14
