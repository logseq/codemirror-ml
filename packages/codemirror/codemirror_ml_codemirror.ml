(* Based on codemirror 6.0.2 src/codemirror.ts, 76462c05acb1.
   Copyright (C) Marijn Haverbeke and contributors, MIT license. *)

module Editor_view = Codemirror_ml_view.Editor_view

module State = Codemirror_ml_state
module View = Codemirror_ml_view
module Language = Codemirror_ml_language
module Commands = Codemirror_ml_commands
module Search = Codemirror_ml_search.Search_view
module Autocomplete = Codemirror_ml_autocomplete
module Lint = Codemirror_ml_lint.Lint.Editor

let basic_setup =
  State.Extension.group
    [
      View.Editor_gutter.line_numbers ();
      View.Editor_gutter.highlight_active_line ();
      View.Setup_highlight.highlight_special_chars ();
      Commands.History.history ();
      Language.Editor_fold.fold_gutter ();
      View.Draw_selection.extension ();
      View.Setup_pointer.drop_cursor ();
      State.Facet.of_ State.Editor_state.allow_multiple_selections true;
      Language.Indent.indent_on_input ();
      Language.Editor_highlight.default_highlighting ();
      Language.Editor_highlight.bracket_matching ();
      Autocomplete.Closebrackets.close_brackets ();
      Autocomplete.View.autocompletion ();
      View.Setup_pointer.rectangular_selection ();
      View.Setup_pointer.crosshair_cursor ();
      View.Setup_highlight.highlight_active_line ();
      Search.highlight_selection_matches ();
      State.Facet.of_ Editor_view.keymap
        (List.concat
           [
             Autocomplete.Closebrackets.close_brackets_keymap;
             Commands.Command_view.default_keymap;
             Search.search_keymap;
             Commands.Command_view.history_keymap;
             Language.Editor_fold.fold_keymap;
             Autocomplete.View.completion_editor_keymap;
             Lint.lint_editor_keymap;
           ]);
    ]

let minimal_setup =
  State.Extension.group
    [
      View.Setup_highlight.highlight_special_chars ();
      Commands.History.history ();
      View.Draw_selection.extension ();
      Language.Editor_highlight.default_highlighting ();
      State.Facet.of_ Editor_view.keymap
        (Commands.Command_view.default_keymap @ Commands.Command_view.history_keymap);
    ]
