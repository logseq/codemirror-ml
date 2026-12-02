(* Slim regions adapted from CodeMirror 5.65.18, mode/slim/slim.js.
   Copyright (c) Marijn Haverbeke and others. See LICENSE. *)

open Template

let filter line =
  let size = name_length ~namespace:false line ~offset:0 in
  if size = 0 || not (peek ~offset:size line ':') then None
  else
    match name line ~offset:0 ~length:size with
    | "ruby" -> Some (size, Ruby)
    | "html" -> Some (size, Html)
    | "javascript" -> Some (size, Javascript)
    | "css" -> Some (size, Css)
    | "markdown" -> Some (size, Markdown)
    | "scss" -> Some (size, Scss)
    | "sass" | "less" | "styl" | "coffee"
    | "asciidoc" | "textile" | "creole" | "wiki" | "mediawiki"
    | "rdoc" | "builder" | "nokogiri" | "erb" | "plain" ->
        Some (size, Text)
    | _ -> None

let ruby_switch line =
  mark line Marker (if starts line "==" then 2 else 1);
  if peek line '<' || peek line '>' then mark line Marker 1;
  Ruby_line

let rec element line =
  (if peek line '*' then (
     mark line Marker 1;
     ruby_value line)
   else
     let size = name_length line ~offset:0 in
     if size > 0 then mark line Tag size);
  if peek line '<' || peek line '>' then (
    mark line Marker 1;
    if peek line '<' || peek line '>' then mark line Marker 1);
  selectors line;
  attributes ~bare:true line;
  content line

and content line =
  spaces line;
  if peek line '=' then ruby_switch line
  else if peek line ':' then (
    mark line Marker 1;
    spaces line;
    element line)
  else if at_end line then Finish
  else
    let start = column line in
    html line;
    Following_text start

let parse line =
  if peek line '/' then (
    rest line Comment;
    Indented Comments)
  else if peek line '|' || peek line '\'' then (
    mark line Marker 1;
    html line;
    Indented Html)
  else if peek line '<' then (
    html line;
    Finish)
  else if peek line '=' || peek line '-' then ruby_switch line
  else if starts line "doctype" && name_length line ~offset:0 = 7 then (
    mark line Keyword 7;
    Finish)
  else
    match filter line with
    | Some (size, body) ->
        mark line Keyword (size + 1);
        Indented body
    | None -> element line

let language = language ~after_group:content ~name:"slim" ~comment:"/" parse
