let () =
  Markdown_upstream_suite.run ();
  let open Lezer_markdown in
  let html = Lezer_lr.Parse.as_parser Lezer_html.parser in
  let code_parser info =
    match Lezer_common.Input.Text.to_utf8 info with
    | "" | "html" -> Some html
    | _ -> None
  in
  let wrap = Nest.parse_code ~html_parser:html ~code_parser () in
  let nested = as_parser (configure parser (config ~wrap ())) in
  Nesting_cases.run ~base:(as_parser parser) ~nested
