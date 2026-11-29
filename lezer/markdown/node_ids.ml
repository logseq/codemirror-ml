(* Term IDs from @lezer/markdown 1.8.2, src/markdown.ts (MIT). *)
let names =
  [|
    "";
    "Document";
    "CodeBlock";
    "FencedCode";
    "Blockquote";
    "HorizontalRule";
    "BulletList";
    "OrderedList";
    "ListItem";
    "ATXHeading1";
    "ATXHeading2";
    "ATXHeading3";
    "ATXHeading4";
    "ATXHeading5";
    "ATXHeading6";
    "SetextHeading1";
    "SetextHeading2";
    "HTMLBlock";
    "LinkReference";
    "Paragraph";
    "CommentBlock";
    "ProcessingInstructionBlock";
    "Escape";
    "Entity";
    "HardBreak";
    "Emphasis";
    "StrongEmphasis";
    "Link";
    "Image";
    "InlineCode";
    "HTMLTag";
    "Comment";
    "ProcessingInstruction";
    "Autolink";
    "HeaderMark";
    "QuoteMark";
    "ListMark";
    "LinkMark";
    "EmphasisMark";
    "CodeMark";
    "CodeText";
    "CodeInfo";
    "LinkTitle";
    "LinkLabel";
    "URL";
  |]

let document = 1
let code_block = 2
let fenced_code = 3
let blockquote = 4
let horizontal_rule = 5
let bullet_list = 6
let ordered_list = 7
let list_item = 8
let atx_heading1 = 9
let atx_heading2 = 10
let atx_heading3 = 11
let atx_heading4 = 12
let atx_heading5 = 13
let atx_heading6 = 14
let setext_heading1 = 15
let setext_heading2 = 16
let html_block = 17
let link_reference = 18
let paragraph = 19
let comment_block = 20
let processing_instruction_block = 21
let escape = 22
let entity = 23
let hard_break = 24
let emphasis = 25
let strong_emphasis = 26
let link = 27
let image = 28
let inline_code = 29
let html_tag = 30
let comment = 31
let processing_instruction = 32
let autolink = 33
let header_mark = 34
let quote_mark = 35
let list_mark = 36
let link_mark = 37
let emphasis_mark = 38
let code_mark = 39
let code_text = 40
let code_info = 41
let link_title = 42
let link_label = 43
let url = 44
