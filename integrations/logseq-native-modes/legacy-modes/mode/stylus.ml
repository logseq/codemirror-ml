(* Ported from CodeMirror Legacy Modes 6.5.5 (cee55a6909d5497a48960d19ed7d53ce8e5d59a7).
   Copyright (C) 2018-2021 by Marijn Haverbeke and others. See LICENSE. *)
module Stream = Mode.Stream
module Text = Mode.Text
module Regexp = Codemirror_regexp

module Vocabulary = struct
  let words text =
    text |> String.trim
    |> String.map (function '\n' -> ' ' | ch -> ch)
    |> String.split_on_char ' '

  let tags =
    words
      {|
a abbr address area article aside audio b base bdi bdo bgsound blockquote body br
button canvas caption cite code col colgroup data datalist dd del details dfn div
dl dt em embed fieldset figcaption figure footer form h1 h2 h3 h4 h5 h6 head
header hgroup hr html i iframe img input ins kbd keygen label legend li link main
map mark marquee menu menuitem meta meter nav nobr noframes noscript object ol
optgroup option output p param pre progress q rp rt ruby s samp script section
select small source span strong style sub summary sup table tbody td textarea
tfoot th thead time tr track u ul var video
|}

  let documents = words {|
domain regexp url-prefix url
|}

  let media_types =
    words
      {|
all aural braille handheld print projection screen tty tv embossed
|}

  let media_features =
    words
      {|
width min-width max-width height min-height max-height device-width
min-device-width max-device-width device-height min-device-height
max-device-height aspect-ratio min-aspect-ratio max-aspect-ratio
device-aspect-ratio min-device-aspect-ratio max-device-aspect-ratio color
min-color max-color color-index min-color-index max-color-index monochrome
min-monochrome max-monochrome resolution min-resolution max-resolution scan grid
dynamic-range video-dynamic-range
|}

  let properties =
    words
      {|
align-content align-items align-self alignment-adjust alignment-baseline
anchor-point animation animation-delay animation-direction animation-duration
animation-fill-mode animation-iteration-count animation-name animation-play-state
animation-timing-function appearance azimuth backface-visibility background
background-attachment background-clip background-color background-image
background-origin background-position background-repeat background-size
baseline-shift binding bleed bookmark-label bookmark-level bookmark-state
bookmark-target border border-bottom border-bottom-color border-bottom-left-radius
border-bottom-right-radius border-bottom-style border-bottom-width border-collapse
border-color border-image border-image-outset border-image-repeat
border-image-slice border-image-source border-image-width border-left
border-left-color border-left-style border-left-width border-radius border-right
border-right-color border-right-style border-right-width border-spacing
border-style border-top border-top-color border-top-left-radius
border-top-right-radius border-top-style border-top-width border-width bottom
box-decoration-break box-shadow box-sizing break-after break-before break-inside
caption-side clear clip color color-profile column-count column-fill column-gap
column-rule column-rule-color column-rule-style column-rule-width column-span
column-width columns content counter-increment counter-reset crop cue cue-after
cue-before cursor direction display dominant-baseline drop-initial-after-adjust
drop-initial-after-align drop-initial-before-adjust drop-initial-before-align
drop-initial-size drop-initial-value elevation empty-cells fit fit-position flex
flex-basis flex-direction flex-flow flex-grow flex-shrink flex-wrap float
float-offset flow-from flow-into font font-feature-settings font-family
font-kerning font-language-override font-size font-size-adjust font-stretch
font-style font-synthesis font-variant font-variant-alternates font-variant-caps
font-variant-east-asian font-variant-ligatures font-variant-numeric
font-variant-position font-weight grid grid-area grid-auto-columns grid-auto-flow
grid-auto-position grid-auto-rows grid-column grid-column-end grid-column-start
grid-row grid-row-end grid-row-start grid-template grid-template-areas
grid-template-columns grid-template-rows hanging-punctuation height hyphens icon
image-orientation image-rendering image-resolution inline-box-align
justify-content left letter-spacing line-break line-height line-stacking
line-stacking-ruby line-stacking-shift line-stacking-strategy list-style
list-style-image list-style-position list-style-type margin margin-bottom
margin-left margin-right margin-top marker-offset marks marquee-direction
marquee-loop marquee-play-count marquee-speed marquee-style max-height max-width
min-height min-width move-to nav-down nav-index nav-left nav-right nav-up
object-fit object-position opacity order orphans outline outline-color
outline-offset outline-style outline-width overflow overflow-style overflow-wrap
overflow-x overflow-y padding padding-bottom padding-left padding-right
padding-top page page-break-after page-break-before page-break-inside page-policy
pause pause-after pause-before perspective perspective-origin pitch pitch-range
play-during position presentation-level punctuation-trim quotes region-break-after
region-break-before region-break-inside region-fragment rendering-intent resize
rest rest-after rest-before richness right rotation rotation-point ruby-align
ruby-overhang ruby-position ruby-span shape-image-threshold shape-inside
shape-margin shape-outside size speak speak-as speak-header speak-numeral
speak-punctuation speech-rate stress string-set tab-size table-layout target
target-name target-new target-position text-align text-align-last text-decoration
text-decoration-color text-decoration-line text-decoration-skip
text-decoration-style text-emphasis text-emphasis-color text-emphasis-position
text-emphasis-style text-height text-indent text-justify text-outline
text-overflow text-shadow text-size-adjust text-space-collapse text-transform
text-underline-position text-wrap top transform transform-origin transform-style
transition transition-delay transition-duration transition-property
transition-timing-function unicode-bidi vertical-align visibility voice-balance
voice-duration voice-family voice-pitch voice-range voice-rate voice-stress
voice-volume volume white-space widows width will-change word-break word-spacing
word-wrap z-index clip-path clip-rule mask enable-background filter flood-color
flood-opacity lighting-color stop-color stop-opacity pointer-events
color-interpolation color-interpolation-filters color-rendering fill fill-opacity
fill-rule image-rendering marker marker-end marker-mid marker-start
shape-rendering stroke stroke-dasharray stroke-dashoffset stroke-linecap
stroke-linejoin stroke-miterlimit stroke-opacity stroke-width text-rendering
baseline-shift dominant-baseline glyph-orientation-horizontal
glyph-orientation-vertical text-anchor writing-mode font-smoothing
osx-font-smoothing
|}

  let nonstandard_properties =
    words
      {|
scrollbar-arrow-color scrollbar-base-color scrollbar-dark-shadow-color
scrollbar-face-color scrollbar-highlight-color scrollbar-shadow-color
scrollbar-3d-light-color scrollbar-track-color shape-inside
searchfield-cancel-button searchfield-decoration searchfield-results-button
searchfield-results-decoration zoom
|}

  let colors =
    words
      {|
aliceblue antiquewhite aqua aquamarine azure beige bisque black blanchedalmond
blue blueviolet brown burlywood cadetblue chartreuse chocolate coral
cornflowerblue cornsilk crimson cyan darkblue darkcyan darkgoldenrod darkgray
darkgreen darkkhaki darkmagenta darkolivegreen darkorange darkorchid darkred
darksalmon darkseagreen darkslateblue darkslategray darkturquoise darkviolet
deeppink deepskyblue dimgray dodgerblue firebrick floralwhite forestgreen fuchsia
gainsboro ghostwhite gold goldenrod gray grey green greenyellow honeydew hotpink
indianred indigo ivory khaki lavender lavenderblush lawngreen lemonchiffon
lightblue lightcoral lightcyan lightgoldenrodyellow lightgray lightgreen lightpink
lightsalmon lightseagreen lightskyblue lightslategray lightsteelblue lightyellow
lime limegreen linen magenta maroon mediumaquamarine mediumblue mediumorchid
mediumpurple mediumseagreen mediumslateblue mediumspringgreen mediumturquoise
mediumvioletred midnightblue mintcream mistyrose moccasin navajowhite navy oldlace
olive olivedrab orange orangered orchid palegoldenrod palegreen paleturquoise
palevioletred papayawhip peachpuff peru pink plum powderblue purple rebeccapurple
red rosybrown royalblue saddlebrown salmon sandybrown seagreen seashell sienna
silver skyblue slateblue slategray snow springgreen steelblue tan teal thistle
tomato turquoise violet wheat white whitesmoke yellow yellowgreen
|}

  let values =
    words
      {|
above absolute activeborder additive activecaption afar after-white-space ahead
alias all all-scroll alphabetic alternate always amharic amharic-abegede
antialiased appworkspace arabic-indic armenian asterisks attr auto avoid
avoid-column avoid-page avoid-region background backwards baseline below
bidi-override binary bengali blink block block-axis bold bolder border border-box
both bottom break break-all break-word bullets button buttonface buttonhighlight
buttonshadow buttontext calc cambodian capitalize caps-lock-indicator caption
captiontext caret cell center checkbox circle cjk-decimal cjk-earthly-branch
cjk-heavenly-stem cjk-ideographic clear clip close-quote col-resize collapse
column compact condensed conic-gradient contain content contents content-box
context-menu continuous copy counter counters cover crop cross crosshair
currentcolor cursive cyclic dashed decimal decimal-leading-zero default
default-button destination-atop destination-in destination-out destination-over
devanagari disc discard disclosure-closed disclosure-open document dot-dash
dot-dot-dash dotted double down e-resize ease ease-in ease-in-out ease-out element
ellipse ellipsis embed end ethiopic ethiopic-abegede ethiopic-abegede-am-et
ethiopic-abegede-gez ethiopic-abegede-ti-er ethiopic-abegede-ti-et
ethiopic-halehame-aa-er ethiopic-halehame-aa-et ethiopic-halehame-am-et
ethiopic-halehame-gez ethiopic-halehame-om-et ethiopic-halehame-sid-et
ethiopic-halehame-so-et ethiopic-halehame-ti-er ethiopic-halehame-ti-et
ethiopic-halehame-tig ethiopic-numeric ew-resize expanded extends extra-condensed
extra-expanded fantasy fast fill fixed flat flex footnotes forwards from
geometricPrecision georgian graytext groove gujarati gurmukhi hand hangul
hangul-consonant hebrew help hidden hide high higher highlight highlighttext
hiragana hiragana-iroha horizontal hsl hsla icon ignore inactiveborder
inactivecaption inactivecaptiontext infinite infobackground infotext inherit
initial inline inline-axis inline-block inline-flex inline-table inset inside
intrinsic invert italic japanese-formal japanese-informal justify kannada katakana
katakana-iroha keep-all khmer korean-hangul-formal korean-hanja-formal
korean-hanja-informal landscape lao large larger left level lighter line-through
linear linear-gradient lines list-item listbox listitem local logical loud lower
lower-alpha lower-armenian lower-greek lower-hexadecimal lower-latin
lower-norwegian lower-roman lowercase ltr malayalam match matrix matrix3d
media-play-button media-slider media-sliderthumb media-volume-slider
media-volume-sliderthumb medium menu menulist menulist-button menutext message-box
middle min-intrinsic mix mongolian monospace move multiple myanmar n-resize
narrower ne-resize nesw-resize no-close-quote no-drop no-open-quote no-repeat none
normal not-allowed nowrap ns-resize numbers numeric nw-resize nwse-resize oblique
octal open-quote optimizeLegibility optimizeSpeed oriya oromo outset outside
outside-shape overlay overline padding padding-box painted page paused persian
perspective plus-darker plus-lighter pointer polygon portrait pre pre-line
pre-wrap preserve-3d progress push-button radial-gradient radio read-only
read-write read-write-plaintext-only rectangle region relative repeat
repeating-linear-gradient repeating-radial-gradient repeating-conic-gradient
repeat-x repeat-y reset reverse rgb rgba ridge right rotate rotate3d rotateX
rotateY rotateZ round row-resize rtl run-in running s-resize sans-serif scale
scale3d scaleX scaleY scaleZ scroll scrollbar scroll-position se-resize
searchfield searchfield-cancel-button searchfield-decoration
searchfield-results-button searchfield-results-decoration semi-condensed
semi-expanded separate serif show sidama simp-chinese-formal simp-chinese-informal
single skew skewX skewY skip-white-space slide slider-horizontal slider-vertical
sliderthumb-horizontal sliderthumb-vertical slow small small-caps small-caption
smaller solid somali source-atop source-in source-out source-over space spell-out
square square-button standard start static status-bar stretch stroke sub
subpixel-antialiased super sw-resize symbolic symbols table table-caption
table-cell table-column table-column-group table-footer-group table-header-group
table-row table-row-group tamil telugu text text-bottom text-top textarea
textfield thai thick thin threeddarkshadow threedface threedhighlight
threedlightshadow threedshadow tibetan tigre tigrinya-er tigrinya-er-abegede
tigrinya-et tigrinya-et-abegede to top trad-chinese-formal trad-chinese-informal
translate translate3d translateX translateY translateZ transparent ultra-condensed
ultra-expanded underline up upper-alpha upper-armenian upper-greek
upper-hexadecimal upper-latin upper-norwegian upper-roman uppercase urdu url var
vertical vertical-text visible visibleFill visiblePainted visibleStroke visual
w-resize wait wave wider window windowframe windowtext words x-large x-small xor
xx-large xx-small bicubic optimizespeed grayscale row row-reverse wrap
wrap-reverse column-reverse flex-start flex-end space-between space-around unset
|}

  let font_properties =
    words
      {|
font-family src unicode-range font-variant font-feature-settings font-stretch
font-weight font-style
|}

  let operators =
    [
      "in";
      "and";
      "or";
      "not";
      "is not";
      "is a";
      "is";
      "isnt";
      "defined";
      "if unless";
    ]

  let blocks = words {|
for if else unless from to
|}

  let atoms =
    words {|
null true false href title type not-allowed readonly disabled
|}

  let definitions =
    words
      {|
@font-face @keyframes @media @viewport @page @host @supports @block @css
|}

  let autocomplete =
    List.concat
      [
        tags;
        documents;
        media_types;
        media_features;
        properties;
        nonstandard_properties;
        colors;
        values;
        font_properties;
        operators;
        blocks;
        atoms;
        definitions;
      ]
