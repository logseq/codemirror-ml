(* Copyright (C) 2018-2021 by Marijn Haverbeke <marijn@haverbeke.berlin> and others *)
(* SPDX-License-Identifier: MIT *)

open Codemirror_ml_autocomplete.Snippet

let ascii s = Array.init (String.length s) (fun i -> Char.code s.[i])
let range anchor head = { anchor; head }
let field field from to_ = { field; from; to_ }

let equal eq label expected actual =
  if not (eq expected actual) then failwith label

let int = equal Int.equal
let bool = equal Bool.equal
let units left right =
  Array.length left = Array.length right && Array.for_all2 Int.equal left right
let text = equal units
let lines = equal (List.equal units)
let position_range a b = a.anchor = b.anchor && a.head = b.head
let selection = equal (Option.equal (List.equal position_range))
let field_ranges = equal (List.equal (fun a b ->
  a.field = b.field && a.from = b.from && a.to_ = b.to_))

let some label = function Some value -> value | None -> failwith label
let none label = function None -> () | Some _ -> failwith label

let run name test =
  match test () with
  | () -> Printf.printf "PASS %s\n%!" name
  | exception Failure label -> failwith (name ^ ": " ^ label)

let reduce state action =
  let effects = Option.to_list action.snippet_effect in
  update state ~effects ~changes:None ~selection:action.selection

let at_zero ?(installed = false) template =
  start (parse (ascii template)) ~at:0 ~to_:0 ~line_text:[||]
    ~indent_unit:(ascii "  ") ~main:(range 0 0) ~installed ~completion:None

let activate template = reduce None (at_zero template).dispatch

let check_instance template expected_text expected_ranges =
  let instance = instantiate (parse (ascii template)) ~at:7 ~line_text:[||]
      ~indent_unit:[||] in
  lines template [ascii expected_text] instance.lines;
  field_ranges template expected_ranges instance.ranges

(* Canonical autocomplete 5e4c57a, test/webtest-autocomplete.ts:423–436. *)
let upstream_zero_stop () =
  let application = at_zero "foo(${1:bar})${0}" in
  let inserted = List.hd application.replacement.insert in
  text "document" (ascii "foo(bar)") inserted;
  let first = List.hd (some "initial selection" application.dispatch.selection) in
  text "selected text" (ascii "bar")
    (Array.sub inserted first.anchor (first.head - first.anchor));
  let state = reduce None application.dispatch in
  let tab = some "Tab handled" (next_field state) in
  selection "empty exit selection at 8" (Some [range 8 8]) tab.selection;
  none "final stop deactivates" (reduce state tab)

(* Parser vectors were captured from the canonical snippet.ts at the same pin. *)
let links_by_ordinal_and_name () =
  check_instance "${2:a}${1:same}-${2:b}-#{same}-${0}-${name}-${}-#{}-${name}"
    "asame-b-same--name---name"
    [field 1 7 8; field 0 8 12; field 1 13 14; field 0 15 19; field 2 20 20;
     field 3 21 25; field 4 26 26; field 5 27 27; field 3 28 32];
  check_instance "${2:same}${1:same}-${same}" "samesame-same"
    [field 1 7 11; field 0 11 15; field 1 16 20]

let escaped_and_nested_placeholders () =
  check_instance {|\{\}${1:\}x}:${escaped\}name}:${outer ${3:n}}|}
    {|{}\x}:escaped}name:outer n|}
    [field 0 9 10; field 2 13 25; field 1 32 33; field 3 26 33];
  check_instance {|${1:a\{x\}}|} "1:a{x}" [field 0 7 13];
  check_instance {|${a\}b\}c{|} {|a}b\c{|} [field 0 7 11];
  check_instance "${outer ${2:}value}" "outer value" [field 0 13 13; field 1 7 18]

let blocked_placeholder_resume () =
  check_instance "prefix ${unfinished ${1:one}-${1:two}-${2:three}"
    "prefix ${unfinished one-two-three" [field 0 27 30; field 0 31 34; field 1 35 40];
  check_instance "${1:${2:abc}-${2:abc}-${2:abc}-"
    "${1:abc-abc-abc-" [field 0 11 14; field 0 15 18; field 0 19 22];
  check_instance "q${outer $${1}{inner}}" "qouter inner"
    [field 0 13 13; field 1 14 19; field 2 8 19];
  check_instance {|q${2:outer \${1}}x}|} {|qouter \x}|}
    [field 0 15 15; field 1 8 15]

let ordinal_rounding () =
  check_instance
    "${0:zero}${1000000000:same}${1000000001:greater}${9007199254740992:x}${9007199254740993:y}${z}"
    "zerosamegreaterxyz"
    [field 0 7 11; field 0 11 15; field 1 15 22; field 2 22 23; field 2 23 24;
     field 3 24 25];
  let placeholder digit default = "${" ^ String.make 400 digit ^ ":" ^ default ^ "}" in
  check_instance (placeholder '9' "too big" ^ placeholder '8' "infinity")
    "too biginfinity" [field 0 7 14; field 0 14 22]

