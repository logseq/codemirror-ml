type text = Schema.text
type attribute_spec = Schema.attribute_spec = Free_form | Values of text list

type tag_spec = Schema.tag_spec = {
  attrs : (text * attribute_spec) list;
  global_attrs : bool;
  children : text list option;
}

let tag_spec = Schema.tag_spec
let html_completion_source = Complete.source Schema.default

let html_completion_source_with ?extra_tags ?extra_global_attributes () =
  match (extra_tags, extra_global_attributes) with
  | None, None -> html_completion_source
  | _ -> Complete.source (Schema.create ?extra_tags ?extra_global_attributes ())

let auto_close_tags_handler = Auto_close.handler
