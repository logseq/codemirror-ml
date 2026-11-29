(* Ported from @lezer/markdown 1.8.2 src/extension.ts.
   Copyright (C) 2020 by Marijn Haverbeke and others. MIT license. *)

val table : Markdown.extension
(** GitHub Flavored Markdown tables. *)

val task_list : Markdown.extension
(** GitHub Flavored Markdown task list markers. *)

val strikethrough : Markdown.extension
(** GitHub Flavored Markdown strikethrough using [~~] delimiters. *)

val autolink : Markdown.extension
(** Autolink email addresses and URLs beginning with [www.], [http://],
    [https://], [mailto:], or [xmpp:]. *)

val gfm : Markdown.extension
(** Bundle containing [table], [task_list], [strikethrough], and [autolink]. *)

val subscript : Markdown.extension
(** Pandoc-style subscript using [~] markers. *)

val superscript : Markdown.extension
(** Pandoc-style superscript using [^] markers. *)

val emoji : Markdown.extension
(** Emoji shortcodes between two colons. Shortcodes may contain ASCII letters,
    digits, and underscores. *)
