let haml_language = Haml.language
let haml ?base () = Template.with_html haml_language base
let slim_language = Slim.language
let slim ?base ?code_languages () = Template.with_html ?code_languages slim_language base
