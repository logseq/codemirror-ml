(* HAML regions adapted from CodeMirror 5.65.18, mode/haml/haml.js.
   Copyright (c) Marijn Haverbeke and others. See LICENSE. *)

open Template

let filter line =
  let size = name_length line ~offset:1 in
  if size = 0 then None
  else
    match name line ~offset:1 ~length:size with
    | "ruby" -> Some (size, Ruby)
    | "html" | "preserve" -> Some (size, Html)
    | "plain" | "escaped" | "cdata" | "css" | "javascript" | "markdown" | "sass"
    | "scss" | "coffee" | "erb" ->
        Some (size, Text)
    | _ -> None

let content line =
  spaces line;
  if starts line "==" then (
    mark line Marker 2;
    html line;
    Finish)
  else if starts line "!=" || peek line '=' || peek line '~' then (
    mark line Marker (if starts line "!=" then 2 else 1);
    Ruby_line)
  else (
    if not (at_end line) then html line;
    Finish)

let after_group line =
  attributes ~bare:false line;
  content line

let parse line =
  if starts line "-#" || peek line '/' then (
    rest line Comment;
    Indented Comments)
  else if starts line "!!" then (
    rest line Keyword;
    Finish)
  else if peek line '-' && not (starts line "-->") then (
    mark line Marker 1;
    Ruby_line)
  else if peek line ':' then
    match filter line with
    | Some (size, mode) ->
        mark line Keyword (size + 1);
        Indented mode
    | None -> content line
  else if peek line '%' || peek line '.' || peek line '#' then (
    let size = name_length line ~offset:1 in
    if peek line '%' && size > 0 then mark line Tag (size + 1);
    selectors line;
    after_group line)
  else content line

let language = language ~after_group ~name:"haml" ~comment:"-#" parse
