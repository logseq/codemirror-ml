(* ECMAScript WhiteSpace and LineTerminator units, used by the pinned
   indentation and completion predicates. *)
let is_whitespace = function
  | 0x0020 | 0x00a0 | 0x1680 | 0x2028 | 0x2029 | 0x202f | 0x205f | 0x3000
  | 0xfeff -> true
  | code -> (code >= 0x0009 && code <= 0x000d) || (code >= 0x2000 && code <= 0x200a)
