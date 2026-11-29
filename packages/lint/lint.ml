(* SPDX-License-Identifier: MIT
   Copyright (C) 2018-2021 by Marijn Haverbeke and others. *)
include Lint_core
module Editor = Lint_editor

let set_diagnostics = Editor.set_diagnostics
let set_diagnostics_effect = Editor.set_diagnostics_effect
let state_diagnostic_count = Editor.diagnostic_count
let for_each_diagnostic = Editor.for_each_diagnostic
let linter = Editor.linter
let force_linting = Editor.force_linting
let open_lint_panel = Editor.open_lint_panel
let close_lint_panel = Editor.close_lint_panel
let next_diagnostic = Editor.next_diagnostic
let previous_diagnostic = Editor.previous_diagnostic
let lint_gutter = Editor.lint_gutter
let lint_keymap = Editor.lint_keymap
let keymap = Editor.keymap