let multiline_utf16 () =
  let template = Array.concat [
    ascii "x"; [|0xd800|]; ascii "${1:"; [|0xd83d; 0xde00|]; ascii "}\r\n\t\t${2:";
    [|0xdfff|]; ascii "}\r\t${1:y}\n";
  ] in
  let parsed = parse template in
  template.(0) <- 0;
  let instantiate () = instantiate parsed ~at:7 ~line_text:[|0xfeff; 0x2003; 0x78|]
      ~indent_unit:(ascii "  ") in
  let expected = [
    [|0x78; 0xd800; 0xd83d; 0xde00|];
    [|0xfeff; 0x2003; 0x20; 0x20; 0x20; 0x20; 0xdfff|];
    [|0xfeff; 0x2003; 0x20; 0x20; 0x79|];
    [|0xfeff; 0x2003|];
  ] in
  let first = instantiate () in
  lines "lossless indented lines" expected first.lines;
  field_ranges "absolute UTF-16 offsets" [field 0 9 11; field 1 18 19; field 0 24 25]
    first.ranges;
  (List.hd first.lines).(0) <- 0;
  lines "a caller cannot mutate the compiled template" expected (instantiate ()).lines

let start_dispatch () =
  let application = start (parse (ascii "${1:aa}-${1:bb}-${2}")) ~at:4 ~to_:5
      ~line_text:[||] ~indent_unit:[||] ~main:(range 9 5) ~installed:false
      ~completion:(Some "option") in
  int "requested replacement starts at 4" 4 application.replacement.replace_from;
  int "reversed main selection expands through 9" 9 application.replacement.replace_to;
  lines "replacement lines" [ascii "aa-bb-"] application.replacement.insert;
  selection "linked selections" (Some [range 4 6; range 7 9]) application.dispatch.selection;
  bool "scrolls to insertion" true application.dispatch.scroll_into_view;
  bool "requests installation" true application.install_snippet;
  equal (Option.equal String.equal) "completion payload" (Some "option")
    application.picked_completion;
  let reuse = at_zero ~installed:true "${1}-${2}" in
  bool "already installed" false reuse.install_snippet;
  let state = some "already installed session still starts" (reduce None reuse.dispatch) in
  int "starts at first field" 0 (active_field state);
  let single = at_zero "${a}-${a}" in
  selection "single distinct field still selects all linked ranges"
    (Some [range 0 1; range 2 3]) single.dispatch.selection;
  none "single field has no state effect" single.dispatch.snippet_effect;
  none "direct apply has no completion" single.picked_completion;
  bool "single field needs no installation" false single.install_snippet;
  let literal = at_zero "literal" in
  none "plain insertion leaves the selection unspecified" literal.dispatch.selection;
  none "plain insertion leaves the effect unspecified" literal.dispatch.snippet_effect;
  let requested = start (parse (ascii "x")) ~at:4 ~to_:8 ~line_text:[||]
    ~indent_unit:[||] ~main:(range 5 9) ~installed:false ~completion:None in
  int "different replacement end is retained" 8 requested.replacement.replace_to

let navigation_and_clear () =
  let first = activate "${1:a}-${2:b}-${3:c}" in
  bool "next is available" true (has_next_field first);
  bool "previous is unavailable" false (has_prev_field first);
  none "Shift-Tab at the first field is unhandled" (prev_field first);
  let tab = some "Tab to second field" (next_field first) in
  selection "second field selected" (Some [range 2 3]) tab.selection;
  bool "Tab scrolls" true tab.scroll_into_view;
  let second = reduce first tab in
  bool "previous is available" true (has_prev_field second);
  let back = some "Shift-Tab to first field" (prev_field second) in
  selection "first field restored" (Some [range 0 1]) back.selection;
  int "previous updates current field" 0
    (active_field (some "first field active" (reduce second back)));
  let escape = some "Escape is handled" (clear second) in
  none "Escape leaves selection alone" escape.selection;
  bool "Escape does not scroll" false escape.scroll_into_view;
  none "Escape clears session" (reduce second escape);
  none "inactive Escape" (clear None);
  none "inactive Tab" (next_field None);
  none "inactive Shift-Tab" (prev_field None)

