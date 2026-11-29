module Utf16 = Utf16
module Diff = Diff
module Chunk = Chunk
module Merge_state = Merge_state
module Merge_deco = Merge_deco
module Merge_widget = Merge_widget
module Merge_view = Merge_view
module Unified = Unified

let diff = Diff.diff
let presentable_diff = Diff.presentable_diff
let get_chunks = Merge_state.get_chunks
let go_to_next_chunk = Merge_state.go_to_next_chunk
let go_to_previous_chunk = Merge_state.go_to_previous_chunk
let merge_view_siblings = Merge_state.merge_view_siblings
let uncollapse_unchanged = Merge_deco.uncollapse_unchanged
