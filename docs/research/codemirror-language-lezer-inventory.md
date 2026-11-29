# CodeMirror Language and Lezer parity inventory

## Baseline and scope

Research for a spec-first OCaml port to native and Melange. The baseline is the canonical source as checked out on 2026-11-29. The public entry points, public option records, and implementation details that affect observable behavior are in scope. Other CodeMirror packages and language grammars are dependencies or fixtures in this report. No changes were made in the target repository.

| Package | Version in source | Canonical repository | Commit |
|---|---|---|---|
| `@codemirror/language` | 6.13.1 | [codemirror/language](https://code.haverbeke.berlin/codemirror/language) | [21a38068286652eceb17d8e02da88cbed52f8263](https://code.haverbeke.berlin/codemirror/language/commit/21a38068286652eceb17d8e02da88cbed52f8263) |
| `@lezer/common` | 1.5.7 | [lezer/common](https://code.haverbeke.berlin/lezer/common) | [885cff0d1b1623eb4c684ae2dda0e14624cb4543](https://code.haverbeke.berlin/lezer/common/commit/885cff0d1b1623eb4c684ae2dda0e14624cb4543) |
| `@lezer/highlight` | 1.2.5 | [lezer/highlight](https://code.haverbeke.berlin/lezer/highlight) | [411321ba47cffc8845e79e1a3c773e0bcaf8b5b5](https://code.haverbeke.berlin/lezer/highlight/commit/411321ba47cffc8845e79e1a3c773e0bcaf8b5b5) |
| `@lezer/lr` | 1.4.13 | [lezer/lr](https://code.haverbeke.berlin/lezer/lr) | [df257eb65972a2eefef4c938108c6a0a5363eef5](https://code.haverbeke.berlin/lezer/lr/commit/df257eb65972a2eefef4c938108c6a0a5363eef5) |
| `@lezer/generator` | 1.8.1 at HEAD | [lezer/generator](https://code.haverbeke.berlin/lezer/generator) | [e1507d7655cf8a02563fdfd7004fab6e57937643](https://code.haverbeke.berlin/lezer/generator/commit/e1507d7655cf8a02563fdfd7004fab6e57937643) |
| `@codemirror/streamparser` | 6.0.0 | [codemirror/streamparser](https://code.haverbeke.berlin/codemirror/streamparser) | [e8750deb555c08c6b9cea9956daf748c23e3da92](https://code.haverbeke.berlin/codemirror/streamparser/commit/e8750deb555c08c6b9cea9956daf748c23e3da92) |

The GitHub copies advertise the move and were older at checkout. Their observed heads were [language 8e9700018446d46f23267f6e31da56628d5117c0](https://github.com/codemirror/language/commit/8e9700018446d46f23267f6e31da56628d5117c0), [common d87b56cbe3d6f54edb5b8343ee794f8f96f9c86c](https://github.com/lezer-parser/common/commit/d87b56cbe3d6f54edb5b8343ee794f8f96f9c86c), [highlight 8b4907f3cb5b258e056e13dded092550b3043836](https://github.com/lezer-parser/highlight/commit/8b4907f3cb5b258e056e13dded092550b3043836), and [lr ed59b8b9c0c26164d6483f4c881a8c200184894e](https://github.com/lezer-parser/lr/commit/ed59b8b9c0c26164d6483f4c881a8c200184894e). Language 6.12.4 batches folds added in one transaction, and 6.13.x moves and re-exports `StringStream`. Common’s canonical suite includes mixed-parser tests beyond the GitHub snapshot. [Language changelog](https://code.haverbeke.berlin/codemirror/language/src/commit/21a38068286652eceb17d8e02da88cbed52f8263/CHANGELOG.md)

## Dependency decisions

| Dependency | What Language consumes | Native and Melange requirement |
|---|---|---|
| `@lezer/common` | Parser/input/partial parse, fragments, tree and buffer construction, node type metadata and identity, mounted trees and overlay traversal, error and skipped nodes, cursor/stack traversal, bidirectional isolation property | Port the implementations as well as the interfaces. Every language backend produces these trees. Packed-versus-materialized behavior, parent identity, cursor boundary biases, and fragment reuse are observable. |
| `@lezer/highlight` | `Tag` hierarchy and modifiers, selector rules, `tagHighlighter`, `highlightTree`, and the tag vocabulary for default and stream highlighting | Port tags, selection, and span generation as platform-neutral logic. Pass style identifiers/spans to both renderers. |
| `@lezer/lr` | `LRLanguage` wraps and configures `LRParser`; no LR implementation is used by `StreamLanguage` | Port the LR runtime to deliver `LRLanguage` on native with Lezer grammar parity. A parser abstraction or substituted parser suffices for some features but changes parse trees, recovery, embedded grammars, configuration, and incremental behavior. Reuse the OCaml runtime in Melange. |
| `@lezer/generator` | LR test harness and grammar fixtures; a build-time producer of serialized tables and term IDs | A pinned upstream generator can initially generate OCaml-ready fixtures or data. A grammar compiler port becomes necessary if generator tooling itself must run independently of JavaScript. Full runtime parity still needs generated-table version/format support and host-language implementations of grammar-supplied external hooks. |
| `@codemirror/streamparser` | `StringStream` re-export, base `StreamParser<State>` interface | Shared line tokenizer implementation and compatibility API. It has no dependency on the LR engine. |
| `@codemirror/state`, `@codemirror/view`, `style-mod` | Facets, state/effect/transaction/effect mapping, document text, selection, ranges, workers, viewport, composition, decorations, gutter, keymap, announcements, CSS/style modules | Specify these cross-package contracts with their owners. Browser uses DOM/CSS and the editor’s bidi layout. Native needs equivalent render and interaction semantics through the host view. |

The package manifest confirms the three direct Lezer runtime dependencies. `@lezer/javascript` is a test dependency. Language needs the upstream shape of `ParserConfig` even though the import in `language.ts` is type-only. [Package manifest](https://code.haverbeke.berlin/codemirror/language/src/commit/21a38068286652eceb17d8e02da88cbed52f8263/package.json)

## CodeMirror Language API and behavior

This inventory follows the package entry point and built declarations. Options such as `FoldConfig` and `FoldGutterConfig` are included because they are public function parameters. `@internal` members used by upstream tests are listed under the behavior they exercise. [Entry point](https://code.haverbeke.berlin/codemirror/language/src/commit/21a38068286652eceb17d8e02da88cbed52f8263/src/index.ts)

### Languages, metadata, and regions

| Public API | Contract |
|---|---|
| `language` | Facet picks the first language, or null. Enables the syntax state and parse worker, and adds `data-language` to the editor content when the name is nonempty. |
| `defineLanguageFacet(baseData?)`, `languageDataProp` | The facet identity is attached to a top node type. Facet values are ordered by state precedence, followed by the base object if provided. The editor's metadata lookup yields each object carrying the queried key, in order. The data is a sequence of records rather than a merged record. |
| `Language(data, parser, extraExtensions?, name?)` | Holds `data`, `parser`, `name` (default empty), and `extension` (language facet, the metadata provider, extra extensions). `allowsNesting` defaults to true. For the browser compatibility layer, construction also installs the `EditorState.tree` debugging getter when absent. |
| `Language.isActiveAt(state,pos,side=-1)`, `findRegions(state)` | Active is facet identity equality on the innermost eligible top type, independent of sublanguage metadata replacement. Tree entry uses side bias, skips buffers, and admits bracketed overlays at their boundaries. Root-language region is the whole document even with partial parsing. Other regions walk actual trees. A direct overlay mount produces its disjoint ranges, a direct replacement the host range, while nested overlay exploration uses the first overlay offset and may preempt ordinary children. Child traversal stops expanding a matched language. |
| `Sublanguage`, `sublanguageProp` | Top type carries ordered `{test(node,state), facet, type?}` entries. First matching predicate wins. Missing type and `extend` prepend sublanguage values to base values, while `replace` returns only sublanguage values. Preserve the source's exact coordinate expression inside the predicate lookup, `top.resolve(pos - top.from, side)`, and oracle-test it with nonzero mounts. |
| `LRLanguage.define({parser,name?,languageData?})`, `configure(options,name?)` | Configure all top types with one new language-data facet. Reconfigure a new LR parser and preserve the facet identity and existing name when the supplied name is falsy. LR nesting is allowed only when at least one parser wrapper is present. The inherited parser has the narrower LR type. |
| `LanguageSupport(language,support=[])` | Exposes `language`, `support`, and an installable `extension` containing both in order. Inner-language supporting extensions can be bundled by an outer language. |
| `LanguageDescription.of`, `load`, `matchFilename`, `matchLanguageName` | Exposes `name`, lowercased `alias` including the name, `extensions`, optional `filename` pattern, and mutable optional `support`. Construction requires `load` or `support`; the loader wins if supplied. Concurrent loads share the cached operation, success stores support, and rejection clears the cache. Match all filename regexes first, then compare the final dot suffix literally in declaration order. Name match first searches exact lowercased aliases. Fuzzy mode defaults true and uses the first substring occurrence of each alias, requiring non-word neighbors for alias length up to two. Preserve JS regex case, flags, and state behavior at the compatibility boundary. |

[Language source](https://code.haverbeke.berlin/codemirror/language/src/commit/21a38068286652eceb17d8e02da88cbed52f8263/src/language.ts)

### Parse API, snapshot, and scheduling

| Public API | Contract |
|---|---|
| `syntaxTree(state)` | Return the published snapshot, possibly incomplete, or canonical `Tree.empty` without a language. The working context mutates separately from this snapshot. |
| `ensureSyntaxTree(state,upto,timeout=50)` | Temporarily use viewport 0 to `upto`, consult done or advance, restore the old viewport, return the working tree on success and null otherwise. Work can happen without changing the published state. |
| `syntaxTreeAvailable(state,upto=doc.length)` | False without a language. Clamp target to document length and require both recorded length and the first reuse fragment covering the prefix from zero. Tree length alone does not establish coverage after a skipped region. |
| `forceParsing(view,upto=viewport.to,timeout=100)` | Calls ensure and dispatches an empty transaction if the returned identity differs from the published tree. Returns success boolean. In the source that comparison can dispatch even when ensure returned null. |
| `syntaxParserRunning(view)` | False without the worker. True for a scheduled callback or pending async wakeup. |
| `DocInput(doc)` | Exposes `doc`, `length`, `lineChunks=true`, `chunk(pos)`, `read(from,to)`. Uses a seekable text iterator and a recent-chunk fast path. Test forward and backward seeks, newline chunks, end of input, fallback reads, and reads ending on the cached boundary. |
| `ParseContext` | Public `state`, `fragments`, `viewport`, `skipUntilInView(from,to)`, static `get()`, and static `getSkippingParser(until?)`. `get()` is dynamically scoped to the active editor parse and restored in a finally clause. A placeholder creates a length-correct `NodeType.none` tree, records its input ranges as temporarily skipped, and can register an async wakeup. Multiple installed promises are combined. Direct parsing outside the editor does not register skips. |

- Synchronous initialization uses a provisional end of `min(doc.length, 3000)` and a 20 ms work budget. Changes apply 20 ms of work, targeting the moving previous frontier or viewport when the previous parse was incomplete. A language facet change initializes a new context, a worker publication effect installs its provided state, and ordinary transactions without changes or a fresh tree preserve identity.
- `work` can stop a live parse at an explicit prefix. It checks time/input pending between `advance` calls, retains in-progress work, records open-ended fragments on a stopped tree, and restarts from fragments if a completed stop was shorter than the new goal. `takeTree` requests a stop at progress and drains to obtain a partial snapshot. Use the implementation as the oracle for edits during a live parse, where `changes` captures the old fields before `takeTree`.
- Edits remap reusable fragments with the old/new changed ranges. Map viewport start with negative association and end with positive association. Saved skipped starts use positive association, ends negative, and empty skipped spans are discarded. A viewport change that strictly overlaps a skip cuts the corresponding fragments and resets the live parse. The temporary skip list is removed from fragments when a tree is published.
- Idle fallback fires after 500 ms. With `requestIdleCallback`, first wait 100 ms, request an idle timeout of 400 ms, and cancel whichever callback is pending on destruction. A work slice is bounded by 100 ms and remaining chunk budget, with `max(25, deadline.timeRemaining() - 5)` when using deadline accounting without an available `isInputPending`. Input pending can cut a slice. Initial chunk budget is 3,000 ms per 30,000 ms and new expired chunks require focus. Document or selection updates while focused add 50 ms. First fill viewport if frontier is short and more than 1,000 code units remain after the viewport. Otherwise allow 100,000 units of parse-ahead. A completed slice or exhausted budget publishes a tree; selection/edit/viewport/focus and fulfilled promises can schedule another callback. Promise rejection goes to the view exception handler.

[Parse context, language state and worker](https://code.haverbeke.berlin/codemirror/language/src/commit/21a38068286652eceb17d8e02da88cbed52f8263/src/language.ts#L290)

### Indentation

| Public API | Contract |
|---|---|
| `indentUnit`, `getIndentUnit`, `indentString` | The highest-priority unit wins. Default is two spaces. Require a nonempty string of the same JS whitespace character and accept non-ASCII whitespace such as U+3000. Tab units are tab size multiplied by the number of tabs. Output uses as many whole tabs as fit, then ASCII spaces, or repeats the non-tab unit character. |
| `indentService`, `getIndentation(stateOrContext,pos)`, `indentNodeProp` | Service return is tri-state. `undefined` delegates, `null` ends the search with inherited indentation, and a number ends with that column. Then consult the syntax tree if it spans the position. Combine the mixed-language stack with left-biased unfinished nodes. First node strategy wins, including a strategy returning null. Implicit strategy uses the first child’s `closedBy` and tests actual final child name. A root without a strategy yields zero. |
| `IndentContext(state,options?)` | `state`, `options`, `unit`, `lineAt(pos,bias=1)`, `textAfterPos(pos,bias=1)`, `column(pos,bias=1)`, `countColumn(line,pos?)`, `lineIndent(pos,bias=1)`, and `simulatedBreak`. Options provide overrides keyed by line start with `-1` meaning unchanged, one simulated break and an optional double break. Bias chooses side at the single break and querying at the double break yields an empty line and empty suffix. Suffix limited to 100 UTF-16 units. Override moves a position's column by the difference from the original line indent. The public simulated-break getter uses JS truthiness and returns null at zero even though the underlying calculations accept a break at zero. |
| `TreeIndentContext` | Inherits the context. Gives `pos`, `node`, `textAfter`, `baseIndent`, `baseIndentFor(node)`, and `continue()`. Reference line follows covering sibling/cousin nodes backwards until the line begins within an ancestor. Continue resumes at the next node on the computed stack. |
| `delimitedIndent({closing,align=true,units=1})`, `continuedIndent({except?,units=1})`, `flatIndent` | After leading whitespace, a literal closer or exact implicit closing offset aligns with the opener/base. Otherwise align after opener and its ASCII spaces if a non-skipped child appears on the opening line, or add units to base. Simulated double break suppresses implicit closer alignment. Continued adds units unless the optional regex matches the suffix; flat returns base. |
| `indentRange(state,from,to)`, `indentOnInput()` | Range includes every touched line, including one beginning at `to`. Uses updated previous-line indentations and returns a single change set. Skip null results, normalize blank lines to zero when a result exists, and replace only differing leading text. Input filter handles changed `input.type` or `input.complete` events. Reads regex rules at the old main selection, tests the new main line prefix (up to 200 units), then reindents distinct selection-head lines and returns a sequential edit when necessary. |

[Indentation source](https://code.haverbeke.berlin/codemirror/language/src/commit/21a38068286652eceb17d8e02da88cbed52f8263/src/indent.ts)

### Folding

| Public API | Contract |
|---|---|
| `foldService`, `foldNodeProp`, `foldable(state,lineStart,lineEnd)` | Return the first non-null service response. Otherwise require a tree covering the line end and walk its resolution stack with positive side bias. Candidates must cover the end and the returned span must start on the line and extend past its end. The scan can replace its initial candidate with an outer candidate; once a candidate exists it breaks on a node starting before the line. Near the end of an incomplete tree, a candidate ending in an error at its own end is skipped unless its end is more than 50 units from the frontier. |
| `foldInside(node)` | Requires gap between first child’s end and last child’s start. Returns the middle; if the last child is error-flagged, extends through the parent’s end. |
| `foldEffect`, `unfoldEffect`, `foldState`, `foldedRanges` | Effects map start with +1, end with -1, dropping collapsed/inverted effect ranges. The field maintains replacement decorations and supplies them to the view. Delete user events remove strictly intersecting folds before mapping. Additions are batched, matching unfolds remove exact intervals, and explicit new main selection clears folds strictly covering its head. `foldedRanges` returns an empty range set when disabled. JSON is a flat numeric pair array, with parity and type checks on restore. Restored ranges use default widgets. Test same-transaction fold/unfold ordering and simultaneous duplicate fold effects against upstream; queued fold additions are installed after the effect loop. |
| `foldCode`, `unfoldCode`, `toggleFold` | Derive distinct selected view line blocks from selection heads. Fold first eligible line. Unfold the earliest-starting touched fold per selected line. Toggle unfolds touched ranges or scans backwards for a foldable containing span. Report success and dispatch only when eligible, installing code folding if this command must add folds and it is absent. Emit localized line-number announcements on these commands. |
| `foldAll`, `unfoldAll`, `foldKeymap` | Fold-all checks top-level ranges by advancing across the line block containing a folded range end. Its possible coverage depends on the current tree. Unfold-all clears all folds when any exist. Keys are Ctrl-Shift-[ / Ctrl-Shift-] (Cmd-Alt-[ / Cmd-Alt-] on macOS) and Ctrl-Alt-[ / Ctrl-Alt-] for all. |
| `codeFolding(config?)` and `FoldConfig` | Enables the state field and base theme. `placeholderText` defaults to `…`. `placeholderDOM(view,onclick,prepared)` can replace rendering. `preparePlaceholder(state,range)` computes data once per newly folded range, supplied to the widget. Default span has localized title and aria label and unfolds the line's fold on click. |
| `foldGutter(config?)` and `FoldGutterConfig` | `markerDOM(open)`, `openText` (⌄), `closedText` (›), `domEventHandlers`, and `foldingChanged(update)`. Includes `codeFolding()`. Builds markers for viewport line blocks, preferring an existing fold, and recomputes on document, viewport, language, fold field, tree identity, or callback change. Custom click may handle first. Default click unfolds or folds that line. Preserve accessibility strings, key bindings, and host line-block semantics with the view adapter. |

[Folding source](https://code.haverbeke.berlin/codemirror/language/src/commit/21a38068286652eceb17d8e02da88cbed52f8263/src/fold.ts)

### Highlighting and bidi isolates

| Public API | Contract |
|---|---|
| `HighlightStyle.define(specs,options?)`, `TagStyle`, `HighlightStyle` | `TagStyle` associates a tag or tag array with a static CSS class or CSS style properties. Generated rules keep specification order for cascade precedence. `all` is a class name or generated CSS style. `scope` is either exact top node type or a language facet-identity predicate. `themeType` is dark/light/unspecified. Exposes `specs`, optional `scope`, `style(tags)`, and nullable `module` (can be mounted outside the editor). |
| `syntaxHighlighting(highlighter,{fallback}?)`, `highlightingFor(state,tags,scope?)` | Normal highlighters compose all classes in precedence order, retaining duplicates. First fallback used only if no main highlighters are enabled. When `fallback` is true it takes the fallback branch ahead of theme gating. With no scope argument only unscoped highlighters qualify for `highlightingFor`. The extension installs CSS modules for `HighlightStyle` instances. Compare host generated class identity, rule order, installation and theme changes as separate assertions. |
| `defaultHighlightStyle` | Exported ordinary `HighlightStyle` with the exact ordered tag/class-style spec from upstream. Snapshot declarations and their order, including the #708 keywords, #940 comment and #f00 invalid rules, plus style modifiers and text-decoration styles. |
| `bidiIsolates({alwaysIsolate?}={})` | Build outer decoration marks and lowest-priority isolation ranges for `NodeProp.isolate` `rtl`, `ltr`, `auto`. Browser marks use `cm-iso`, inclusive=true, and `dir` and bidi direction payloads. Always isolate when explicitly requested, editor is RTL, or direction varies per line. Otherwise look only at visible text with the five source RTL ranges and a 4,096-unit cutoff per examined line/chunk. Clip to visible RTL sections and join nearby sections when less than 10 units apart. Tracks whether RTL has ever been detected in the active plugin. Recompute on changes to tree, document, viewport, or mode. |

The view highlighter uses high-precedence decorations computed per visible range. For an incomplete new tree of the same top type, preserve mapped previous decorations when the mapped covered end still reaches the viewport and the highlighter set has not changed. Otherwise rebuild on changes to tree identity, viewport, or highlighter set. [Editor highlighting](https://code.haverbeke.berlin/codemirror/language/src/commit/21a38068286652eceb17d8e02da88cbed52f8263/src/highlight.ts) · [Bidi isolates](https://code.haverbeke.berlin/codemirror/language/src/commit/21a38068286652eceb17d8e02da88cbed52f8263/src/isolate.ts)

### Bracket matching

| Public API | Contract |
|---|---|
| `Config`, `bracketMatching(config?)` | `afterCursor=true`, `brackets="()[]{}"`, `maxScanDistance=10000`, `renderMatch` default marks for positive/negative matches. Empty selections only. Search before the cursor in two orientations, then after the cursor in two orientations when enabled. Update on changed document, set selection, or resuming after composition. During composition map old decorations. Default styles use the `cm-matchingBracket` and `cm-nonmatchingBracket` classes. |
| `bracketMatchingHandle`, `MatchResult` | The type property optionally locates a subnode used as the hit and rendered range. A null handle suppresses a match start, or the end span for an already located partner. Result is null or `{start,end?,matched}`. A mismatched partner may have an end; a matched handle-less partner can lack one. |
| `matchBrackets(state,pos,dir,config?)` | Consumes only the bracket pairs and scan distance options. Resolve innermost tree using direction and walk ancestors to locate a nonempty eligible token. In the forward case hit-test handle `[from,to)`, in reverse `(from,to]`. Prefer `closedBy` / `openedBy`, then one-character node names. Scan siblings under the same parent with nesting depth. At depth zero an opposite-oriented unmatched token is a mismatch. For the plain-text fallback, match only candidates whose resolved type is identical to the starting type; this prevents matching across e.g. comments and code. Pair parity and nesting decide match or mismatch. Reaching document edge with no partner gives a start-only mismatch. Reaching the scan limit with more input gives null. Distances are checked between chunks, so test the behavior at exact limits and with long chunks. Falsy `brackets` or `maxScanDistance` restore defaults in the direct function. |

[Bracket matching source](https://code.haverbeke.berlin/codemirror/language/src/commit/21a38068286652eceb17d8e02da88cbed52f8263/src/matchbrackets.ts)

### Stream language and single-line stream

- `StreamLanguage<State>.define(spec)` returns a `Language` with no nested parsing, a generated top type named `Document`, and callbacks typed by the same state parameter throughout. `StreamParser<State>` includes `name`, `startState(indentUnit)`, mandatory `token(stream,state)`, `blankLine(state,indentUnit)`, `copyState`, `indent(state,textAfter,context)`, `languageData`, `mergeTokens`, and optional `tokenTable`. Defaults are empty name/data, start state `true`, no-op blank lines, a shallow object copy which also copies top-level array fields, null indentation, and adjacent equal-token merging. A token can update state without advancing temporarily, but ten consecutive non-progressing calls throw.
- Standalone initial state receives indent unit 4 and normal standalone tokenization receives tab size 4 and indent unit 2. Contextual parsing uses the editor’s indent unit and tab size. Recognized token words are space-separated, with dot-separated modifiers. Legacy aliases map to the documented tag vocabulary, including `variable-2`, `string-2`, `builtin` and `error`. Extra tags and tag arrays can be supplied through `tokenTable`. Unrecognized or misplaced parts warn once per part and parts that produce no tags use node type ID zero. Produced token types are cached by name and tag IDs.
- The parser emits balanced trees containing roughly 512-unit checkpoint chunks carrying copied state in a per-node property. Resume only from reusable fragment checkpoints, trimming 25 units at open edges. Map token ranges back across skipped gaps, honoring directional endpoints and permitting a token across a gap. Advance by line with early completion at the viewport frontier. More than 100,000 units behind a viewport contained by an input range, fabricate a fresh state at its start and mark the skipped prefix. Stop processing a line once a processed token's start passes 10,000. Track document length/coverage separately from visible token coverage.
- Indentation replays line tokenization from an eligible cached checkpoint, or from the node start using a fresh state. It gives up if more than 10,000 units need scanning. It calls `blankLine` during replay, applies earlier indent overrides via `StringStream`, and uses an editor-state-keyed replay start when indenting a range. Strip leading whitespace from the current logical line before invoking the custom rule.
- `StringStream(string,tabSize,indentUnit,overrideIndent?)` exposes mutable `string`, `pos`, `start`, and `indentUnit`. `eol` and `sol` observe position; `peek` and `next` use UTF-16 code units and indicate EOF with undefined. `eat` accepts literal, regex or predicate and consumes one match. `eatWhile` and `eatSpace` return whether they consumed any characters. `skipToEnd`, `skipTo`, and `backUp` reposition the cursor; `skipTo` leaves it before the found substring and returns undefined on failure. `column` computes and caches the column at token `start` in source. `indentation` uses a supplied override or leading-whitespace column width. `match` can test a literal or regex with optional consumption and literal case folding; regex matches must start at the current suffix start. `current` slices from `start` to `pos`. Preserve JS substring and regex behavior, including the result distinction of literal success versus regex captures and null failure.

[Stream language source](https://code.haverbeke.berlin/codemirror/language/src/commit/21a38068286652eceb17d8e02da88cbed52f8263/src/stream-parser.ts) · [Base interface](https://code.haverbeke.berlin/codemirror/streamparser/src/commit/e8750deb555c08c6b9cea9956daf748c23e3da92/src/index.ts) · [StringStream source](https://code.haverbeke.berlin/codemirror/streamparser/src/commit/e8750deb555c08c6b9cea9956daf748c23e3da92/src/stringstream.ts)

## Direct Lezer APIs and compatibility contracts

### Common parser and tree

| Public type/API | Contract |
|---|---|
| `Parser` | Implement `createParse(input,fragments,ranges)`; inherited `startParse` accepts string or `Input`, defaults fragments to [] and ranges to whole document. Explicit empty ranges normalize to a zero-width range at zero. Explicit ranges are sorted, nonempty and nonoverlapping by caller contract; when ranged, output offsets are relative to the first range start and gaps remain in document coordinates. `parse` advances repeatedly to a result. |
| `Input`, `PartialParse`, `ParseWrapper` | `Input` provides `length`, `chunk`, `read`, `lineChunks`. Non-EOF chunks start at requested absolute position and must be nonempty; line chunks are text to next line break or a single break. `PartialParse` gives `advance`, `parsedPos`, `stoppedAt`, `stopAt` with a nonincreasing stop ceiling. A returned tree may include nodes beyond the stop. `ParseWrapper` receives inner partial parse, input, original fragments, ranges. |
| `ChangedRange`, `TreeFragment` | The old/new pairs are `fromA,toA,fromB,toB`. Fragment has `from,to,tree,offset,openStart,openEnd`. Add offset to document positions to get tree positions. `addTree(tree,fragments=[],partial=false)` prepends a fragment from 0 to tree length and retains previous fragments ending beyond that length. `applyChanges(fragments,changes,minGap=128)` splits, offsets and marks opened edges, ignoring short unchanged gaps and returning the original collection on no edits. |
| `NodeProp<T>`, `NodePropSource` | Generative key with `perNode`, optional deserializer and optional combiner. `add` takes a name/group selector table or typed mapping callback and returns a source applied to a node type. Type-level installation of per-node props throws. Built-ins `closedBy`, `openedBy`, `group` are lists split on spaces, `isolate` is auto/LTR/RTL, `contextHash`, `lookAhead`, `mounted` are per-tree-instance. Invalid isolate strings throw; empty isolate is auto. |
| `NodeType`, `NodeSet` | `NodeType.define` takes ID, optional name/props, top/error/skipped flags. `none` is canonical anonymous type ID zero. Exposes `name,id,isTop,isError,isSkipped,isAnonymous,prop,is,match`; `is` accepts ID, name, or group, while `match` builds a selector function from space-separated names/groups. `NodeSet.types` is ID-indexed and checked when constructed. `extend` creates modified types where a prop source applies, combines sequential assignments when configured and preserves other node type identities. |
| `Tree`, `DefaultBufferLength`, `BuildData`, `BufferCursor` | `Tree(type,children,positions,length,props?)` exposes those fields except raw props, exposes `prop` and transferable `propValues`, plus `toString`, `empty`, and `balance({makeTree}?)`. Children are trees or buffers, positions are relative. `build` consumes postfix quads or a backwards `BufferCursor` (`pos,id,start,end,size,next,fork`), with `nodeSet,topID,start,bufferStart,length,maxBufferLength,reused,minRepeatType` controls. Packed output and lookahead/context/reuse markers affect incremental behavior. The LR runtime only stores the built-in lookahead prop for distances greater than 25. Default packed length is 1024. Balance anonymous repeat structure and retain related props/identity as specified. |
| `TreeBuffer` | Packed `buffer` (Uint16 quad records in preorder), `length`, `set`, and `toString()`. Fields are type, start, end and next index after this subtree. Packed nodes expose `tree=null` and can materialize via `SyntaxNode.toTree`. Preserve separate identity for logical nodes inside one buffer. |
| `Tree` navigation, `NodeIterator`, `IterMode` | `topNode`, `cursor(mode?)`, `cursorAt(pos,side?,mode?)`, `resolve`, `resolveInner`, `resolveStack`, `iterate({enter,leave,from,to,mode})`. Bias Neutral is strictly inside, Left allows an end at position, Right allows a start. Ordinary resolution ignores overlays, inner resolution enters them, and linked `NodeIterator {node,next}` from `resolveStack` covers host and overlay branches in order. Include or exclude buffers, anonymous nodes, inner replacements and overlays via flags `ExcludeBuffers,IncludeAnonymous,IgnoreMounts,IgnoreOverlays,EnterBracketed`. EnterBracketed affects position entry at bracketed overlay boundaries, with documented limitations for cursors. Returning false from enter skips children and leave. |
| `SyntaxNodeRef`, `SyntaxNode` | Lightweight refs have `from,to,type,name,tree,node,matchContext`. Stable nodes expose `parent,firstChild,lastChild,childAfter,childBefore,enter,nextSibling,prevSibling,prop,cursor,resolve,resolveInner,enterUnfinishedNodesBefore,toTree,getChild,getChildren`. Match context uses actual ancestor names, empty path components are single ancestor wildcards. Child type/name/group lookup can be bracketed by named siblings. Parent resolution may leave the starting subtree, and error-marked ancestors are tracked for incomplete constructs. |
| `TreeCursor`, `NodeWeakMap<T>` | Mutable cursor additionally supports `firstChild,lastChild,childAfter,childBefore,enter,parent,nextSibling,prevSibling,next,prev,moveTo,iterate`. Query node and tree identity on the current position. Traversal is preorder or last-child-first preorder; `next(false)`/`prev(false)` skip children. Failed navigation should match the upstream position behavior. Weak map offers `set,get,cursorSet,cursorGet` over reusable tree identities, plus per-node buffer indexes, so reconstructed wrappers over the same storage see the same payload. |
| `MountedTree`, `NestedParse`, `parseMixed` | A mount records `tree,overlay,parser,bracketed`. Null overlay replaces the whole host in regular traversal. Overlay ranges are host-relative in the mount, potentially disjoint. Nest callback receives node ref and input and returns parser plus optional overlay ranges or callback resolving descendant spans and an optional bracketed flag. Wrapper parses outer tree, scans for mounts in bounded work (2,000 scan budget and an extra cost for each started nested parser), then advances inner parses. Continue scanning over multiple calls; respect stops and partial previous inner progress. Keep `parsedPos` monotonic and account for unresolved overlays and unfinished children. Reuse reusable inner nodes and mounted parse identities across outer edits subject to overlap/stop constraints. |

[Common exports](https://code.haverbeke.berlin/lezer/common/src/commit/885cff0d1b1623eb4c684ae2dda0e14624cb4543/src/index.ts) · [Parser and fragments](https://code.haverbeke.berlin/lezer/common/src/commit/885cff0d1b1623eb4c684ae2dda0e14624cb4543/src/parse.ts) · [Tree and cursor](https://code.haverbeke.berlin/lezer/common/src/commit/885cff0d1b1623eb4c684ae2dda0e14624cb4543/src/tree.ts) · [Mixed parser](https://code.haverbeke.berlin/lezer/common/src/commit/885cff0d1b1623eb4c684ae2dda0e14624cb4543/src/mix.ts)

### Lezer highlighting

| Public type/API | Contract |
|---|---|
| `Tag`, `Tag.define`, `Tag.defineModifier` | The API exposes tag identity, ordered `set`, `toString`, anonymous/named root or subtype creation, and modifier constructors. Deriving a plain subtype from a modified tag errors. Modifiers are interned per base and modifier set, idempotent, and commute by identity. Fallback order includes subconfigurations and parent tags in the precise order of `set`. |
| `styleTags`, `getStyleTags` | Compile space-separated selectors to a `NodePropSource`. Slash paths match direct ancestors, `*` matches a single ancestor, JSON quotes escape reserved node names, suffix `/...` inherits style, and `!` makes a node opaque. Reject invalid paths and wildcard final components. Match deeper contexts first; a separately added source with equal depth is considered first by the combiner. Return the first context match as `{tags,opaque,inherit}` or null. |
| `Highlighter`, `tagHighlighter` | `style(tags)` returns class string or null, with optional top `scope(type)`. Takes pairs of tags or groups and classes with optional scope and `all` class. Later entries for an identical tag replace earlier ones. Each input tag uses the first mapped fallback in its specificity set, then concatenate in input order, keeping duplicates. |
| `highlightTree`, `highlightCode` | Emit ordered clipping-aware class spans, flush on class change, reselect scopes at top nodes, and respect inheritance and opacity. Overlay segments highlight using their own active scopes and reset inherited classes; base content remains visible between segments. Replacement mounts also reset inherited class input. `highlightCode` emits unstyled gaps as empty class, splits on LF, calls `putBreak` for each and does not emit empty text segments. |
| `tags`, `classHighlighter` | Preserve all named tags, their identity/parent links and modifier order. `classHighlighter` is a stable external CSS mapping, including multi-class strings like `tok-variableName tok-local` and aliases `tok-string2`, `tok-variableName2`. Export the whole vocabulary and snapshot the full table. |

[Highlight source and vocabulary](https://code.haverbeke.berlin/lezer/highlight/src/commit/411321ba47cffc8845e79e1a3c773e0bcaf8b5b5/src/highlight.ts)

### Lezer LR runtime

| Public type/API | Contract |
|---|---|
| `LRParser` | Implements common parse, start, and create interfaces. Public `nodeSet,topNode,configure,hasWrappers,getName`. `configure` clones the configuration while sharing unchanged tables; appends wrappers, can change the top rule, optional dialect, type props, tokenizer and specializer replacements by identity, context tracking, strictness, and tree buffer cutoff. Unknown top throws. Omitted settings are retained. `getName` exposes names from generated tables, or the named node / numeric term string without a names table. |
| `ParserConfig` | `props,top,dialect,tokenizers[{from,to}],specializers[{from,to}],contextTracker,strict,wrap,bufferLength`. Default buffer cutoff is 1024. Strict grammar parse raises on input error instead of recovery. Preserve option edge cases where an explicit empty string uses the existing top/dialect, plus wrapper order. |
| `LRParser.deserialize`, `LocalTokenGroup` | Exported for generated grammars. Deserializer accepts compact encoded or typed state/action/goto data, table format version (14 at the pinned commit), top rules, node types/props, external sources, token data, dialects, specialization, dynamic precedences, context and term names. `LocalTokenGroup(data,precTable,elseToken?)` consumes local token tables and can emit a fallback term. Preserve the generated-table interface even when OCaml callers use a typed constructor. |
| `ContextTracker<T>` | `start`, optional `shift(context,term,stack,input)`, `reduce` with same shape, `reuse(context,tree,stack,input)`, `hash(context)`, `strict` default true. Callbacks return new values. Context hashes limit reuse under strict tracking; missing callbacks preserve context, missing hash defaults zero. |
| `InputStream` | `next,pos,peek(offset),advance(n=1),acceptToken(term,endOffset=0),acceptTokenTo(term,endPos)`. Reads UTF-16 code units, EOF is -1, offsets are logical within allowed ranges, and exposed positions stay absolute. Record forward lookahead for incremental reuse, while lookbehind beyond 25 units is outside the safety of built-in reuse assumptions. |
| `ExternalTokenizer`, `ExternalOptions` | Callback `(input,stack)` reports acceptance via input. Optional `contextual` disables result caching across applicable stacks, `fallback` permits running when earlier token produced no viable action, and `extend` allows lower-priority tokenizers to continue. All default false. |
| `Stack` | Tokenizer-facing `pos,context,canShift(term),parser,dialectEnabled(id)`. `canShift` can simulate reductions before shifting. Keep stack/state snapshots and context scoped to the callback. |

Runtime reuse depends on safe fragment boundaries, node type identity, context hash and token lookahead. Preserve token DFA precedence, shift/reduce and stack splitting, dynamic precedence, error insertion/deletion/forced reductions, buffer packing and balancing, absolute coordinate behavior on disjoint ranges, and mixed wrapper ordering. These affect indentation, folding, and bracket matching even when the parsed document is invalid. [LR exports](https://code.haverbeke.berlin/lezer/lr/src/commit/df257eb65972a2eefef4c938108c6a0a5363eef5/src/index.ts) · [Parser](https://code.haverbeke.berlin/lezer/lr/src/commit/df257eb65972a2eefef4c938108c6a0a5363eef5/src/parse.ts) · [Tokenizers](https://code.haverbeke.berlin/lezer/lr/src/commit/df257eb65972a2eefef4c938108c6a0a5363eef5/src/token.ts) · [Stack](https://code.haverbeke.berlin/lezer/lr/src/commit/df257eb65972a2eefef4c938108c6a0a5363eef5/src/stack.ts) · [Table decoding](https://code.haverbeke.berlin/lezer/lr/src/commit/df257eb65972a2eefef4c938108c6a0a5363eef5/src/decode.ts)

## Test inventory and OCaml mapping

### Reference run

The pinned sources were built into a scratch npm workspace on macOS with Node v24.21.0. Language and Streamparser were built with `cm-buildhelper src/index.ts`. Common, Highlight, LR and Generator used their `node build.js` scripts, and the resulting package distributions were used for test dependency resolution. The reference also used `@codemirror/state` 6.7.6, `@codemirror/view` 6.44.2, `style-mod` 4.1.5, `@lezer/javascript` 1.5.7, and `ist` 1.1.7.

| Suite | Command from clone | Result |
|---|---|---|
| Language | `cm-runtests` | 13 passing. The incremental parse case executed its timing and edit assertions on this run. |
| Common | `mocha` with repository loader config | 34 passing on isolated retry. The cursor throughput case failed in the initial concurrent run at approximately 4,244 visits/ms versus a greater-than-10,000 assertion. All other Common assertions passed in both runs. |
| Generator / LR | `mocha` with repository loader config | 137 passing. Grouped into 103 fixture-generated cases from 66 files, 33 procedural parser cases and one fixture parser case. |
| Highlight, Streamparser | No dedicated tests in either pinned tree | Cover through the added parity corpus below. |
| LR checkout | `npm test` delegates to Generator | Treat the Generator run as the LR reference. |

Reference test files are linked below. The appendix enumerates every case the runners discovered, including repeated fixture titles.

| Test source | Count | OCaml suite and assertions |
|---|---:|---|
| [Language `test-fold.ts`](https://code.haverbeke.berlin/codemirror/language/src/commit/21a38068286652eceb17d8e02da88cbed52f8263/test/test-fold.ts) | 2 | `language/fold`. Enable the field, add two ranges, remove one effect-matched range, and round trip folded ranges through editor state JSON. Assert exact ranges. |
| [Language `test-syntax.ts`](https://code.haverbeke.berlin/codemirror/language/src/commit/21a38068286652eceb17d8e02da88cbed52f8263/test/test-syntax.ts) | 4 | `language/parse_context` and `language/indent`. Exact JavaScript tree for `let x = 10`. Incremental stop/work/resume and edit on 5,000 lines; upstream can short-circuit this test on a very fast machine, so keep a deterministic multi-step counterpart. Indent widths and strings for default, custom spaces, tabs at tab size 8 and U+3000. Invalid empty, mixed and non-whitespace units error. |
| [Language `test-stream-parser.ts`](https://code.haverbeke.berlin/codemirror/language/src/commit/21a38068286652eceb17d8e02da88cbed52f8263/test/test-stream-parser.ts) | 7 | `language/stream`. Exact token tree, no restart for applicable edit, indentation state count at 0/10/100/1000, fabricated state for far viewport with a measured sparse/populated tree, avoid tokenizing far beyond viewport, disjoint ranges with a token spanning the gap, and custom token tags. |
| [Common `test-tree.ts`](https://code.haverbeke.berlin/lezer/common/src/commit/885cff0d1b1623eb4c684ae2dda0e14624cb4543/test/test-tree.ts) | 29 | `lezer_common/tree`. Copy fixtures and verify IDs, positions, syntax node parent caching, cursor behavior, anon modes, range/leave order, buffer materialization and reuse, context matching and repeat lookahead. Keep throughput as an isolated benchmark on each backend. |
| [Common `test-mix.ts`](https://code.haverbeke.berlin/lezer/common/src/commit/885cff0d1b1623eb4c684ae2dda0e14624cb4543/test/test-mix.ts) | 5 | `lezer_common/mixed`. Preserve mount identity across an edit after stop, scanning over multiple advance calls, monotonic `parsedPos`, stop during scan, and overlay ranges across multi-step scans. |
| [Generator `test-parse.ts`](https://code.haverbeke.berlin/lezer/generator/src/commit/e1507d7655cf8a02563fdfd7004fab6e57937643/test/test-parse.ts) | 33 | `lezer_lr/incremental`, `lezer_lr/sequences`, `lezer_lr/tops`, `lezer_common/mixed_integration`. Preserve counts, offsets, sharing thresholds, configuration, tree/buffer modes, recovery under load, wrappers, stopped overlays, nesting and reuse. Export the exact small parser tables from the source grammar fixtures before porting these assertions. |
| [Generator `test-cases.ts`](https://code.haverbeke.berlin/lezer/generator/src/commit/e1507d7655cf8a02563fdfd7004fab6e57937643/test/test-cases.ts), [`test/cases`](https://code.haverbeke.berlin/lezer/generator/src/commit/e1507d7655cf8a02563fdfd7004fab6e57937643/test/cases) | 103 | Run fixture grammars with the pinned generator. For valid fixture inputs, export tables/properties/hooks and run the corresponding exact output trees on the OCaml LR engine. Keep expected generation-time diagnostics with the generator reference job until grammar compilation is in scope. Retain fixtures with repeated case names by source ordinal. |
| [Generator `test-test.ts`](https://code.haverbeke.berlin/lezer/generator/src/commit/e1507d7655cf8a02563fdfd7004fab6e57937643/test/test-test.ts) | 1 | `oracle/file_tests`. Checks diagnostic format when `fileTests` throws while reading malformed fixture content. The source catches the exception and checks the message but has no explicit assertion that it must throw. Require the expected throw if the fixture reader is reimplemented. |

### Parity cases to add beyond the upstream suite

| Contract | Differential and integration cases |
|---|---|
| Language data and discovery | Precedence and property presence across provider/base/override; root and mounted variants with equal names and distinct facet identities; side at both ends and between disjoint/bracketed overlays; nonzero sublanguage placement; first predicate, extend/replace, no data/no language; language reconfiguration; extension inclusion; filename regex vs suffix and case rules; fuzzy short-word behavior; concurrent loader success/rejection/retry plus support-or-loader validation. |
| Parse context and scheduler | No language; empty document and viewport; partial and complete targets; forced publication and null result; map positions across multiple changes; skip/retry after viewport touch or async placeholder resolves; uncaught parser exception restores scoped context; fake clock for budget limits, idle fallback/cancel, focused bonus, selection updates, input-pending, publication on cutoff, and async failure logging. Test that advancing the working tree leaves the earlier editor snapshot stable and that stale callbacks respect the current document/language. |
| Node properties and tree/fragment interoperability | Per-type versus per-instance properties, combiner order and duplicate sources, buffer lookup and null tree, weak map sharing after edits, clipped trees, exact bias, boundary mounts, cursor behavior on failed navigation, short gaps, absent/empty ranges, context hashes, external lookahead, and ranged parsing positions. |
| Indentation | Service defer/inherit/zero; unsupported or unfinished tree; explicit/implicit close; aligned opener with skipped children and spaces; clipping at 100/200 units; simulated break at 0, positive and double break; tab columns versus indent width; siblings/cousins in base calculation; continuation, multiple selections, input event gating, and sequential range overrides. |
| Folding | Service precedence, candidate/outer range selection at line end, incomplete parse heuristic and error-ended fold, effect mapping with collocated edits, delete vs programmatic changes, explicit selection boundary, duplicates/order, keys and multi-range commands, malformed/persisted JSON, customized placeholder data and rendering, announcements, gutter marker invalidation, custom click precedence, and RTL or wrapped view line blocks. |
| Bracket matching | No token, unmatched EOF, scan cutoff and whole-chunk behavior; two directions and wrong closing type; nested delimiters in mixed parse, comments and strings, node props with aliases and multi-character handles, null and zero-width handles, empty/multiple/nonempty cursor ranges, custom renderer and IME pause/resume. |
| Highlighting | All named tags, exact inheritance/modifier ordering, duplicate classes and selector precedence, invalid selector input, path wildcard, JSON-quoted names, opaque versus inherited styles, overlays and mixed top scoping, fallback/theme gating, fixed class and generated CSS order, unstyled gaps and newlines with clipping, and decoration preservation when the tree is temporarily shorter during editing. |
| Bidi isolates | All three directions, auto and always paths, document/line RTL detection boundaries including 4,096-unit cap, editor direction mode transitions, viewport changes, skipped/mounted nodes, overlapping ranges, visible clipping and bidi visual order in each renderer. |
| Stream and StringStream | Every method at EOF and token-boundary positions; capture/no-consume/case/regex flags; tab and Unicode whitespace columns; standalone defaults; state copies including top-level arrays and falsy primitive checkpoint values; token progress fails after ten tries, token alias/custom/modifier warnings, skip frontier, blank lines, merging toggles, long lines, replay cap and disjoint range offsets. |
| LR runtime and table ABI | Deserialize format version 14 and reject mismatched versions. Test DFA token precedence and local groups, external tokenizer contextual/fallback/extend, replacement identity, dynamic precedence, strict/recover behavior, custom top and dialect including empty strings, context hash/reuse and nested partial parse/table round trips. Assert generated table IDs and property ordering with actual JS and an embedded-language grammar. |

## OCaml implementation recommendations

1. **Write and approve the parity spec before production code.** Use one trace ID per API/observable contract and preserve the upstream file, case name, and ordinal. Pin shared data to the six commits above and publish exact oracle inputs and results. Map state/view boundary expectations to the matching package owners before implementation.
2. **Provide one shared position model.** Use private `Offset.t` and validated half-open `Range.t` with UTF-16 code-unit offsets. Native UTF-8, Unicode scalar, or grapheme indices need explicit conversion. Preserve behavior at isolated surrogate and CR/LF boundaries where JS methods operate on UTF-16. Keep line-break, column-width, regex, casing and whitespace operations source-specific. A native regex engine may need a compatibility layer for ECMAScript match and state semantics; check behavior against the real patterns used by grammars. Use variants for directional bias and range endpoint affinity.
3. **Implement `Lezer_common` first.** Expose abstract `Node_type`, `Node_set`, `Tree`, `Tree_buffer`, `Syntax_node`, `Tree_cursor`, `Node_weak_map`, `Fragment`, and `Parser`. Use a generative typed key with separate phantom scopes for type vs tree-instance props and an existential property store with a type-equality witness. A node type has an ID within a node set and an identity across reused trees. Preserve both. Make stored trees immutable after publication, with distinct mutable cursor state. Use tree object identity plus buffer index for caches. Construct mounted trees through private builder staging or structurally shared immutable copies so a reused published tree cannot be silently changed. Expose typed `Partial_parse.step` yielding `More | Done of tree`, progress and stop. Retain a document parser implementing `DocInput` over the persistent editor text abstraction.
4. **Build `Lezer_lr` and `Lezer_highlight` independently over Common.** LR should decode a versioned table ABI using explicit unsigned 16- and 32-bit representations, with typed term, top and dialect IDs. Keep typed context state inside a parser package, exposing tokenizer-facing queries through a narrow stack capability. Import tables from the pinned generator and supply external tokenizers, specializers, context and node-prop callbacks in OCaml. Plain serialized JSON can carry data tables but cannot carry executable hooks. Highlight should intern tags and modifiers, compile selectors to its own data type, and emit semantic spans with stable precedence. Preserve CSS class order and compare default CSS rules independently of generated class counter values across backend instances.
5. **Provide `Language`, `Lr_language`, `Stream_language`, `String_stream`, `Indent`, `Fold`, `Bracket_matching`, `Syntax_highlighting`, and `Bidi_isolates` over shared parser and editor interfaces.** Use generative typed metadata keys and ordered heterogeneous facet values. Expose an interop registry for string-named extension keys to preserve unknown language data. Model indentation using `Defer | Inherit | Columns of int`. Model bracket hits using matched/mismatched variants carrying an optional end, with option for no result. Use a typed stream grammar record requiring an explicit state-copy implementation for mutable state and a convenience constructor for stateless/immutable state. Preserve JS-shaped string token specifications and regexp semantics at the compatibility edge.
6. **Keep the state machine separate from the platform adapter.** Encode parse work and publication as explicit session operations, with a narrowly scoped context for synchronous parser callbacks. Track document revisions in the host loop and validate them when publishing async results. Put idle timing, clock, pending input, promises/futures, cancellation, view transactions, DOM/style mounting, native draw annotations, and accessibility behind interfaces. Test injected scheduler and renderer-boundary events. Define a single installed language extension shape with both host implementations.
7. **Run one parity corpus for both targets.** Run OCaml tests with Dune natively and with Melange under Node for the shared core. Use browser integration tests for DOM/CSS, composition, text direction, folding, and idle callback branches, and native harness tests for host layout, bidi and key actions. Replay seeded edit streams against pinned JS and both OCaml backends. Compare tree and mounted ranges, query predicates, fragment offsets, identity/reuse relationships, tag spans, transactions and presentation events. Run functional tests deterministically and isolate wall-clock throughput measurements by target and hardware.

The critical path is the shared tree/parser contracts and document/view interfaces. Common and UTF-16 decisions constrain the LR, Highlight, stream and editor-facing work. The generator fixture export and adapter conformance spec can proceed in parallel. Keep browser DOM callbacks and native renderer callbacks visibly platform-specific while sharing their behavioral inputs and results.

## Appendix A. Exact upstream test inventory

Numbers are in execution order within each suite. Generator fixture prefixes correspond to the source file basename. For repeated display titles, use the number and occurrence together as the test identifier.

### Language (13)

1. Folding › stores fold state
2. Folding › can store fold state as JSON
3. StreamLanguage › can parse content
4. StreamLanguage › can reuse state on updates
5. StreamLanguage › can find the correct parse state for indentation
6. StreamLanguage › will make up a state when the viewport is far away from the frontier
7. StreamLanguage › doesn't parse beyond the viewport
8. StreamLanguage › supports gaps
9. StreamLanguage › accepts custom token types
10. ParseContext › can parse a document
11. ParseContext › can parse incrementally
12. Indentation › tracks indent units
13. Indentation › errors for bad indent units

### Common (34)

1. parseMixed › reuses inner parses after an edit in a stopped parse
2. parseMixed › finds nested regions over several advance calls
3. parseMixed › never moves parsedPos backwards
4. parseMixed › can be stopped while finding nested regions
5. parseMixed › keeps overlay ranges when finding nested regions takes several steps
6. SyntaxNode › can resolve at the top level
7. SyntaxNode › can resolve deeper
8. SyntaxNode › can resolve in a large tree
9. SyntaxNode › caches resolved parents
10. SyntaxNode › skips anonymous nodes
11. SyntaxNode › allows access to the underlying tree
12. SyntaxNode › getChild › can get children by group
13. SyntaxNode › getChild › can get single children
14. SyntaxNode › getChild › can get children between others
15. TreeCursor › iterates over all nodes
16. TreeCursor › iterates over all nodes in reverse
17. TreeCursor › works with internal iteration
18. TreeCursor › handles iterating out of bounds
19. TreeCursor › internal iteration can be limited to a range
20. TreeCursor › can leave nodes
21. TreeCursor › can move to a given position
22. TreeCursor › can move into a parent node
23. TreeCursor › can move to a specific sibling
24. TreeCursor › isn't slow
25. TreeCursor › can produce nodes
26. TreeCursor › can produce node from cursors created from nodes
27. TreeCursor › reuses nodes in buffers
28. TreeCursor › skips anonymous nodes
29. TreeCursor › stops at anonymous nodes when configured as full
30. matchContext › can match on nodes
31. matchContext › can match wildcards
32. matchContext › can mismatch on nodes
33. matchContext › can match on cursor
34. Tree.build › doesn't over-state the look-ahead of balanced repeat nodes

### Generator / LR (137)

1. Cases › AlternativeTop/Recognize "a"
2. Cases › AlternativeTop/Recognize "a" (occurrence 2)
3. Cases › AlternativeTop/Recognize "b"
4. Cases › AnyChar/Matches any char
5. Cases › AnyChar/Matches astral chars
6. Cases › AnyChar/Doesn't match multiple chars
7. Cases › Astral/Tokens with astral characters
8. Cases › AstralRuleName/Rules with astral characters
9. Cases › AutoDelimTag/Assigns delimiter node props
10. Cases › AutoDelimTag/Sees through rules
11. Cases › AutoDelimTag/Doesn't assign delim when tokens self-close
12. Cases › AutoDelimTag/Doesn't assign delim when tokens are part of a choice
13. Cases › AutoDelimTag/Recognizes named literals
14. Cases › BadGroup fails
15. Cases › BadPseudoProp fails
16. Cases › BinaryExpr/Parenthesized
17. Cases › BinaryExpr/Associativity
18. Cases › BinaryExpr/Precedence
19. Cases › BinaryExpr/Mixed precedence
20. Cases › BinaryExpr/Duplicate operator
21. Cases › BinaryExpr/Dropped character
22. Cases › BinaryExpr/Missing operator
23. Cases › Conflict/Arrow
24. Cases › Conflict/Paren expr
25. Cases › ConflictingTopName fails
26. Cases › Cut/Statement is block
27. Cases › CyclicPrec fails
28. Cases › DeepBinary/Can parse a very deep set of expressions
29. Cases › DeepConflict/Resolve
30. Cases › DefineGroup/Adds the group prop
31. Cases › Dialect/No dialect
32. Cases › Dialect/No dialect, error
33. Cases › Dialect/Dialect A
34. Cases › Dialect/Dialect A, error
35. Cases › Dialect/Dialect B
36. Cases › Dialect/Both dialects
37. Cases › DynamicPrecedence/Prefers As
38. Cases › DynamicPrecedence/Can parse Bs
39. Cases › DynamicPrecedence/Will use penalized rules when necessary
40. Cases › EmptyAfterLookahead/Doesn't produce corrupt trees
41. Cases › EmptyChoice fails
42. Cases › EmptyExpressions/Ignores empty expressions
43. Cases › EmptyReduceAfterSkip/Keeps the empty reduction after the skipped token
44. Cases › EmptyToken fails
45. Cases › Eof/Matches EOF markers
46. Cases › ExplicitConflict fails
47. Cases › ExplicitInline/Compiles
48. Cases › ExternalProp/Attaches the prop
49. Cases › ExternalSpecializer/Produces specialized tokens
50. Cases › ExternalTokens/Uses external tokens
51. Cases › ForcedSkipReduce/Properly terminates unfinished skipped terms
52. Cases › InconsistentSkip fails
53. Cases › InlineRule/Assigns tags to tagged expressions
54. Cases › InvalidTokenArg fails
55. Cases › LocalTokenSpecialize/Assigns the proper group to states
56. Cases › LocalTokens/Can parse else tokens
57. Cases › LocalTokensBadMix fails
58. Cases › LocalTokensBadSkip fails
59. Cases › LongerToken/Properly splits tokens
60. Cases › MoveSkip/Puts skipped tokens before optional content outside of a node
61. Cases › MoveSkip/Puts them inside if the node continues
62. Cases › MoveSkip/Can handle multiple comments
63. Cases › NameRules/Uses names assigned to rules
64. Cases › NodeDeclaration/Adds a document node
65. Cases › NodeDeclaration/Applies punctuation info
66. Cases › NotLALR/Can parse
67. Cases › OverlappingGroup fails
68. Cases › OverlappingToken fails
69. Cases › PrecedenceOrder/Doesn't create an accidental ordering
70. Cases › Recover/Can resynchronize to an outer context
71. Cases › Recover/Properly places end-of-file errors
72. Cases › RecoverInsertInParent/It inserts the error for insertion in the right place
73. Cases › RecoverRecursiveEof/Incomplete
74. Cases › RecursiveToken fails
75. Cases › ScopedSkip/Applies the correct skip rules
76. Cases › ScopedSkip/Marks invalid whitespace
77. Cases › SeparateConflictingTokens/Token from unrelated state can't shadow
78. Cases › SkipExpr/Can skip the simple part of the skip expression
79. Cases › SkipExpr/Outputs tags from skipped content
80. Cases › SkipPosition/Puts skipped content in the right tree position
81. Cases › Specialize/Can use a contextual keyword as regular identifier
82. Cases › Specialize/Can not use a non-contextual keyword as identifier
83. Cases › Specialize/Use of extended token can be determined by next token
84. Cases › SpecializeWrong fails
85. Cases › TailRecursiveToken/Single part
86. Cases › TailRecursiveToken/Interpolation
87. Cases › TailRecursiveToken/Dollar signs
88. Cases › TokenArgs/Allows parameterized tokens
89. Cases › TokenArgs/Tokens can call other tokens
90. Cases › TokenExpr/Word tokens
91. Cases › TokenExpr/Numbers and operators
92. Cases › TokenGroups/Disambiguates division from regexp
93. Cases › TokenPrecedence/Token precedence
94. Cases › TopName/It keeps a lower-case top rule name
95. Cases › TrailingComma/With trailing comma
96. Cases › TrailingComma/Without trailing comma
97. Cases › Tuple/Can parse with trailing comma
98. Cases › Tuple/Can parse without trailing comma
99. Cases › UndefinedTokenRule fails
100. Cases › Whitespace/Skips whitespace
101. Cases › Whitespace/Skips comments
102. Cases › WrongTokenArgs fails
103. Cases › ZeroLengthReduction/Puts zero-length reductions in the right parent
104. parsing › can parse incrementally
105. parsing › assigns the correct node positions
106. parsing › can resolve positions in buffers
107. parsing › can resolve positions in trees
108. parsing › supports forward iteration in buffers
109. parsing › supports forward iteration in trees
110. parsing › supports partial forward iteration in buffers
111. parsing › supports partial forward iteration in trees
112. parsing › can skip individual nodes during iteration
113. parsing › doesn't incorrectly reuse nodes
114. parsing › can cache skipped content
115. parsing › doesn't get slow on long invalid input
116. parsing › supports input ranges
117. parsing › doesn't reuse nodes whose tokens looked ahead beyond the unchanged fragments
118. sequences › balances parsed sequences
119. sequences › creates a tree for long content-less repeats
120. sequences › balancing doesn't get confused by skipped nodes
121. sequences › caches parts of sequences
122. sequences › can reuse open-end repeat nodes with skipped tokens between them
123. sequences › assigns the right positions to sequences
124. sequences › doesn't blow up the tree depth when reusing repeat nodes
125. multiple tops › parses named tops
126. multiple tops › parses first top as default
127. mixed languages › can mix grammars
128. mixed languages › supports conditional nesting
129. mixed languages › can parse incrementally across nesting
130. mixed languages › can create overlays
131. mixed languages › adds a mount even for empty nodes
132. mixed languages › can resolve a stack
133. mixed languages › reuses ranges from previous parses
134. mixed languages › properly handles fragment offsets
135. mixed languages › supports nested overlays
136. mixed languages › re-parses cut-off inner parses even if the outer tree was finished
137. test › handle parser error

## Appendix B. Standard Lezer highlight vocabulary

A dash means no parent or class. The class column is the result for a single unmodified tag, including fallback to a parent. The table is emitted in upstream export order.

| Tag | Direct parent | classHighlighter result |
|---|---|---|
| `comment` | — | `tok-comment` |
| `lineComment` | `comment` | `tok-comment` |
| `blockComment` | `comment` | `tok-comment` |
| `docComment` | `comment` | `tok-comment` |
| `name` | — | — |
| `variableName` | `name` | `tok-variableName` |
| `typeName` | `name` | `tok-typeName` |
| `tagName` | `typeName` | `tok-typeName` |
| `propertyName` | `name` | `tok-propertyName` |
| `attributeName` | `propertyName` | `tok-propertyName` |
| `className` | `name` | `tok-className` |
| `labelName` | `name` | `tok-labelName` |
| `namespace` | `name` | `tok-namespace` |
| `macroName` | `name` | `tok-macroName` |
| `literal` | — | `tok-literal` |
| `string` | `literal` | `tok-string` |
| `docString` | `string` | `tok-string` |
| `character` | `string` | `tok-string` |
| `attributeValue` | `string` | `tok-string` |
| `number` | `literal` | `tok-number` |
| `integer` | `number` | `tok-number` |
| `float` | `number` | `tok-number` |
| `bool` | `literal` | `tok-bool` |
| `regexp` | `literal` | `tok-string2` |
| `escape` | `literal` | `tok-string2` |
| `color` | `literal` | `tok-literal` |
| `url` | `literal` | `tok-url` |
| `keyword` | — | `tok-keyword` |
| `self` | `keyword` | `tok-keyword` |
| `null` | `keyword` | `tok-keyword` |
| `atom` | `keyword` | `tok-atom` |
| `unit` | `keyword` | `tok-keyword` |
| `modifier` | `keyword` | `tok-keyword` |
| `operatorKeyword` | `keyword` | `tok-keyword` |
| `controlKeyword` | `keyword` | `tok-keyword` |
| `definitionKeyword` | `keyword` | `tok-keyword` |
| `moduleKeyword` | `keyword` | `tok-keyword` |
| `operator` | — | `tok-operator` |
| `derefOperator` | `operator` | `tok-operator` |
| `arithmeticOperator` | `operator` | `tok-operator` |
| `logicOperator` | `operator` | `tok-operator` |
| `bitwiseOperator` | `operator` | `tok-operator` |
| `compareOperator` | `operator` | `tok-operator` |
| `updateOperator` | `operator` | `tok-operator` |
| `definitionOperator` | `operator` | `tok-operator` |
| `typeOperator` | `operator` | `tok-operator` |
| `controlOperator` | `operator` | `tok-operator` |
| `punctuation` | — | `tok-punctuation` |
| `separator` | `punctuation` | `tok-punctuation` |
| `bracket` | `punctuation` | `tok-punctuation` |
| `angleBracket` | `bracket` | `tok-punctuation` |
| `squareBracket` | `bracket` | `tok-punctuation` |
| `paren` | `bracket` | `tok-punctuation` |
| `brace` | `bracket` | `tok-punctuation` |
| `content` | — | — |
| `heading` | `content` | `tok-heading` |
| `heading1` | `heading` | `tok-heading` |
| `heading2` | `heading` | `tok-heading` |
| `heading3` | `heading` | `tok-heading` |
| `heading4` | `heading` | `tok-heading` |
| `heading5` | `heading` | `tok-heading` |
| `heading6` | `heading` | `tok-heading` |
| `contentSeparator` | `content` | — |
| `list` | `content` | — |
| `quote` | `content` | — |
| `emphasis` | `content` | `tok-emphasis` |
| `strong` | `content` | `tok-strong` |
| `link` | `content` | `tok-link` |
| `monospace` | `content` | — |
| `strikethrough` | `content` | — |
| `inserted` | — | `tok-inserted` |
| `deleted` | — | `tok-deleted` |
| `changed` | — | — |
| `invalid` | — | `tok-invalid` |
| `meta` | — | `tok-meta` |
| `documentMeta` | `meta` | `tok-meta` |
| `annotation` | `meta` | `tok-meta` |
| `processingInstruction` | `meta` | `tok-meta` |

Standard modifiers in declaration order are `definition`, `constant`, `function`, `standard`, `local`, `special`.

### Default editor highlight rules

The following rules are in upstream order. Later rules have higher cascade precedence when declarations target the same CSS property.

| Tag selector | Declaration |
|---|---|
| `meta` | `color = #404740` |
| `link` | `textDecoration = underline` |
| `heading` | `textDecoration = underline`, `fontWeight = bold` |
| `emphasis` | `fontStyle = italic` |
| `strong` | `fontWeight = bold` |
| `strikethrough` | `textDecoration = line-through` |
| `keyword` | `color = #708` |
| `atom`, `bool`, `url`, `contentSeparator`, `labelName` | `color = #219` |
| `literal`, `inserted` | `color = #164` |
| `string`, `deleted` | `color = #a11` |
| `regexp`, `escape`, `special(string)` | `color = #e40` |
| `definition(variableName)` | `color = #00f` |
| `local(variableName)` | `color = #30a` |
| `typeName`, `namespace` | `color = #085` |
| `className` | `color = #167` |
| `special(variableName)`, `macroName` | `color = #256` |
| `definition(propertyName)` | `color = #00c` |
| `comment` | `color = #940` |
| `invalid` | `color = #f00` |