let pointer_order_and_linking () =
  let state = activate "${1:a}${2:b}-${2:c}--${0}" in
  none "no coordinate" (pointer_select state None);
  none "outside the fields" (pointer_select state (Some 5));
  none "shared endpoint hits current field first" (pointer_select state (Some 1));
  let click = some "inclusive right endpoint of other field" (pointer_select state (Some 2)) in
  selection "pointer selects both linked occurrences" (Some [range 1 2; range 3 4])
    click.selection;
  bool "pointer requests scrolling" true click.scroll_into_view;
  let second = reduce state click in
  int "clicked field becomes active" 1 (active_field (some "active field" second));
  let overlap = some "shared endpoint belongs to first occurrence"
      (pointer_select second (Some 1)) in
  selection "shared endpoint selects first field" (Some [range 0 1]) overlap.selection;
  let exit = some "point widget is hittable" (pointer_select second (Some 6)) in
  selection "point selection" (Some [range 6 6]) exit.selection;
  none "pointer to final field clears session" (reduce second exit)

(* One replacement, with CodeMirror TrackDel boundary behavior. *)
let change ~from ~to_ ~inserted pos ~assoc ~mode:Track_del =
  if pos < from then Some pos
  else if pos > to_ then Some (pos + inserted - (to_ - from))
  else if from = to_ then
    Some (match assoc with Before -> from | After -> from + inserted)
  else if pos = from then Some from
  else if pos = to_ then Some (from + inserted)
  else None

let linked_state () = activate "${1:ab}-${1:cd}-${2:ef}-${0}"

let mapped_ranges_and_deletion () =
  let state = linked_state () in
  let update_with state changes = update state ~effects:[] ~changes:(Some changes)
      ~selection:None in
  let mapped = update_with state (change ~from:0 ~to_:0 ~inserted:1) in
  let mapped = update_with mapped (change ~from:3 ~to_:3 ~inserted:2) in
  field_ranges "left and right field endpoints surround inserted units"
    [field 0 0 5; field 0 6 8; field 1 9 11; field 2 12 12]
    (active_ranges (some "session retained" mapped));
  let collapsed = update_with state (change ~from:0 ~to_:2 ~inserted:0) in
  field_ranges "exact deletion preserves both endpoints as a point"
    [field 0 0 0; field 0 1 3; field 1 4 6; field 2 7 7]
    (active_ranges (some "session survives boundary deletion" collapsed));
  none "losing an endpoint on an inactive field clears the whole session"
    (update_with state (change ~from:7 ~to_:9 ~inserted:0))

let explicit_selection_invalidation () =
  let state = linked_state () in
  let check expected changes selection =
    let actual = update state ~effects:[] ~changes ~selection in
    bool "session retention" expected (Option.is_some actual)
  in
  check true None (Some [range 2 0; range 5 5]);
  check false None (Some [range 0 2; range 6 6]);
  check false None (Some [range 2 3]);
  let changes = Some (change ~from:0 ~to_:0 ~inserted:4) in
  check true changes None;
  check true changes (Some [range 7 9]);
  check false changes (Some [range 6 7])

let transaction_effect_precedence () =
  let active = some "initial session" (linked_state ()) in
  let changes = change ~from:0 ~to_:0 ~inserted:3 in
  let set = map_effect changes (Set_active (Some active)) in
  let expect_unmapped _ ~assoc:_ ~mode:Track_del =
    failwith "explicitly set effects already use the final coordinates" in
  let apply effects = update (Some active) ~effects ~changes:(Some expect_unmapped)
      ~selection:(Some [range 25 25]) in
  let result = some "first effect wins over clear and invalid selection"
      (apply [set; Set_active None]) in
  field_ranges "effect ranges map into final coordinates"
    [field 0 0 5; field 0 6 8; field 1 9 11; field 2 12 12] (active_ranges result);
  none "earlier clear wins over later set" (apply [Set_active None; set]);
  let deleted = map_effect (change ~from:1 ~to_:3 ~inserted:0) (Set_active (Some active)) in
  none "effect mapping invalidates on tracked deletion" (apply [deleted])

let run_tests () =
  run "upstream: selects the first snippet field and makes ${0} the final stop"
    upstream_zero_stop;
  run "linked ordinal, named, anonymous and mixed zero fields" links_by_ordinal_and_name;
  run "escaped brace backtracking and nested coordinates" escaped_and_nested_placeholders;
  run "blocked outer placeholders resume across inner edits" blocked_placeholder_resume;
  run "ordinal sentinel, rounding and overflow" ordinal_rounding;
  run "indentation and lossless UTF-16 lines" multiline_utf16;
  run "insertion, selection and lazy installation dispatch" start_dispatch;
  run "forward, backward and clear commands" navigation_and_clear;
  run "inclusive pointer precedence and linked selection" pointer_order_and_linking;
  run "tracked endpoint association and deletion" mapped_ranges_and_deletion;
  run "explicit selection validation in mapped coordinates" explicit_selection_invalidation;
  run "mapped effects and first effect precedence" transaction_effect_precedence
