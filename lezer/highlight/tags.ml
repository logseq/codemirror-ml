(* Ported from @lezer/highlight src/highlight.ts at
   411321ba47cffc8845e79e1a3c773e0bcaf8b5b5.
   Copyright (C) 2018 by Marijn Haverbeke and others. MIT license. *)

let comment = Tag.define_base ~name:"comment" ()
let line_comment = Tag.define_base ~name:"lineComment" ~parent:comment ()
let block_comment = Tag.define_base ~name:"blockComment" ~parent:comment ()
let doc_comment = Tag.define_base ~name:"docComment" ~parent:comment ()
let name = Tag.define_base ~name:"name" ()
let variable_name = Tag.define_base ~name:"variableName" ~parent:name ()
let type_name = Tag.define_base ~name:"typeName" ~parent:name ()
let tag_name = Tag.define_base ~name:"tagName" ~parent:type_name ()
let property_name = Tag.define_base ~name:"propertyName" ~parent:name ()

let attribute_name =
  Tag.define_base ~name:"attributeName" ~parent:property_name ()

let class_name = Tag.define_base ~name:"className" ~parent:name ()
let label_name = Tag.define_base ~name:"labelName" ~parent:name ()
let namespace = Tag.define_base ~name:"namespace" ~parent:name ()
let macro_name = Tag.define_base ~name:"macroName" ~parent:name ()
let literal = Tag.define_base ~name:"literal" ()
let string = Tag.define_base ~name:"string" ~parent:literal ()
let doc_string = Tag.define_base ~name:"docString" ~parent:string ()
let character = Tag.define_base ~name:"character" ~parent:string ()
let attribute_value = Tag.define_base ~name:"attributeValue" ~parent:string ()
let number = Tag.define_base ~name:"number" ~parent:literal ()
let integer = Tag.define_base ~name:"integer" ~parent:number ()
let float = Tag.define_base ~name:"float" ~parent:number ()
let bool = Tag.define_base ~name:"bool" ~parent:literal ()
let regexp = Tag.define_base ~name:"regexp" ~parent:literal ()
let escape = Tag.define_base ~name:"escape" ~parent:literal ()
let color = Tag.define_base ~name:"color" ~parent:literal ()
let url = Tag.define_base ~name:"url" ~parent:literal ()
let keyword = Tag.define_base ~name:"keyword" ()
let self = Tag.define_base ~name:"self" ~parent:keyword ()
let null = Tag.define_base ~name:"null" ~parent:keyword ()
let atom = Tag.define_base ~name:"atom" ~parent:keyword ()
let unit = Tag.define_base ~name:"unit" ~parent:keyword ()
let modifier = Tag.define_base ~name:"modifier" ~parent:keyword ()

let operator_keyword =
  Tag.define_base ~name:"operatorKeyword" ~parent:keyword ()

let control_keyword = Tag.define_base ~name:"controlKeyword" ~parent:keyword ()

let definition_keyword =
  Tag.define_base ~name:"definitionKeyword" ~parent:keyword ()

let module_keyword = Tag.define_base ~name:"moduleKeyword" ~parent:keyword ()
let operator = Tag.define_base ~name:"operator" ()
let deref_operator = Tag.define_base ~name:"derefOperator" ~parent:operator ()

let arithmetic_operator =
  Tag.define_base ~name:"arithmeticOperator" ~parent:operator ()

let logic_operator = Tag.define_base ~name:"logicOperator" ~parent:operator ()

let bitwise_operator =
  Tag.define_base ~name:"bitwiseOperator" ~parent:operator ()

let compare_operator =
  Tag.define_base ~name:"compareOperator" ~parent:operator ()

let update_operator = Tag.define_base ~name:"updateOperator" ~parent:operator ()

let definition_operator =
  Tag.define_base ~name:"definitionOperator" ~parent:operator ()

let type_operator = Tag.define_base ~name:"typeOperator" ~parent:operator ()

let control_operator =
  Tag.define_base ~name:"controlOperator" ~parent:operator ()

let punctuation = Tag.define_base ~name:"punctuation" ()
let separator = Tag.define_base ~name:"separator" ~parent:punctuation ()
let bracket = Tag.define_base ~name:"bracket" ~parent:punctuation ()
let angle_bracket = Tag.define_base ~name:"angleBracket" ~parent:bracket ()
let square_bracket = Tag.define_base ~name:"squareBracket" ~parent:bracket ()
let paren = Tag.define_base ~name:"paren" ~parent:bracket ()
let brace = Tag.define_base ~name:"brace" ~parent:bracket ()
let content = Tag.define_base ~name:"content" ()
let heading = Tag.define_base ~name:"heading" ~parent:content ()
let heading1 = Tag.define_base ~name:"heading1" ~parent:heading ()
let heading2 = Tag.define_base ~name:"heading2" ~parent:heading ()
let heading3 = Tag.define_base ~name:"heading3" ~parent:heading ()
let heading4 = Tag.define_base ~name:"heading4" ~parent:heading ()
let heading5 = Tag.define_base ~name:"heading5" ~parent:heading ()
let heading6 = Tag.define_base ~name:"heading6" ~parent:heading ()

let content_separator =
  Tag.define_base ~name:"contentSeparator" ~parent:content ()

let list = Tag.define_base ~name:"list" ~parent:content ()
let quote = Tag.define_base ~name:"quote" ~parent:content ()
let emphasis = Tag.define_base ~name:"emphasis" ~parent:content ()
let strong = Tag.define_base ~name:"strong" ~parent:content ()
let link = Tag.define_base ~name:"link" ~parent:content ()
let monospace = Tag.define_base ~name:"monospace" ~parent:content ()
let strikethrough = Tag.define_base ~name:"strikethrough" ~parent:content ()
let inserted = Tag.define_base ~name:"inserted" ()
let deleted = Tag.define_base ~name:"deleted" ()
let changed = Tag.define_base ~name:"changed" ()
let invalid = Tag.define_base ~name:"invalid" ()
let meta = Tag.define_base ~name:"meta" ()
let document_meta = Tag.define_base ~name:"documentMeta" ~parent:meta ()
let annotation = Tag.define_base ~name:"annotation" ~parent:meta ()

let processing_instruction =
  Tag.define_base ~name:"processingInstruction" ~parent:meta ()

let definition = Tag.define_modifier ~name:"definition" ()
let constant = Tag.define_modifier ~name:"constant" ()
let function_ = Tag.define_modifier ~name:"function" ()
let standard = Tag.define_modifier ~name:"standard" ()
let local = Tag.define_modifier ~name:"local" ()
let special = Tag.define_modifier ~name:"special" ()