end

let table words =
  let set = Hashtbl.create (List.length words) in
  List.iter (fun word -> Hashtbl.replace set word ()) words;
  Hashtbl.mem set

(* Upstream uses [in] on ordinary objects for these sets. These two prototype
   names survive the lowercasing step, unlike e.g. [toString]. *)
let inherited = function "constructor" | "__proto__" -> true | _ -> false

let with_prototype words =
  let has = table words in
  fun word -> inherited word || has word

let is_tag = with_prototype Vocabulary.tags
let is_block = with_prototype Vocabulary.blocks

let is_property =
  with_prototype (Vocabulary.properties @ Vocabulary.font_properties)

let is_value = with_prototype (Vocabulary.values @ Vocabulary.atoms)
let is_color = with_prototype Vocabulary.colors
let is_document = table Vocabulary.documents
let is_media_type = table Vocabulary.media_types
let is_media_feature = table Vocabulary.media_features
let is_nonstandard = table Vocabulary.nonstandard_properties

let tag_variable = function
  | "a" | "b" | "i" | "s" | "col" | "em" -> true
  | _ -> false

let rx = Mode.regexp ~flags:"y"
let rxi = Mode.regexp ~flags:"iy"

(* Sticky expressions run on the shared line at the stream offset. These
   token rules use neither start-side boundaries nor lookbehind, so this is
   equivalent to anchoring them against a sliced suffix. *)
