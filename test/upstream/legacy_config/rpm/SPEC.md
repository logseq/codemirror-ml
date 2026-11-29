# RPM legacy modes

Behavior is pinned to [CodeMirror Legacy Modes 6.5.5, mode/rpm.js][rpm].
The source exports `rpmChanges` and `rpmSpec`. The OCaml module exposes
`rpm_changes` and `rpm_spec`, with parser names `rpmchanges` and
`rpmspec` and abstract state types. The callbacks use UTF-16 code-unit
offsets.

## Changes

- At column zero, an entire nonempty line of ASCII hyphens is a `tag`.
  A date header is also a `tag`, from the weekday through the space
  following the final hyphen. It uses the upstream English weekday and
  month abbreviations, one or two spaces before a one- or two-digit day,
  an HH:MM or HH:MM:SS time, a three- or four-letter uppercase ASCII zone,
  and a four-digit year. Fields match by shape with no calendar validation.
- At any cursor position, an email-shaped prefix is a `string`. The local
  part requires at least one ASCII word character, plus sign, period, or
  hyphen. The domain requires at least one ASCII word character, period, or
  hyphen. The pattern imposes no word boundaries or DNS validation.
- A plain token consumes one UTF-16 code unit and returns `None` (upstream
  null). A call at end of line consumes nothing. Start and copy have no
  observable tokenizer state.

## Spec

- A hash comments through end of line wherever the cursor reaches it.
  At column zero a preamble of ASCII letters, digits, or parentheses
  followed by a colon is a `header`. The upstream ordered section prefixes
  beginning with percent are `atom` at column zero. Prefixes do not require
  a delimiter. Leading whitespace disables both column-zero checks.
- Dollar-prefixed ASCII words and nonempty braced ASCII words are `def`.
  The percent prefixes `%else` and `%endif` are `keyword`.
  The ordered `%ifnarch`, `%ifarch`, and `%if` prefixes are `keyword`
  and enable control-flow highlighting. While enabled, the upstream
  operators and decimal digit runs are styled `operator` and `number`.
  Matching an operator or digit run at the very end of a line leaves this
  state enabled, as do comments and simple controls. A tokenizer call at
  end of line clears it. The normal line driver stops before such a call.
- The ordered architecture spellings are `number` anywhere, including
  inside a larger word. An architecture or braced percent macro ending
  exactly at end of line clears control-flow highlighting.
- A percent-prefixed ASCII word is `keyword`. An immediately attached
  opening parenthesis belongs to that token and enables parameter
  highlighting. While enabled, ASCII digit runs are `number` and a closing
  parenthesis is `keyword` and disables parameter highlighting. State
  survives blank lines, comments, and tokenization of later lines.
- A braced percent macro is `def` when it contains an optional leading
  question mark and at least one ASCII word character, space, hyphen,
  colon, or exclamation mark. A plain token consumes one UTF-16 code unit
  and returns `None`. Matching is case-sensitive throughout both modes.
- The two observable Spec flags start clear and are copied independently.
  The upstream initializer's `section` field has no effect on callbacks.

## Shared callback defaults

Both modes use token merging, no blank-line mutation, no indentation answer,
and no language data (including comment, electric-input, and indent-on-input
metadata). Neither tokenizer returns an empty style string.

The checked-in expectations come from direct callback runs against the pinned
npm package with CodeMirror's StringStream. The same cases run on native OCaml
and on Node through Melange. In the implementation, scanning uses code units.
A constant-size line cache records unsuccessful email local-part ranges so
one-unit plain tokens cannot repeatedly scan a long suffix.

[rpm]: https://code.haverbeke.berlin/codemirror/legacy-modes/src/commit/cee55a6909d5497a48960d19ed7d53ce8e5d59a7/mode/rpm.js
