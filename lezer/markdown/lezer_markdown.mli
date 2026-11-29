include
  module type of Markdown
    with type t = Markdown.t
     and type extension = Markdown.extension
     and type config = Markdown.config
     and type node_spec = Markdown.node_spec
     and type block_parser = Markdown.block_parser
     and type inline_parser = Markdown.inline_parser
     and type block_context = Markdown.block_context
     and type line = Markdown.line
     and type leaf_block = Markdown.leaf_block
     and type leaf_block_parser = Markdown.leaf_block_parser
     and type inline_context = Markdown.inline_context
     and type delimiter_type = Markdown.delimiter_type
     and type block_result = Markdown.block_result

module Markdown = Markdown
module Extension = Extension
include module type of Extension

module Nest = Nest
