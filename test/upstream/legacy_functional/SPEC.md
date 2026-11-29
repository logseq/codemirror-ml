# Legacy functional modes

These cases specify the observable behavior of the functional tokenizer group
at @codemirror/legacy-modes 6.5.5 (cee55a6909d5497a48960d19ed7d53ce8e5d59a7)
using @codemirror/streamparser 6.0.0. Each fixture fixes the UTF-16 advance
and style of each raw tokenizer call, including unstyled calls and
zero-width mode switches. Where the upstream tokenizer provides indentation,
query it at line boundaries using the indicated indentation unit and next line.

Check ordered completion lists, comment delimiters, bracket configuration and
electric metadata through typed keys. The same assertions run on OCaml native
and Melange under Node. Copy behavior follows the default upstream copier
and any mode-specific copy callback.

Clojure and Common Lisp shallow-copy the current frame pointer. A pending
indentation resolved on either branch updates the shared frame. Each branch
can push or pop its own frame pointer.

EBNF makes progress through an embedded ECMAScript line separator in a
string or comment. The upstream tokenizer can spin on that code unit when
its dot expression fails to advance.
