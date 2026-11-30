(** HTML templates with CodeMirror 5-style scriptlet delimiters. *)

type dialect =
  | Ejs  (** JavaScript scriptlets, [application/x-ejs]. *)
  | Erb  (** Ruby scriptlets, [application/x-erb]. *)
  | Aspx (** C# scriptlets, [application/x-aspx]. *)
  | Jsp  (** Java scriptlets, [application/x-jsp]. *)

val htmlembedded : dialect -> Codemirror_ml_language.Language.Support.t
(** Highlight HTML with [<% ... %>] scriptlets and [<%-- ... --%>] comments.
    Each scriptlet starts a new parse in the selected language. *)
