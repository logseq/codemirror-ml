type units = int array
type span = int * int

type matched = {
  span : span;
  captures : span option list;
  named_captures : (units * span option) list option;
}

type check =
  | Exec of int option * (matched option * int)
  | Find_all of int option * matched list
  | Replace of units * units

type expectation = Invalid | Valid of units * check list

type case = {
  name : string;
  pattern : units;
  flags : string option;
  expected : expectation;
}
