(** The standard language-independent Lezer tag vocabulary. *)

val comment : Tag.t
val line_comment : Tag.t
val block_comment : Tag.t
val doc_comment : Tag.t
val name : Tag.t
val variable_name : Tag.t
val type_name : Tag.t
val tag_name : Tag.t
val property_name : Tag.t
val attribute_name : Tag.t
val class_name : Tag.t
val label_name : Tag.t
val namespace : Tag.t
val macro_name : Tag.t
val literal : Tag.t
val string : Tag.t
val doc_string : Tag.t
val character : Tag.t
val attribute_value : Tag.t
val number : Tag.t
val integer : Tag.t
val float : Tag.t
val bool : Tag.t
val regexp : Tag.t
val escape : Tag.t
val color : Tag.t
val url : Tag.t
val keyword : Tag.t
val self : Tag.t
val null : Tag.t
val atom : Tag.t
val unit : Tag.t
val modifier : Tag.t
val operator_keyword : Tag.t
val control_keyword : Tag.t
val definition_keyword : Tag.t
val module_keyword : Tag.t
val operator : Tag.t
val deref_operator : Tag.t
val arithmetic_operator : Tag.t
val logic_operator : Tag.t
val bitwise_operator : Tag.t
val compare_operator : Tag.t
val update_operator : Tag.t
val definition_operator : Tag.t
val type_operator : Tag.t
val control_operator : Tag.t
val punctuation : Tag.t
val separator : Tag.t
val bracket : Tag.t
val angle_bracket : Tag.t
val square_bracket : Tag.t
val paren : Tag.t
val brace : Tag.t
val content : Tag.t
val heading : Tag.t
val heading1 : Tag.t
val heading2 : Tag.t
val heading3 : Tag.t
val heading4 : Tag.t
val heading5 : Tag.t
val heading6 : Tag.t
val content_separator : Tag.t
val list : Tag.t
val quote : Tag.t
val emphasis : Tag.t
val strong : Tag.t
val link : Tag.t
val monospace : Tag.t
val strikethrough : Tag.t
val inserted : Tag.t
val deleted : Tag.t
val changed : Tag.t
val invalid : Tag.t
val meta : Tag.t
val document_meta : Tag.t
val annotation : Tag.t
val processing_instruction : Tag.t
val definition : Tag.t -> Tag.t
val constant : Tag.t -> Tag.t
val function_ : Tag.t -> Tag.t
val standard : Tag.t -> Tag.t
val local : Tag.t -> Tag.t
val special : Tag.t -> Tag.t
