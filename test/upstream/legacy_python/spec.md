# Python and Jinja2 legacy modes

The published 6.5.5 modes and the CodeMirror 6.13.1 stream driver define the
expected tokens, state and language data. The same fixtures run natively
and through Melange. A token is observed as an exclusive UTF-16 end and an
optional style, including whitespace and punctuation tokens without a style.

- Python exports `python`, `cython` and the configurable `mk_python`.
  The lexer keeps lightweight tokenizer frames and indentation scopes, with
  copied states sharing only immutable frames. Fixtures cover Python 2 and
  Python 3 rules, configurable matching precedence, numeric and string
  boundaries, nested f-strings, decorator and property styles, indentation
  replay, errors, and editor metadata.
- Jinja2 exports `jinja2`. Its state distinguishes text, block comments, print
  tags, statement tags and line statements. Fixtures cover transitions,
  per-code-unit string tokens, delimiter and whitespace handling, multiline
  scopes and default indentation, copied states, and comment metadata.
