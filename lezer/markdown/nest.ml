(* Adapted from @lezer/markdown src/nest.ts.
   Copyright (C) 2021 by Marijn Haverbeke and others (MIT). See LICENSE. *)

open Lezer_common

let leftover_space node =
  let rec scan ranges pos = function
    | None ->
        let stop = Syntax_node.to_ node in
        List.rev (if stop > pos then { Range.from = pos; to_ = stop } :: ranges else ranges)
    | Some child ->
        let stop = Syntax_node.from child in
        let ranges =
          if stop > pos then { Range.from = pos; to_ = stop } :: ranges else ranges
        in
        scan ranges (Syntax_node.to_ child) (Syntax_node.next_sibling child)
  in
  scan [] (Syntax_node.from node) (Syntax_node.first_child node)

let empty_info = Input.Text.of_utf8 ""

let code_info input node =
  match Syntax_node.get_child node (Node_type.Name "CodeInfo") with
  | None -> empty_info
  | Some info -> Input.read input ~from:(Syntax_node.from info) ~to_:(Syntax_node.to_ info)

let include_code_text node =
  if Syntax_node.name node = "CodeText" then Mix.Include else Mix.Skip

let parse_code ?code_parser ?html_parser () =
  Mix.parse_mixed (fun node input ->
      match Syntax_node.name node with
      | ("FencedCode" | "CodeBlock") as name ->
          Option.bind code_parser (fun select ->
              let bracketed = name = "FencedCode" in
              let info = if bracketed then code_info input node else empty_info in
              Option.map
                (fun parser ->
                  { Mix.parser; overlay = Some (Mix.Predicate include_code_text); bracketed })
                (select info))
      | "HTMLBlock" | "HTMLTag" | "CommentBlock" ->
          Option.map
            (fun parser ->
              { Mix.parser; overlay = Some (Mix.Ranges (leftover_space node)); bracketed = false })
            html_parser
      | _ -> None)