let context_word =
  rx
    {|(?:[\w-]+\s*=\s*$)|(?:\s*[\w-]+\s*=\s*[\w-])|\s*(?:[.#@$&[\d+{>~/]|::?)?\s*[\w-]*(?:[a-z0-9*-]|/\*)(?:\(|,)?|}

let head_word = rxi {|\s*[-_]*[a-z0-9]+[\w-]*|}
let hex_color = rxi {|[0-9a-f]{3}(?:[0-9a-f](?:[0-9a-f]{2}){0,2})?\b(?!-)|}
let hash = rxi {|[a-z][\w-]*|}
let vendor = rxi {|-(?:moz|ms|o|webkit)-|}
let number = rx {|-?[0-9]?\.?[0-9]|}
let important = rxi {|important|optional|}
let class_name = rxi {|\.[a-z][\w-]*|}
let call = rxi {|[a-z][\w-]*\(|}
let block_call = rxi {|[+-][a-z][\w-]*\(|}
let bem = rx {|[-_]+[a-z][\w-]*|}
let reference = rx {|[/&][-_:.#a-z]|}
let word = rxi {|\$?[-_]*[a-z0-9]+[\w-]*|}
let variable_access = rxi {|[.[][\w-'\x22\]]+|}
let operator = rx {|\s*(?:\.{2,3}|&&|\|\||\*\*|[?!=:]?=|[-+*/%<>]=?|\?:|~)|}
let document_end = rx {|\s*["')]|}
let interpolation_head = rxi {|\s*\$?[\w-]+|}
let pseudo_name = rx {|[a-z-]+|}
let selector_bracket = rx {|\s*[.#:[*&]|}
let placeholder = rx {|\s?\$[\w.\[\]'"-]+$|}
let star_suffix = rx {|\s*[,.#[:{]|}
let plain_assignment = rx {|-?[a-z][\w.\[\]'"-]*\s*=|}
let dollar_assignment = rx {|[$-]?[a-z][\w.\[\]'"-]*\s*=|}
let parens_head = rx {|\s*[(\)0-9]|}
let indented_word = rxi {|\s+[$-]?[a-z]|}
let interpolation_suffix = rx {|\s*[\w-]|}
let assignment_head = rxi {|\s*[\w.\[\]'"-]+\s*[?:+]?=|}
let percentage = rx {|[0-9]+%$|}
let indent_on_input = Mode.regexp {|^\s*\}$|}
let alternatives words = rx ("(?:" ^ String.concat "|" words ^ ")\\b")

(* The published runtime leaves these alternatives in source order.
   [url-prefix] precedes [url], and [is not] and [is a] precede [is]. *)
let document_name = alternatives Vocabulary.documents
let word_operator = alternatives Vocabulary.operators
let code ch = Char.code ch
let between lower upper unit = code lower <= unit && unit <= code upper

let ascii_word unit =
  between 'a' 'z' unit || between 'A' 'Z' unit || between '0' '9' unit
  || unit = code '_'

let from_ascii_range text start stop =
  String.init (stop - start) (fun index ->
      Char.chr (Text.get text (start + index)))

let ascii_text text =
  let length = Text.length text in
  let rec scan index =
    index = length || (Text.get text index < 128 && scan (index + 1))
  in
  if scan 0 then from_ascii_range text 0 length else ""

let whitespace = Stream.is_whitespace_code_unit

let rec skip_forward text stop predicate index =
  if index < stop && predicate (Text.get text index) then
    skip_forward text stop predicate (index + 1)
  else index

let rec skip_backward text predicate stop =
  if stop > 0 && predicate (Text.get text (stop - 1)) then
    skip_backward text predicate (stop - 1)
  else stop

let at text index =
  if index < 0 || index >= Text.length text then -1 else Text.get text index

let one_of unit chars =
  unit >= 0 && unit < 128 && String.contains chars (Char.chr unit)

let starts text index ascii =
  let length = String.length ascii in
  let rec loop n =
    n = length || (at text (index + n) = code ascii.[n] && loop (n + 1))
  in
  loop 0

let has_unit text unit =
  let rec find i =
    i < Text.length text && (Text.get text i = code unit || find (i + 1))
  in
  find 0

let contains_selector text =
  let rec find i =
    i < Text.length text
    && (one_of (Text.get text i) ".#:[*&>~+/" || find (i + 1))
  in
  find 0

let prepare text = lazy (Regexp.Utf16.of_code_units (Text.to_code_units text))

let matched input index re =
  fst (Regexp.exec ~last_index:index re (Lazy.force input))

let match_end input index re =
  match matched input index re with
  | None -> index
  | Some found -> (Regexp.span found).stop

let matches input index re = Option.is_some (matched input index re)

type first_word = {
  tag : bool;
  block : bool;
  property : bool;
  selector : bool;
  starts_selector : bool;
  starts_comment : bool;
  starts_brace : bool;
  starts_variable : bool;
  ends_comma : bool;
  ends_equals : bool;
}

let vendor_word text =
  let starts_prefix prefix =
    let rec loop index =
      index = String.length prefix
      ||
      let unit = at text index in
      let lower = if between 'A' 'Z' unit then unit + 32 else unit in
      lower = code prefix.[index] && loop (index + 1)
    in
    loop 0
  in
  at text 0 = code '-'
  && (starts_prefix "-moz-" || starts_prefix "-ms-" || starts_prefix "-o-"
    || starts_prefix "-webkit-")

let first_word text =
  let first = at text 0 in
  let last = at text (skip_backward text whitespace (Text.length text) - 1) in
  let lower = String.lowercase_ascii (ascii_text text) in
  {
    tag = is_tag lower;
    block = is_block lower;
    property = is_property lower || vendor_word text;
    selector = contains_selector text;
    starts_selector = one_of first ".#:[*&@+->~/";
    starts_comment = starts text 0 "/*";
    starts_brace = first = code '{';
    starts_variable =
      first = code '$'
      && (ascii_word (at text 1) || one_of (at text 1) "-.[]'\"");
    ends_comma = last = code ',';
    ends_equals = last = code '=';
  }

let empty_word = first_word Text.empty

let max_tag_length =
  List.fold_left
    (fun length tag -> max length (String.length tag))
    0
    ("constructor" :: "__proto__" :: Vocabulary.tags)

let attribute_tags source =
  let tags = Hashtbl.create 4 in
  let len = Text.length source in
  let tag_unit unit = ascii_word unit || unit = code '-' in
  let add start stop =
    let word = from_ascii_range source start stop in
    if is_tag (String.lowercase_ascii word) then Hashtbl.replace tags word ()
  in
  (* Upstream looks for either "[\\s*word" or "word\\s*]". Index these
     candidates once, preserving casing and allowing partial word matches. *)
  for index = 0 to len - 1 do
    let unit = Text.get source index in
    if unit = code '[' then
      let start = skip_forward source len whitespace (index + 1) in
      let stop =
        skip_forward source (min len (start + max_tag_length)) tag_unit start
      in
      for last = start + 1 to stop do
        add start last
      done
    else if unit = code ']' then
      let stop = skip_backward source whitespace index in
      let start = ref stop in
      while
        !start > max 0 (stop - max_tag_length)
        && tag_unit (Text.get source (!start - 1))
      do
        decr start;
        add !start stop
      done
  done;
  tags

type line = {
  source : Text.t;
  input : Regexp.Utf16.t Lazy.t;
  leading : int Lazy.t;
  trailing : int Lazy.t;
  head : string Lazy.t;
  line_word : first_word Lazy.t;
  attributes : (string, unit) Hashtbl.t Lazy.t;
  has_equals : bool Lazy.t;
  bracket_selector : bool Lazy.t;
  placeholder_selector : bool Lazy.t;
  starts_call : bool Lazy.t;
  plain_variable_assignment : bool Lazy.t;
  paren_statement : bool Lazy.t;
}

let line source =
  let input = prepare source in
  let leading = lazy (skip_forward source (Text.length source) whitespace 0) in
  let first_match re =
    let stop = match_end input 0 re in
    let start = Lazy.force leading in
    if stop <= start then Text.empty else Text.sub source start (stop - start)
  in
  {
    source;
    input;
    leading;
    trailing = lazy (skip_backward source whitespace (Text.length source));
    head = lazy (String.lowercase_ascii (ascii_text (first_match head_word)));
    line_word = lazy (first_word (first_match context_word));
    attributes = lazy (attribute_tags source);
    has_equals = lazy (has_unit source '=');
    bracket_selector = lazy (matches input 0 selector_bracket);
    placeholder_selector = lazy (matches input 0 placeholder);
    starts_call = lazy (matches input 0 call);
    plain_variable_assignment = lazy (matches input 0 plain_assignment);
    paren_statement =
      lazy
        (matches input 0 dollar_assignment
        || matches input 0 parens_head
        || matches input 0 indented_word);
  }

let consume stream line re =
  let start = Stream.pos stream in
  let stop = match_end line.input start re in
  if stop = start then false
  else (
    Stream.set_pos stream stop;
    true)

let look stream line re = matches line.input (Stream.pos stream) re
let end_of_line stream line = Stream.pos stream >= Lazy.force line.trailing

let start_of_line stream line =
  let length = Text.length line.source in
  let start = max 0 (min length (Stream.start stream)) in
  let stop = max start (min length (Stream.pos stream)) in
  let leading = Lazy.force line.leading in
  if Stream.sol stream || start = leading then true
  else
    let token_head = skip_forward line.source stop whitespace start in
    let candidate = leading - (token_head - start) in
    if token_head = stop then stop - start <= leading
    else
      let rec equal offset =
        offset = stop - start
        || at line.source (candidate + offset)
           = Text.get line.source (start + offset)
           && equal (offset + 1)
      in
      candidate >= 0 && equal 0

type context_kind =
  | Block
  | Parens
  | Vendor_prefixes
  | Pseudo
  | At_block
  | At_block_parens
  | Keyframes
  | Interpolation
  | Extend
  | Variable_name

type context = {
  kind : context_kind;
  parent : context option;
  mutable indent : int;
  mutable line_indent : int;
  mutable first_word : first_word;
}

type tokenizer = Base | Comment_body | Quoted of char | Document_open

type state = {
  mutable tokenizer : tokenizer;
  mutable context : context;
  mutable cached_line : line option;
}

type token_kind =
  | Comment
  | String_token
  | Word
  | Variable
  | Number
  | Hash
  | Qualifier
  | Reference
  | Mixin
  | Block_mixin
  | Vendor_prefix
  | Word_operator
  | Directive
  | Symbol of char
  | Other

let new_context kind indent parent =
  { kind; parent; indent; line_indent = 0; first_word = empty_word }

let start_state _ =
  { tokenizer = Base; context = new_context Block 0 None; cached_line = None }

(* The default upstream copy shares nested contexts. The line cache is
   derived from the next stream and has no part in that observable state. *)
let copy_state state = { state with cached_line = None }

let push ?extra state stream kind style =
  let extra =
    match extra with Some extra -> extra | None -> Stream.indent_unit stream
  in
  state.context <-
    new_context kind (Stream.indentation stream + extra) (Some state.context);
  style

let pop ?(carry_indent = false) state stream style =
  let context = state.context in
  let parent =
    match context.parent with Some parent -> parent | None -> assert false
  in
  state.context <- parent;
  if carry_indent then
    parent.indent <- context.indent - Stream.indent_unit stream;
  style

let cached_line stream state =
  let source = Stream.string stream in
  match state.cached_line with
  | Some cached when cached.source == source -> cached
  | _ ->
      let cached = line source in
      state.cached_line <- Some cached;
      cached

let peek stream line = at line.source (Stream.pos stream)
let advance stream = Stream.set_pos stream (Stream.pos stream + 1)

let consume_literal stream line literal =
  let pos = Stream.pos stream in
  if starts line.source pos literal then (
    Stream.set_pos stream (pos + String.length literal);
    true)
  else false

let take_while stream line predicate =
  Stream.set_pos stream
    (skip_forward line.source (Text.length line.source) predicate
       (Stream.pos stream))

let current_ascii stream = ascii_text (Stream.current stream)
let lowercase_current stream = String.lowercase_ascii (current_ascii stream)

let token_comment stream line state =
  let rec loop star =
    if not (Stream.eol stream) then (
      let ch = peek stream line in
      advance stream;
      if star && ch = code '/' then state.tokenizer <- Base
      else loop (ch = code '*'))
  in
  loop false;
  (Some "comment", Comment)

let token_string quote stream line state =
  let rec loop escaped =
    if Stream.eol stream then (
      if (not escaped) && quote <> ')' then state.tokenizer <- Base)
    else
      let ch = peek stream line in
      advance stream;
      if ch = code quote && not escaped then (
        if quote = ')' then Stream.back_up stream 1;
        state.tokenizer <- Base)
      else loop ((not escaped) && ch = code '\\')
  in
  loop false;
  (Some "string", String_token)

let token_document stream line state =
  if not (Stream.eol stream) then advance stream;
  state.tokenizer <-
    (if look stream line document_end then Base else Quoted ')');
  (None, Symbol '(')

let token_base stream line state =
  state.context.first_word <- Lazy.force line.line_word;
  state.context.line_indent <- Stream.indentation stream;
  let ch = peek stream line in
  let after_hash () =
    if consume stream line vendor then (Some "meta", Vendor_prefix)
    else if consume stream line number then (
      take_while stream line (fun unit ->
          between 'a' 'z' unit || between 'A' 'Z' unit || unit = code '%');
      (Some "number", Number))
    else if ch = code '!' then (
      advance stream;
      ( Some (if consume stream line important then "keyword" else "operator"),
        Other ))
    else if ch = code '.' && consume stream line class_name then
      (Some "qualifier", Qualifier)
    else if consume stream line document_name then (
      if peek stream line = code '(' then state.tokenizer <- Document_open;
      (Some "property", Word))
    else if consume stream line call then (
      Stream.back_up stream 1;
      (Some "keyword", Mixin))
    else if consume stream line block_call then (
      Stream.back_up stream 1;
      (Some "keyword", Block_mixin))
    else if
      at line.source (Lazy.force line.leading) = code '&'
      && consume stream line bem
    then (Some "qualifier", Qualifier)
    else if consume stream line reference then (
      Stream.back_up stream 1;
      (Some "variableName.special", Reference))
    else if
      peek stream line = code '&'
      && Stream.pos stream + 1 >= Lazy.force line.trailing
    then (
      Stream.skip_to_end stream;
      (Some "variableName.special", Reference))
    else if consume stream line word_operator then
      (Some "operator", Word_operator)
    else if consume stream line word then
      if
        look stream line variable_access
        && not (is_tag (lowercase_current stream))
      then (
        ignore (consume_literal stream line ".");
        (Some "variable", Variable))
      else (Some "variable", Word)
    else if consume stream line operator then
      let kind =
        if Stream.pos stream = Stream.start stream + 1 && one_of ch "=*" then
          Symbol (Char.chr ch)
        else Other
      in
      (Some "operator", kind)
    else (
      if not (Stream.eol stream) then advance stream;
      (None, if one_of ch ":;,{}[]()" then Symbol (Char.chr ch) else Other))
  in
  if consume_literal stream line "//" then (
    Stream.skip_to_end stream;
    (Some "comment", Comment))
  else if consume_literal stream line "/*" then (
    state.tokenizer <- Comment_body;
    token_comment stream line state)
  else if one_of ch "\"'" then (
    advance stream;
    let quote = Char.chr ch in
    state.tokenizer <- Quoted quote;
    token_string quote stream line state)
  else if ch = code '@' then (
    advance stream;
    take_while stream line (fun unit -> ascii_word unit || one_of unit "\\-");
    (Some "def", Directive))
  else if ch = code '#' then (
    advance stream;
    if consume stream line hex_color then (Some "atom", Other)
    else if consume stream line hash then (Some "builtin", Hash)
    else after_hash ())
  else after_hash ()

type word_style = Tag | Property | Block_keyword | Styled of string

let word_style word =
  let lower = String.lowercase_ascii word in
  if is_tag lower then Tag
  else if is_block lower then Block_keyword
  else if is_property lower then Property
  else if is_value lower then Styled "atom"
  else if lower = "return" || is_color lower then Styled "keyword"
  else if String.length word <> 0 && between 'A' 'Z' (code word.[0]) then
    Styled "string"
  else Styled "variable"

let word_token = function
  | Tag -> Some "tag"
  | Property -> Some "property"
  | Block_keyword -> Some "block-keyword"
  | Styled style -> Some style

let starts_with word prefix = String.starts_with ~prefix word

let block_directive word =
  List.exists (starts_with word)
    [ "@font-face"; "@media"; "@supports"; "@-moz-document"; "@document" ]

let keyframes_directive = function
  | "@keyframes" | "@-moz-keyframes" | "@-ms-keyframes" | "@-o-keyframes"
  | "@-webkit-keyframes" ->
      true
  | _ -> false

let import_directive word =
  List.exists (starts_with word) [ "@import"; "@require"; "@charset" ]

let lookup_property word =
  String.length word > 1
  && is_property
       (String.lowercase_ascii (String.sub word 1 (String.length word - 1)))

let type_is_block kind stream line =
  kind = Block_mixin
  || (kind = Symbol '{' || kind = Symbol ']' || kind = Hash || kind = Qualifier)
     && end_of_line stream line

let type_is_interpolation kind stream line =
  kind = Symbol '{' && look stream line interpolation_head

let type_is_pseudo kind stream line =
  kind = Symbol ':' && look stream line pseudo_name

let selector_prefix line =
  at line.source (Lazy.force line.leading) = code '.'
  || one_of (at line.source 0) "#&[/>*"

let tags_as_values = Mode.regexp "embed|menu|pre|progress|sub|table"

let rec apply_context style kind stream line state =
  match state.context.kind with
  | Block -> apply_block style kind stream line state
  | Parens -> apply_parens style kind stream line state
  | Vendor_prefixes ->
      if kind = Word then push ~extra:0 state stream Block (Some "property")
      else pop state stream style
  | Pseudo ->
      if is_property (Lazy.force line.head) then
        pop_and_pass style kind stream line state
      else (
        ignore (consume stream line pseudo_name);
        let style = Some "variableName.special" in
        if end_of_line stream line then push state stream Block style
        else pop state stream style)
  | At_block -> apply_at_block style kind stream line state
  | At_block_parens -> (
      match kind with
      | Symbol ('{' | '}') -> style
      | Symbol ')' ->
          push state stream
            (if end_of_line stream line then Block else At_block)
            style
      | Word -> (
          let word = lowercase_current stream in
          if starts_with word "max" || starts_with word "min" then
            Some "property"
          else
            match word_style word with
            | Tag -> Some (if tag_variable word then "variable" else "atom")
            | classification -> word_token classification)
      | _ -> apply_at_block style kind stream line state)
  | Keyframes -> apply_keyframes style kind stream line state
  | Interpolation -> apply_interpolation style kind stream line state
  | Extend -> (
      match kind with
      | Symbol ('[' | '=') -> style
      | Word -> word_token (word_style (current_ascii stream))
      | _ -> pop state stream style)
  | Variable_name ->
      let current = Stream.current stream in
      let first = at current 0 in
      if
        kind = String_token || kind = Symbol '[' || kind = Symbol ']'
        || one_of first ".$"
      then
        if
          first = code '.'
          && (ascii_word (at current 1) || at current 1 = code '-')
        then Some "variable"
        else style
      else pop_and_pass style kind stream line state

and pop_and_pass style kind stream line state =
  ignore (pop state stream style);
  apply_context style kind stream line state

and apply_block style kind stream line state =
  if
    (kind = Comment && start_of_line stream line)
    || (kind = Symbol ',' && end_of_line stream line)
    || kind = Mixin
  then push ~extra:0 state stream Block style
  else if type_is_interpolation kind stream line then
    push state stream Interpolation style
  else if
    kind = Symbol ']' && end_of_line stream line
    && not (Lazy.force line.bracket_selector || is_tag (Lazy.force line.head))
  then push ~extra:0 state stream Block style
  else if type_is_block kind stream line then push state stream Block style
  else
    match kind with
    | Symbol '}' when end_of_line stream line ->
        push ~extra:0 state stream Block style
    | Variable ->
        if
          Lazy.force line.placeholder_selector
          || is_block (Lazy.force line.head)
        then push state stream Variable_name style
        else push ~extra:0 state stream Variable_name style
    | Symbol '=' ->
        if not (end_of_line stream line || is_block (Lazy.force line.head)) then
          push ~extra:0 state stream Block style
        else push state stream Block style
    | Symbol '*' when end_of_line stream line || look stream line star_suffix ->
        push state stream Block (Some "tag")
    | Symbol ':' when type_is_pseudo kind stream line ->
        push state stream Pseudo style
    | Directive ->
        let word = current_ascii stream in
        if block_directive word then
          push state stream
            (if end_of_line stream line then Block else At_block)
            style
        else if keyframes_directive word then push state stream Keyframes style
        else if starts_with word "@extend" then
          push ~extra:0 state stream Extend style
        else if Stream.indentation stream > 0 && lookup_property word then
          Some "variable"
        else if import_directive word then
          push ~extra:0 state stream Block style
        else push state stream Block style
    | Reference when end_of_line stream line -> push state stream Block style
    | Symbol '(' -> push state stream Parens style
    | Vendor_prefix -> push state stream Vendor_prefixes style
    | Word ->
        let word = current_ascii stream in
        let classification = word_style word in
        let style = word_token classification in
        begin match classification with
        | Property ->
            if start_of_line stream line then
              push ~extra:0 state stream Block style
            else Some "atom"
        | Tag ->
            let lower = String.lowercase_ascii word in
            if
              is_property (Lazy.force line.head)
              && Mode.test tags_as_values (Stream.current stream)
              || Hashtbl.mem (Lazy.force line.attributes) word
            then Some "atom"
            else if
              tag_variable lower
              &&
              if start_of_line stream line then Lazy.force line.has_equals
              else not (selector_prefix line || is_tag (Lazy.force line.head))
            then
              if is_block (Lazy.force line.head) then Some "variable"
              else push ~extra:0 state stream Block (Some "variable")
            else if end_of_line stream line then push state stream Block style
            else style
        | Block_keyword ->
            (* The published call to [current] ignores its regexp argument.
               Thus this postfix test is true for every nonempty block word. *)
            if start_of_line stream line then
              push state stream Block (Some "keyword")
            else Some "keyword"
        | Styled _ when word = "return" ->
            push ~extra:0 state stream Block style
        | Styled "variable" when Lazy.force line.placeholder_selector ->
            push state stream Block style
        | Styled _ -> style
        end
    | _ -> style

and apply_parens style kind stream line state =
  match kind with
  | Symbol '(' -> push state stream Parens style
  | Symbol ')' -> (
      match state.context.parent with
      | Some { kind = Parens; _ } -> pop state stream style
      | _ ->
          let head = Lazy.force line.head in
          if
            (Lazy.force line.starts_call && end_of_line stream line)
            || is_block head
            || ((not (Lazy.force line.plain_variable_assignment)) && is_tag head)
          then push state stream Block style
          else if Lazy.force line.paren_statement then
            push ~extra:0 state stream Block style
          else if end_of_line stream line then push state stream Block style
          else push ~extra:0 state stream Block style)
  | Directive when lookup_property (current_ascii stream) -> Some "variable"
  | Word ->
      let word = current_ascii stream in
      begin match word_style word with
      | Tag when tag_variable (String.lowercase_ascii word) -> Some "variable"
      | Property -> Some "atom"
      | _ when word = "to" -> Some "atom"
      | classification -> word_token classification
      end
  | Variable -> push state stream Variable_name style
  | Symbol ':' when type_is_pseudo kind stream line ->
      push state stream Pseudo style
  | _ -> style

and apply_at_block style kind stream line state =
  if kind = Symbol '(' then push state stream At_block_parens style
  else if type_is_block kind stream line then push state stream Block style
  else if type_is_interpolation kind stream line then
    push state stream Interpolation style
  else
    match kind with
    | Word ->
        let word = current_ascii stream in
        let lower = String.lowercase_ascii word in
        let classification =
          match lower with
          | "only" | "not" | "and" | "or" -> Styled "keyword"
          | _ when is_document lower -> Tag
          | _ when is_media_type lower -> Styled "attribute"
          | _ when is_media_feature lower -> Property
          | _ when is_nonstandard lower -> Styled "string.special"
          | _ -> word_style word
        in
        let style = word_token classification in
        if classification = Tag && end_of_line stream line then
          push state stream Block style
        else style
    | Word_operator -> (
        match current_ascii stream with
        | "not" | "and" | "or" -> Some "keyword"
        | _ -> style)
    | _ -> style

and apply_keyframes style kind stream line state =
  if
    Stream.indentation stream = 0
    && ((kind = Symbol '}' && start_of_line stream line)
       || kind = Symbol ']' || kind = Hash || kind = Qualifier
       || is_tag (lowercase_current stream))
  then pop_and_pass style kind stream line state
  else
    match kind with
    | Symbol '{' -> push state stream Keyframes style
    | Symbol '}' ->
        if start_of_line stream line then
          pop ~carry_indent:true state stream style
        else push state stream Keyframes style
    | Number when matches (prepare (Stream.current stream)) 0 percentage ->
        push state stream Keyframes style
    | Word ->
        let classification = word_style (current_ascii stream) in
        if classification = Block_keyword then
          push state stream Keyframes (Some "keyword")
        else word_token classification
    | Directive when block_directive (current_ascii stream) ->
        push state stream
          (if end_of_line stream line then Block else At_block)
          style
    | Mixin -> push ~extra:0 state stream Block style
    | _ -> style

and apply_interpolation style kind stream line state =
  match kind with
  | Symbol '{' ->
      ignore (pop state stream style);
      push state stream Block style
  | Symbol '}' ->
      let first = at line.source (Lazy.force line.leading) in
      if
        one_of first ".#:[*&>~+/"
        || (between 'a' 'z' first || between 'A' 'Z' first)
           && is_tag (Lazy.force line.head)
      then push state stream Block style
      else if
        (at line.source 0 <> code '{' && first <> code '&')
        || look stream line interpolation_suffix
      then push ~extra:0 state stream Block style
      else push state stream Block style
  | Variable -> push ~extra:0 state stream Variable_name style
  | Word ->
      let classification = word_style (current_ascii stream) in
      if classification = Tag then Some "atom" else word_token classification
  | _ -> style

let token stream state =
  if state.tokenizer = Base && Stream.eat_space stream then None
  else
    let line = cached_line stream state in
    let style, kind =
      match state.tokenizer with
      | Base -> token_base stream line state
      | Comment_body -> token_comment stream line state
      | Quoted quote -> token_string quote stream line state
      | Document_open -> token_document stream line state
    in
    apply_context style kind stream line state

let indent state text_after ~unit_width =
  let cx = state.context in
  let ch = at text_after 0 in
  let result =
    match (cx.parent, cx.kind) with
    | Some _, (Block | At_block | Keyframes) when ch = code '}' ->
        cx.indent - unit_width
    | Some _, (Parens | At_block_parens) when ch = code ')' ->
        cx.indent - unit_width
    | _ when ch = code '}' -> cx.indent
    | parent, _ ->
        let previous, previous_indent =
          match parent with
          | Some parent -> (parent.first_word, parent.line_indent)
          | None -> (empty_word, cx.line_indent)
        in
        let line_indent = cx.line_indent in
        let input = prepare text_after in
        let leading =
          skip_forward text_after (Text.length text_after) whitespace 0
        in
        let head =
          lazy
            (let stop = match_end input 0 head_word in
             if stop <= leading then ""
             else
               String.lowercase_ascii (from_ascii_range text_after leading stop))
        in
        if
          (one_of ch "@$" || ch = code '{')
          || between '0' '9' ch
          || starts text_after leading "//"
          || starts text_after leading "/*"
          || previous.starts_comment
          || matches input 0 assignment_head
          || matches input 0 block_call || matches input 0 call
          || starts text_after 0 "return"
          || is_block (Lazy.force head)
        then line_indent
        else if one_of ch ".#:[*&>~+/" || is_tag (Lazy.force head) then
          if previous.ends_comma then previous_indent
          else if previous.selector || previous.tag then
            if line_indent <= previous_indent then previous_indent
            else previous_indent + unit_width
          else line_indent
        else if
          (is_property (Lazy.force head) || matches input leading vendor)
          && at text_after
               (skip_backward text_after whitespace (Text.length text_after) - 1)
             <> code ','
        then
          if previous.block then
            if line_indent <= previous_indent then previous_indent
            else previous_indent + unit_width
          else if previous.starts_brace then
            if line_indent <= previous_indent then line_indent
            else previous_indent + unit_width
          else if previous.property then min previous_indent line_indent
          else if
            previous.starts_selector || previous.ends_equals || previous.tag
            || previous.starts_variable
          then previous_indent + unit_width
          else line_indent
        else cx.indent
  in
  Some result

let stylus =
  Mode.Parser.create ~name:"stylus" ~start_state ~copy_state ~indent
    ~language_data:
      (Mode.data ~line:"//" ~block:("/*", "*/")
         ~indent_on_input:(Mode.test indent_on_input)
         ~autocomplete:Vocabulary.autocomplete [])
    token
