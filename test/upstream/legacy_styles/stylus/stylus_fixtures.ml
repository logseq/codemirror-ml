(* Callback traces from @codemirror/legacy-modes 6.5.5 and streamparser 6.0.0. *)
type source = Utf8 of string | Units of int array

let indent_queries =
  [
    ("", 2);
    ("}", 2);
    (")", 2);
    ("{", 2);
    ("returnValue", 2);
    ("for i", 2);
    ("@font", 2);
    ("$var", 2);
    ("2px", 2);
    ("// hey", 2);
    ("   /* hey", 2);
    ("foo[4] ?= x", 2);
    ("+mixin(x)", 2);
    (".s", 2);
    ("div", 2);
    ("color", 2);
    ("  color", 2);
    ("-webkit-transform", 2);
    ("color,", 2);
    ("}", 7);
    ("z", 7);
    ("  -webkit-transform", 7);
  ]

let indent_on_input =
  [
    ("}", true);
    ("  }", true);
    ("\t}", true);
    ("  }", true);
    (" } ", false);
    ("return}", false);
    ("{", false);
    ("", false);
    ("}\n", false);
    ("}", false);
  ]

let autocomplete =
  {|
a|abbr|address|area|article|aside|audio|b|base|bdi|bdo|bgsound|blockquote|body|br
button|canvas|caption|cite|code|col|colgroup|data|datalist|dd|del|details|dfn|div
dl|dt|em|embed|fieldset|figcaption|figure|footer|form|h1|h2|h3|h4|h5|h6|head|header
hgroup|hr|html|i|iframe|img|input|ins|kbd|keygen|label|legend|li|link|main|map|mark
marquee|menu|menuitem|meta|meter|nav|nobr|noframes|noscript|object|ol|optgroup
option|output|p|param|pre|progress|q|rp|rt|ruby|s|samp|script|section|select|small
source|span|strong|style|sub|summary|sup|table|tbody|td|textarea|tfoot|th|thead
time|tr|track|u|ul|var|video|domain|regexp|url-prefix|url|all|aural|braille
handheld|print|projection|screen|tty|tv|embossed|width|min-width|max-width|height
min-height|max-height|device-width|min-device-width|max-device-width|device-height
min-device-height|max-device-height|aspect-ratio|min-aspect-ratio|max-aspect-ratio
device-aspect-ratio|min-device-aspect-ratio|max-device-aspect-ratio|color|min-color
max-color|color-index|min-color-index|max-color-index|monochrome|min-monochrome
max-monochrome|resolution|min-resolution|max-resolution|scan|grid|dynamic-range
video-dynamic-range|align-content|align-items|align-self|alignment-adjust
alignment-baseline|anchor-point|animation|animation-delay|animation-direction
animation-duration|animation-fill-mode|animation-iteration-count|animation-name
animation-play-state|animation-timing-function|appearance|azimuth
backface-visibility|background|background-attachment|background-clip
background-color|background-image|background-origin|background-position
background-repeat|background-size|baseline-shift|binding|bleed|bookmark-label
bookmark-level|bookmark-state|bookmark-target|border|border-bottom
border-bottom-color|border-bottom-left-radius|border-bottom-right-radius
border-bottom-style|border-bottom-width|border-collapse|border-color|border-image
border-image-outset|border-image-repeat|border-image-slice|border-image-source
border-image-width|border-left|border-left-color|border-left-style
border-left-width|border-radius|border-right|border-right-color|border-right-style
border-right-width|border-spacing|border-style|border-top|border-top-color
border-top-left-radius|border-top-right-radius|border-top-style|border-top-width
border-width|bottom|box-decoration-break|box-shadow|box-sizing|break-after
break-before|break-inside|caption-side|clear|clip|color|color-profile|column-count
column-fill|column-gap|column-rule|column-rule-color|column-rule-style
column-rule-width|column-span|column-width|columns|content|counter-increment
counter-reset|crop|cue|cue-after|cue-before|cursor|direction|display
dominant-baseline|drop-initial-after-adjust|drop-initial-after-align
drop-initial-before-adjust|drop-initial-before-align|drop-initial-size
drop-initial-value|elevation|empty-cells|fit|fit-position|flex|flex-basis
flex-direction|flex-flow|flex-grow|flex-shrink|flex-wrap|float|float-offset
flow-from|flow-into|font|font-feature-settings|font-family|font-kerning
font-language-override|font-size|font-size-adjust|font-stretch|font-style
font-synthesis|font-variant|font-variant-alternates|font-variant-caps
font-variant-east-asian|font-variant-ligatures|font-variant-numeric
font-variant-position|font-weight|grid|grid-area|grid-auto-columns|grid-auto-flow
grid-auto-position|grid-auto-rows|grid-column|grid-column-end|grid-column-start
grid-row|grid-row-end|grid-row-start|grid-template|grid-template-areas
grid-template-columns|grid-template-rows|hanging-punctuation|height|hyphens|icon
image-orientation|image-rendering|image-resolution|inline-box-align|justify-content
left|letter-spacing|line-break|line-height|line-stacking|line-stacking-ruby
line-stacking-shift|line-stacking-strategy|list-style|list-style-image
list-style-position|list-style-type|margin|margin-bottom|margin-left|margin-right
margin-top|marker-offset|marks|marquee-direction|marquee-loop|marquee-play-count
marquee-speed|marquee-style|max-height|max-width|min-height|min-width|move-to
nav-down|nav-index|nav-left|nav-right|nav-up|object-fit|object-position|opacity
order|orphans|outline|outline-color|outline-offset|outline-style|outline-width
overflow|overflow-style|overflow-wrap|overflow-x|overflow-y|padding|padding-bottom
padding-left|padding-right|padding-top|page|page-break-after|page-break-before
page-break-inside|page-policy|pause|pause-after|pause-before|perspective
perspective-origin|pitch|pitch-range|play-during|position|presentation-level
punctuation-trim|quotes|region-break-after|region-break-before|region-break-inside
region-fragment|rendering-intent|resize|rest|rest-after|rest-before|richness|right
rotation|rotation-point|ruby-align|ruby-overhang|ruby-position|ruby-span
shape-image-threshold|shape-inside|shape-margin|shape-outside|size|speak|speak-as
speak-header|speak-numeral|speak-punctuation|speech-rate|stress|string-set|tab-size
table-layout|target|target-name|target-new|target-position|text-align
text-align-last|text-decoration|text-decoration-color|text-decoration-line
text-decoration-skip|text-decoration-style|text-emphasis|text-emphasis-color
text-emphasis-position|text-emphasis-style|text-height|text-indent|text-justify
text-outline|text-overflow|text-shadow|text-size-adjust|text-space-collapse
text-transform|text-underline-position|text-wrap|top|transform|transform-origin
transform-style|transition|transition-delay|transition-duration|transition-property
transition-timing-function|unicode-bidi|vertical-align|visibility|voice-balance
voice-duration|voice-family|voice-pitch|voice-range|voice-rate|voice-stress
voice-volume|volume|white-space|widows|width|will-change|word-break|word-spacing
word-wrap|z-index|clip-path|clip-rule|mask|enable-background|filter|flood-color
flood-opacity|lighting-color|stop-color|stop-opacity|pointer-events
color-interpolation|color-interpolation-filters|color-rendering|fill|fill-opacity
fill-rule|image-rendering|marker|marker-end|marker-mid|marker-start|shape-rendering
stroke|stroke-dasharray|stroke-dashoffset|stroke-linecap|stroke-linejoin
stroke-miterlimit|stroke-opacity|stroke-width|text-rendering|baseline-shift
dominant-baseline|glyph-orientation-horizontal|glyph-orientation-vertical
text-anchor|writing-mode|font-smoothing|osx-font-smoothing|scrollbar-arrow-color
scrollbar-base-color|scrollbar-dark-shadow-color|scrollbar-face-color
scrollbar-highlight-color|scrollbar-shadow-color|scrollbar-3d-light-color
scrollbar-track-color|shape-inside|searchfield-cancel-button|searchfield-decoration
searchfield-results-button|searchfield-results-decoration|zoom|aliceblue
antiquewhite|aqua|aquamarine|azure|beige|bisque|black|blanchedalmond|blue
blueviolet|brown|burlywood|cadetblue|chartreuse|chocolate|coral|cornflowerblue
cornsilk|crimson|cyan|darkblue|darkcyan|darkgoldenrod|darkgray|darkgreen|darkkhaki
darkmagenta|darkolivegreen|darkorange|darkorchid|darkred|darksalmon|darkseagreen
darkslateblue|darkslategray|darkturquoise|darkviolet|deeppink|deepskyblue|dimgray
dodgerblue|firebrick|floralwhite|forestgreen|fuchsia|gainsboro|ghostwhite|gold
goldenrod|gray|grey|green|greenyellow|honeydew|hotpink|indianred|indigo|ivory|khaki
lavender|lavenderblush|lawngreen|lemonchiffon|lightblue|lightcoral|lightcyan
lightgoldenrodyellow|lightgray|lightgreen|lightpink|lightsalmon|lightseagreen
lightskyblue|lightslategray|lightsteelblue|lightyellow|lime|limegreen|linen|magenta
maroon|mediumaquamarine|mediumblue|mediumorchid|mediumpurple|mediumseagreen
mediumslateblue|mediumspringgreen|mediumturquoise|mediumvioletred|midnightblue
mintcream|mistyrose|moccasin|navajowhite|navy|oldlace|olive|olivedrab|orange
orangered|orchid|palegoldenrod|palegreen|paleturquoise|palevioletred|papayawhip
peachpuff|peru|pink|plum|powderblue|purple|rebeccapurple|red|rosybrown|royalblue
saddlebrown|salmon|sandybrown|seagreen|seashell|sienna|silver|skyblue|slateblue
slategray|snow|springgreen|steelblue|tan|teal|thistle|tomato|turquoise|violet|wheat
white|whitesmoke|yellow|yellowgreen|above|absolute|activeborder|additive
activecaption|afar|after-white-space|ahead|alias|all|all-scroll|alphabetic
alternate|always|amharic|amharic-abegede|antialiased|appworkspace|arabic-indic
armenian|asterisks|attr|auto|avoid|avoid-column|avoid-page|avoid-region|background
backwards|baseline|below|bidi-override|binary|bengali|blink|block|block-axis|bold
bolder|border|border-box|both|bottom|break|break-all|break-word|bullets|button
buttonface|buttonhighlight|buttonshadow|buttontext|calc|cambodian|capitalize
caps-lock-indicator|caption|captiontext|caret|cell|center|checkbox|circle
cjk-decimal|cjk-earthly-branch|cjk-heavenly-stem|cjk-ideographic|clear|clip
close-quote|col-resize|collapse|column|compact|condensed|conic-gradient|contain
content|contents|content-box|context-menu|continuous|copy|counter|counters|cover
crop|cross|crosshair|currentcolor|cursive|cyclic|dashed|decimal
decimal-leading-zero|default|default-button|destination-atop|destination-in
destination-out|destination-over|devanagari|disc|discard|disclosure-closed
disclosure-open|document|dot-dash|dot-dot-dash|dotted|double|down|e-resize|ease
ease-in|ease-in-out|ease-out|element|ellipse|ellipsis|embed|end|ethiopic
ethiopic-abegede|ethiopic-abegede-am-et|ethiopic-abegede-gez|ethiopic-abegede-ti-er
ethiopic-abegede-ti-et|ethiopic-halehame-aa-er|ethiopic-halehame-aa-et
ethiopic-halehame-am-et|ethiopic-halehame-gez|ethiopic-halehame-om-et
ethiopic-halehame-sid-et|ethiopic-halehame-so-et|ethiopic-halehame-ti-er
ethiopic-halehame-ti-et|ethiopic-halehame-tig|ethiopic-numeric|ew-resize|expanded
extends|extra-condensed|extra-expanded|fantasy|fast|fill|fixed|flat|flex|footnotes
forwards|from|geometricPrecision|georgian|graytext|groove|gujarati|gurmukhi|hand
hangul|hangul-consonant|hebrew|help|hidden|hide|high|higher|highlight|highlighttext
hiragana|hiragana-iroha|horizontal|hsl|hsla|icon|ignore|inactiveborder
inactivecaption|inactivecaptiontext|infinite|infobackground|infotext|inherit
initial|inline|inline-axis|inline-block|inline-flex|inline-table|inset|inside
intrinsic|invert|italic|japanese-formal|japanese-informal|justify|kannada|katakana
katakana-iroha|keep-all|khmer|korean-hangul-formal|korean-hanja-formal
korean-hanja-informal|landscape|lao|large|larger|left|level|lighter|line-through
linear|linear-gradient|lines|list-item|listbox|listitem|local|logical|loud|lower
lower-alpha|lower-armenian|lower-greek|lower-hexadecimal|lower-latin
lower-norwegian|lower-roman|lowercase|ltr|malayalam|match|matrix|matrix3d
media-play-button|media-slider|media-sliderthumb|media-volume-slider
media-volume-sliderthumb|medium|menu|menulist|menulist-button|menutext|message-box
middle|min-intrinsic|mix|mongolian|monospace|move|multiple|myanmar|n-resize
narrower|ne-resize|nesw-resize|no-close-quote|no-drop|no-open-quote|no-repeat|none
normal|not-allowed|nowrap|ns-resize|numbers|numeric|nw-resize|nwse-resize|oblique
octal|open-quote|optimizeLegibility|optimizeSpeed|oriya|oromo|outset|outside
outside-shape|overlay|overline|padding|padding-box|painted|page|paused|persian
perspective|plus-darker|plus-lighter|pointer|polygon|portrait|pre|pre-line|pre-wrap
preserve-3d|progress|push-button|radial-gradient|radio|read-only|read-write
read-write-plaintext-only|rectangle|region|relative|repeat
repeating-linear-gradient|repeating-radial-gradient|repeating-conic-gradient
repeat-x|repeat-y|reset|reverse|rgb|rgba|ridge|right|rotate|rotate3d|rotateX
rotateY|rotateZ|round|row-resize|rtl|run-in|running|s-resize|sans-serif|scale
scale3d|scaleX|scaleY|scaleZ|scroll|scrollbar|scroll-position|se-resize|searchfield
searchfield-cancel-button|searchfield-decoration|searchfield-results-button
searchfield-results-decoration|semi-condensed|semi-expanded|separate|serif|show
sidama|simp-chinese-formal|simp-chinese-informal|single|skew|skewX|skewY
skip-white-space|slide|slider-horizontal|slider-vertical|sliderthumb-horizontal
sliderthumb-vertical|slow|small|small-caps|small-caption|smaller|solid|somali
source-atop|source-in|source-out|source-over|space|spell-out|square|square-button
standard|start|static|status-bar|stretch|stroke|sub|subpixel-antialiased|super
sw-resize|symbolic|symbols|table|table-caption|table-cell|table-column
table-column-group|table-footer-group|table-header-group|table-row|table-row-group
tamil|telugu|text|text-bottom|text-top|textarea|textfield|thai|thick|thin
threeddarkshadow|threedface|threedhighlight|threedlightshadow|threedshadow|tibetan
tigre|tigrinya-er|tigrinya-er-abegede|tigrinya-et|tigrinya-et-abegede|to|top
trad-chinese-formal|trad-chinese-informal|translate|translate3d|translateX
translateY|translateZ|transparent|ultra-condensed|ultra-expanded|underline|up
upper-alpha|upper-armenian|upper-greek|upper-hexadecimal|upper-latin
upper-norwegian|upper-roman|uppercase|urdu|url|var|vertical|vertical-text|visible
visibleFill|visiblePainted|visibleStroke|visual|w-resize|wait|wave|wider|window
windowframe|windowtext|words|x-large|x-small|xor|xx-large|xx-small|bicubic
optimizespeed|grayscale|row|row-reverse|wrap|wrap-reverse|column-reverse|flex-start
flex-end|space-between|space-around|unset|font-family|src|unicode-range
font-variant|font-feature-settings|font-stretch|font-weight|font-style|in|and|or
not|is not|is a|is|isnt|defined|if unless|for|if|else|unless|from|to|null|true
false|href|title|type|not-allowed|readonly|disabled|@font-face|@keyframes|@media
@viewport|@page|@host|@supports|@block|@css
|}
  |> String.trim |> String.split_on_char '\n'
  |> List.concat_map (String.split_on_char '|')

let cases =
  [
    ( "declarations",
      4,
      2,
      [
        ( Utf8 "body,",
          None,
          "4:tag 5:-",
          [ 0; -2; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; -7; 0; 0 ]
        );
        ( Utf8 ".main,",
          None,
          "5:qualifier 6:-",
          [ 0; -2; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 2; 2; 2; 0; -7; 0; 7 ]
        );
        ( Utf8 "a[title=\"example\"]",
          None,
          "1:variable 2:- 7:atom 8:operator 17:string 18:-",
          [ 2; 0; 2; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 2; 2; 2; 2; -5; 2; 7 ]
        );
        ( Utf8 "\tcolor rebeccapurple",
          None,
          "1:- 6:property 7:- 20:keyword",
          [ 4; 2; 4; 4; 4; 4; 4; 4; 4; 4; 4; 4; 4; 4; 4; 4; 4; 4; 4; -3; 4; 4 ]
        );
        ( Utf8 "\tfont-family Arial, sans-serif",
          None,
          "1:- 12:property 13:- 18:string 19:- 20:- 30:atom",
          [ 4; 2; 4; 4; 4; 4; 4; 4; 4; 4; 4; 4; 4; 4; 4; 4; 4; 4; 4; -3; 4; 4 ]
        );
        ( Utf8 "\tpre menu embed progress sub table",
          None,
          "1:- 4:tag 5:- 9:tag 10:- 15:tag 16:- 24:tag 25:- 28:tag 29:- 34:tag",
          [ 6; 4; 6; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 4; 4; 6; 6; 6; 6; -1; 6; 11 ]
        );
        ( Utf8 "\tdisplay table",
          None,
          "1:- 8:property 9:- 14:atom",
          [ 4; 2; 4; 4; 4; 4; 4; 4; 4; 4; 4; 4; 4; 4; 4; 4; 4; 4; 4; -3; 4; 4 ]
        );
        ( Utf8 "\tborder-radius: 8px 100px -12.35em 0.1%",
          None,
          "1:- 14:property 15:- 16:- 19:number 20:- 22:number 25:number 26:- \
           29:number 31:number 34:number 35:- 39:number",
          [ 4; 2; 4; 4; 4; 4; 4; 4; 4; 4; 4; 4; 4; 4; 4; 4; 4; 4; 4; -3; 4; 4 ]
        );
        ( Utf8 "\twidth: 50% !IMPORTANT !optional !no",
          None,
          "1:- 6:property 7:- 8:- 11:number 12:- 22:keyword 23:- 32:keyword \
           33:- 34:operator 36:variable",
          [ 4; 2; 4; 4; 4; 4; 4; 4; 4; 4; 4; 4; 4; 4; 4; 4; 4; 4; 4; -3; 4; 4 ]
        );
        ( Utf8 "div {",
          None,
          "3:tag 4:- 5:-",
          [ 2; 0; 2; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 2; 2; 2; 2; -5; 2; 7 ]
        );
        ( Utf8 "\tzoom: 20vw;",
          None,
          "1:- 5:variable 6:- 7:- 11:number 12:-",
          [ 2; 0; 2; 4; 4; 4; 4; 4; 4; 4; 4; 4; 4; 2; 2; 2; 2; 2; 2; -5; 2; 7 ]
        );
        ( Utf8 "}",
          None,
          "1:-",
          [ 0; -2; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; -7; 0; 0 ]
        );
      ] );
    ( "comments and line prefixes",
      4,
      2,
      [
        ( Utf8 "  // lead",
          None,
          "2:- 9:comment",
          [ 2; 0; 2; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 2; -5; 2; 0 ]
        );
        ( Utf8 "  // lead // repeated",
          None,
          "2:- 21:comment",
          [ 2; 0; 2; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 2; -5; 2; 0 ]
        );
        ( Utf8 "foo // trailing",
          None,
          "3:variable 4:- 15:comment",
          [ 2; 0; 2; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 2; -5; 2; 0 ]
        );
        ( Utf8 "/* open",
          None,
          "7:comment",
          [ 0; -2; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; -7; 0; 0 ]
        );
        ( Utf8 "     ",
          None,
          "5:comment",
          [ 5; 3; 5; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 5; -2; 5; 0 ]
        );
        ( Utf8 " * still",
          None,
          "8:comment",
          [ 1; -1; 1; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 1; -6; 1; 0 ]
        );
        ( Utf8 "\t */ // end",
          None,
          "4:comment 5:- 11:comment",
          [ 5; 3; 5; 5; 5; 5; 5; 5; 5; 5; 5; 5; 5; 5; 5; 5; 5; 5; 5; -2; 5; 5 ]
        );
        ( Utf8 "color /* inline */ red",
          None,
          "5:property 6:- 18:comment 19:- 22:keyword",
          [ 0; -2; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; -7; 0; 0 ]
        );
        ( Utf8 "/* inline */ /* inline */ div",
          None,
          "12:comment 13:- 25:comment 26:- 29:tag",
          [ 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; -5; 0; 0 ]
        );
        ( Utf8 "div /**//**/",
          None,
          "3:tag 4:- 8:comment 12:comment",
          [ 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; -5; 0; 0 ]
        );
        ( Utf8 "\t// indent",
          None,
          "1:- 10:comment",
          [ 4; 2; 4; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 4; -3; 4; 0 ]
        );
        ( Utf8 "",
          None,
          "",
          [ 4; 2; 4; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 4; -3; 4; 0 ]
        );
        ( Utf8 "\tbackground white",
          None,
          "1:- 11:property 12:- 17:keyword",
          [ 4; 2; 4; 4; 4; 4; 4; 4; 4; 4; 4; 4; 4; 4; 4; 4; 4; 4; 4; -3; 4; 4 ]
        );
      ] );
    ( "strings and document functions",
      4,
      2,
      [
        ( Utf8 "'one' \"two\" 'unfinished",
          None,
          "5:string 6:- 11:string 12:- 23:string",
          [ 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0 ]
        );
        ( Utf8 "next \"escape\\\"d\"",
          None,
          "4:variable 5:- 16:string",
          [ 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0 ]
        );
        ( Utf8 "'continued\\",
          None,
          "11:string",
          [ 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0 ]
        );
        ( Utf8 "again\\\\",
          None,
          "7:string",
          [ 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0 ]
        );
        ( Utf8 "next \"continued\\",
          None,
          "4:variable 5:- 16:string",
          [ 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0 ]
        );
        ( Utf8 "next\\\"char\" black",
          None,
          "11:string 12:- 17:keyword",
          [ 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0 ]
        );
        ( Utf8 "url(https://example.com/a.png)",
          None,
          "3:atom 4:- 29:string 30:-",
          [ 2; 0; 2; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 2; -5; 2; 0 ]
        );
        ( Utf8 "url()",
          None,
          "3:atom 4:- 5:-",
          [ 2; 0; 2; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 2; -5; 2; 0 ]
        );
        ( Utf8 "url(   )",
          None,
          "3:atom 4:- 7:- 8:-",
          [ 2; 0; 2; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 2; -5; 2; 0 ]
        );
        ( Utf8 "url(\"quoted\")",
          None,
          "3:atom 4:- 12:string 13:-",
          [ 2; 0; 2; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 2; -5; 2; 0 ]
        );
        ( Utf8 "url(  'quoted')",
          None,
          "3:atom 4:- 6:- 14:string 15:-",
          [ 2; 0; 2; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 2; -5; 2; 0 ]
        );
        ( Utf8 "url(abc\\)def)",
          None,
          "3:atom 4:- 12:string 13:-",
          [ 2; 0; 2; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 2; -5; 2; 0 ]
        );
        ( Utf8 "url-prefix(https://",
          None,
          "10:variable 11:- 19:string",
          [ 2; 2; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 2; 2; 2; 0 ]
        );
        ( Utf8 ")",
          None,
          "0:string 1:-",
          [ 0; -2; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; -7; 0; 0 ]
        );
        ( Utf8 "domain(example.com) regexp(a.*)",
          None,
          "6:variable 7:- 18:string 19:- 20:- 26:variable 27:- 30:string 31:-",
          [ 2; 0; 2; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 2; -5; 2; 0 ]
        );
        ( Utf8 "url(   abc",
          None,
          "3:atom 4:- 10:string",
          [ 2; 2; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 2; 2; 2; 0 ]
        );
        ( Utf8 "   )",
          None,
          "3:string 4:-",
          [ 3; 1; 3; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 3; -4; 3; 0 ]
        );
        ( Utf8 "url( \")",
          None,
          "3:atom 4:- 5:- 7:string",
          [ 2; 2; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 2; 2; 2; 0 ]
        );
        ( Utf8 "URL(path)",
          None,
          "3:keyword 4:- 8:variable 9:-",
          [ 2; 2; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 2; 2; 2; 0 ]
        );
        ( Utf8 "url-prefixx(x)",
          None,
          "3:atom 11:keyword 12:- 13:variable 14:-",
          [ 2; 2; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 2; 2; 2; 0 ]
        );
      ] );
    ( "variables and postfix keywords",
      4,
      2,
      [
        ( Utf8 "x = y",
          None,
          "1:variable 2:- 3:operator 4:- 5:variable",
          [ 0; -2; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; -7; 0; 0 ]
        );
        ( Utf8 "x =",
          None,
          "1:variable 2:- 3:operator",
          [ 2; 0; 2; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 2; 2; 2; 2; -5; 2; 7 ]
        );
        ( Utf8 "b = blue",
          None,
          "1:variable 2:- 3:operator 4:- 8:keyword",
          [ 0; -2; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; -7; 0; 0 ]
        );
        ( Utf8 "B = red",
          None,
          "1:variable 2:- 3:operator 4:- 7:keyword",
          [ 0; -2; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; -7; 0; 0 ]
        );
        ( Utf8 "use b",
          None,
          "3:variable 4:- 5:variable",
          [ 0; -2; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; -7; 0; 0 ]
        );
        ( Utf8 "if b",
          None,
          "2:keyword 3:- 4:variable",
          [ 2; 0; 2; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 2; -5; 2; 0 ]
        );
        ( Utf8 "\tcolor b",
          None,
          "1:- 6:property 7:- 8:variable",
          [ 4; 2; 4; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 4; -3; 4; 0 ]
        );
        ( Utf8 "$mixin",
          None,
          "6:variable",
          [ 2; 0; 2; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 2; 2; 2; 2; -5; 2; 7 ]
        );
        ( Utf8 " $lookup.part",
          None,
          "1:- 9:variable 13:variable",
          [ 3; 1; 3; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 3; 3; 3; 3; -4; 3; 8 ]
        );
        ( Utf8 "  $lookup.part",
          None,
          "2:- 10:variable 14:variable",
          [ 3; 1; 3; 2; 2; 2; 2; 2; 2; 2; 2; 2; 2; 2; 2; 3; 3; 3; 3; -4; 3; 8 ]
        );
        ( Utf8 "$lookup[0].prop",
          None,
          "7:variable 8:- 9:number 10:- 15:qualifier",
          [ 2; 0; 2; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 2; 2; 2; 2; -5; 2; 7 ]
        );
        ( Utf8 "obj[\"name\"].sub",
          None,
          "3:variable 4:- 10:string 11:- 15:variable",
          [ 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0 ]
        );
        ( Utf8 "obj.$lookup.part",
          None,
          "3:variable 4:- 12:variable 16:variable",
          [ 2; 0; 2; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 2; 2; 2; 2; -5; 2; 7 ]
        );
        ( Utf8 "div.foo",
          None,
          "3:tag 7:qualifier",
          [ 2; 0; 2; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 2; 2; 2; 2; -5; 2; 7 ]
        );
        ( Utf8 "for item in object",
          None,
          "3:keyword 4:- 8:variable 9:- 11:operator 12:- 18:tag",
          [ 2; 0; 2; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 2; -5; 2; 0 ]
        );
        ( Utf8 "if $obj.key",
          None,
          "2:keyword 3:- 8:variable 11:variable",
          [ 2; 0; 2; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 2; -5; 2; 0 ]
        );
        ( Utf8 "for $a[0] in $list",
          None,
          "3:keyword 4:- 6:variable 7:- 8:number 9:- 10:- 12:operator 13:- \
           18:variable",
          [ 2; 0; 2; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 2; -5; 2; 0 ]
        );
        ( Utf8 "post() if okay",
          None,
          "4:keyword 5:- 6:- 7:- 9:keyword 10:- 14:variable",
          [ 0; -2; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; -7; 0; 0 ]
        );
        ( Utf8 "face if unless is not is a isnt defined",
          None,
          "4:variable 5:- 14:operator 15:- 21:operator 22:- 26:operator 27:- \
           31:operator 32:- 39:operator",
          [ 0; -2; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; -7; 0; 0 ]
        );
        ( Utf8 "if unless foo",
          None,
          "9:operator 10:- 13:variable",
          [ 0; -2; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; -7; 0; 0 ]
        );
        ( Utf8 "is notary is a-pos",
          None,
          "2:operator 3:- 9:variable 10:- 14:operator 18:variable",
          [ 0; -2; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; -7; 0; 0 ]
        );
        ( Utf8 "return value",
          None,
          "6:keyword 7:- 12:variable",
          [ 0; -2; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; -7; 0; 0 ]
        );
        ( Utf8 "something @color",
          None,
          "9:variable 10:- 16:def",
          [ 2; 0; 2; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 2; -5; 2; 0 ]
        );
        ( Utf8 "\t@not-a-property",
          None,
          "1:- 16:def",
          [ 6; 4; 6; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 6; 6; 6; 6; -1; 6; 11 ]
        );
        ( Utf8 "\t@color",
          None,
          "1:- 7:variable",
          [ 6; 4; 6; 4; 4; 4; 4; 4; 4; 4; 4; 4; 4; 4; 4; 6; 6; 6; 6; -1; 6; 11 ]
        );
        ( Utf8 "$f = foo(i, color, to, @font-weight)",
          None,
          "2:variable 3:- 4:operator 5:- 8:keyword 9:- 10:variable 11:- 12:- \
           17:atom 18:- 19:- 21:atom 22:- 23:- 35:variable 36:-",
          [ 0; -2; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 2; 2; 2; 0; -7; 0; 7 ]
        );
      ] );
    ( "operators and unrecognized units",
      8,
      3,
      [
        ( Utf8 "#abc #abcd #abcde #abcdef #abcdefa #abcdefab #abc-xyz #1g #2 #",
          None,
          "4:atom 5:- 10:atom 11:- 17:builtin 18:- 25:atom 26:- 34:builtin \
           35:- 44:atom 45:- 53:builtin 54:- 57:number 58:- 60:number 61:- \
           62:-",
          [ 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0 ]
        );
        ( Utf8 ".abc .-abc .. ... ....",
          None,
          "4:qualifier 5:- 6:- 10:variable 11:- 13:operator 14:- 17:operator \
           18:- 21:operator 22:-",
          [ 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0 ]
        );
        ( Utf8 "1 12 123 1.2 1.23 12.3 12.34 -.5 -20px .01 2KHz 0%percent",
          None,
          "1:number 2:- 4:number 5:- 7:number 8:number 9:- 12:number 13:- \
           16:number 17:number 18:- 20:number 22:number 23:- 25:number \
           27:number 28:number 29:- 32:number 33:- 38:number 39:- 41:number \
           42:number 43:- 47:number 48:- 57:number",
          [ 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0 ]
        );
        ( Utf8 "x && y || z ** * ?= != := == = += -= *= /= %= <= >= ? : ?: ~",
          None,
          "1:variable 2:- 4:operator 5:- 6:variable 7:- 9:operator 10:- \
           11:variable 12:- 14:operator 15:- 16:operator 17:- 19:operator 20:- \
           21:operator 22:operator 23:- 25:operator 26:- 28:operator 29:- \
           30:operator 31:- 33:operator 34:- 36:operator 37:- 39:operator 40:- \
           42:operator 43:- 45:operator 46:- 48:operator 49:- 51:operator 52:- \
           53:- 54:- 55:- 56:- 58:operator 59:- 60:operator",
          [ 0; -2; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; -7; 0; 0 ]
        );
        ( Utf8 "x // / /foo &foo &__foo & & ",
          None,
          "1:variable 2:- 28:comment",
          [ 0; -2; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; -7; 0; 0 ]
        );
        ( Utf8 "   div~span",
          None,
          "3:- 6:tag 7:operator 11:tag",
          [ 6; 4; 6; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 3; 3; 5; 5; 5; 6; -1; 6; 10 ]
        );
        ( Utf8 "  ﻿ .div",
          None,
          "4:- 8:qualifier",
          [ 7; 5; 7; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 4; 4; 6; 6; 6; 7; 0; 7; 11 ]
        );
        ( Utf8 "　ƒ♥aé",
          None,
          "1:- 2:- 3:- 4:variable 5:-",
          [ 1; -1; 1; 1; 1; 1; 1; 1; 1; 1; 1; 1; 1; 1; 1; 1; 1; 1; 1; -6; 1; 1 ]
        );
        ( Units [| 55296; 35; 97; 98; 99; 32; 55357; 56835; 32; 56320 |],
          None,
          "1:- 5:atom 6:- 7:- 8:- 9:- 10:-",
          [ 1; -1; 1; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 1; -6; 1; 0 ]
        );
        ( Utf8 "a 😃 .ok",
          None,
          "1:tag 2:- 3:- 4:- 5:- 8:qualifier",
          [ 3; 1; 3; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 2; 2; 2; 3; -4; 3; 7 ]
        );
      ] );
    ( "selector and pseudo contexts",
      4,
      2,
      [
        ( Utf8 ".outer,",
          None,
          "6:qualifier 7:-",
          [ 0; -2; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 2; 2; 2; 0; -7; 0; 7 ]
        );
        ( Utf8 ".inner",
          None,
          "6:qualifier",
          [ 2; 0; 2; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 2; 2; 2; 2; -5; 2; 7 ]
        );
        ( Utf8 "\t&__item",
          None,
          "1:- 2:variableName.special 8:qualifier",
          [ 6; 4; 6; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 4; 4; 6; 6; 6; 6; -1; 6; 11 ]
        );
        ( Utf8 "\t&--modifier",
          None,
          "1:- 2:variableName.special 12:qualifier",
          [ 6; 4; 6; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 4; 4; 6; 6; 6; 6; -1; 6; 11 ]
        );
        ( Utf8 "\t&-X",
          None,
          "1:- 2:variableName.special 4:variable",
          [ 6; 4; 6; 4; 4; 4; 4; 4; 4; 4; 4; 4; 4; 4; 4; 6; 6; 6; 6; -1; 6; 11 ]
        );
        ( Utf8 "\t&:hover",
          None,
          "1:- 2:variableName.special 3:- 8:variableName.special",
          [ 6; 4; 6; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 6; -1; 6; 0 ]
        );
        ( Utf8 "\t&",
          None,
          "1:- 2:variableName.special",
          [ 6; 4; 6; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 6; -1; 6; 0 ]
        );
        ( Utf8 "\t/.root",
          None,
          "1:- 2:variableName.special 7:qualifier",
          [ 6; 4; 6; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 6; -1; 6; 0 ]
        );
        ( Utf8 "\t*",
          None,
          "1:- 2:tag",
          [ 6; 4; 6; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 4; 4; 6; 6; 6; 6; -1; 6; 11 ]
        );
        ( Utf8 "\t*,",
          None,
          "1:- 2:tag 3:-",
          [ 4; 2; 4; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 4; 4; 6; 6; 6; 4; -3; 4; 11 ]
        );
        ( Utf8 "\t*.foo",
          None,
          "1:- 2:tag 6:qualifier",
          [ 6; 4; 6; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 4; 4; 6; 6; 6; 6; -1; 6; 11 ]
        );
        ( Utf8 "\t*[attr]",
          None,
          "1:- 2:tag 3:- 7:atom 8:-",
          [ 6; 4; 6; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 4; 4; 6; 6; 6; 6; -1; 6; 11 ]
        );
        ( Utf8 "a:hover .b",
          None,
          "1:tag 2:- 7:variableName.special 8:- 10:qualifier",
          [ 2; 0; 2; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 2; 2; 2; 2; -5; 2; 7 ]
        );
        ( Utf8 "a:hovering",
          None,
          "1:tag 2:- 10:variableName.special",
          [ 2; 0; 2; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 2; 2; 2; 2; -5; 2; 7 ]
        );
        ( Utf8 "color:red",
          None,
          "5:property 6:- 9:keyword",
          [ 0; -2; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; -7; 0; 0 ]
        );
        ( Utf8 "color:RED",
          None,
          "5:property 6:- 9:keyword",
          [ 0; -2; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; -7; 0; 0 ]
        );
        ( Utf8 ":active",
          None,
          "1:- 7:variableName.special",
          [ 2; 0; 2; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 2; 2; 2; 2; -5; 2; 7 ]
        );
        ( Utf8 "::first-line",
          None,
          "1:- 2:- 12:variableName.special",
          [ 2; 0; 2; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 2; 2; 2; 2; -5; 2; 7 ]
        );
        ( Utf8 "input[type=\"text\"]",
          None,
          "5:tag 6:- 10:atom 11:operator 17:string 18:-",
          [ 2; 0; 2; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 2; 2; 2; 2; -5; 2; 7 ]
        );
        ( Utf8 "[foo] div",
          None,
          "1:- 4:variable 5:- 6:- 9:tag",
          [ 2; 0; 2; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 2; 2; 2; 2; -5; 2; 7 ]
        );
        ( Utf8 "foo[bar]",
          None,
          "3:variable 4:- 7:variable 8:-",
          [ 0; -2; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; -7; 0; 0 ]
        );
        ( Utf8 "a[b]",
          None,
          "1:tag 2:- 3:atom 4:-",
          [ 2; 0; 2; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 2; 2; 2; 2; -5; 2; 7 ]
        );
        ( Utf8 "DIV [diver] DIV [DIVine]",
          None,
          "3:atom 4:- 5:- 10:variable 11:- 12:- 15:atom 16:- 17:- 23:string \
           24:-",
          [ 2; 0; 2; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 2; -5; 2; 0 ]
        );
        ( Utf8 "[xSPAN] SPAN",
          None,
          "1:- 6:variable 7:- 8:- 12:atom",
          [ 2; 0; 2; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 2; -5; 2; 0 ]
        );
        ( Utf8 "article [writer] i",
          None,
          "7:tag 8:- 9:- 15:variable 16:- 17:- 18:tag",
          [ 2; 0; 2; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 2; 2; 2; 2; -5; 2; 7 ]
        );
        ( Utf8 "preexisting pre[x]",
          None,
          "11:variable 12:- 15:tag 16:- 17:variable 18:-",
          [ 0; -2; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; -7; 0; 0 ]
        );
      ] );
    ( "mixins and parens",
      4,
      2,
      [
        ( Utf8 "test(a, (b), (c, (d)))",
          None,
          "4:keyword 5:- 6:variable 7:- 8:- 9:- 10:variable 11:- 12:- 13:- \
           14:- 15:variable 16:- 17:- 18:- 19:variable 20:- 21:- 22:-",
          [ 2; 0; 2; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 2; -5; 2; 0 ]
        );
        ( Utf8 "+fn(x)",
          None,
          "3:keyword 4:- 5:variable 6:-",
          [ 2; 0; 2; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 2; 2; 2; 2; -5; 2; 7 ]
        );
        ( Utf8 "-mixin(a)",
          None,
          "6:keyword 7:- 8:variable 9:-",
          [ 2; 0; 2; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 2; 2; 2; 2; -5; 2; 7 ]
        );
        ( Utf8 "\t foo(bar)",
          None,
          "2:- 5:keyword 6:- 9:variable 10:-",
          [ 5; 3; 5; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 5; -2; 5; 0 ]
        );
        ( Utf8 " foo(",
          None,
          "1:- 4:keyword 5:-",
          [ 3; 3; 1; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 3; 3; 3; 0 ]
        );
        ( Utf8 "     color, @color, red, from, to, b, label",
          None,
          "5:- 10:atom 11:- 12:- 18:variable 19:- 20:- 23:keyword 24:- 25:- \
           29:block-keyword 30:- 31:- 33:atom 34:- 35:- 36:variable 37:- 38:- \
           43:tag",
          [ 3; 3; 1; 5; 5; 5; 5; 5; 5; 5; 5; 5; 5; 5; 5; 5; 5; 5; 3; 3; 3; 5 ]
        );
        ( Utf8 "     $obj.part, foo:bar",
          None,
          "5:- 10:variable 14:variable 15:- 16:- 19:variable 20:- \
           23:variableName.special",
          [ 7; 5; 7; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 7; 7; 7; 7; 0; 7; 12 ]
        );
        ( Utf8 " )",
          None,
          "1:- 2:-",
          [ 7; 5; 7; 1; 1; 1; 1; 1; 1; 1; 1; 1; 1; 1; 1; 7; 7; 7; 7; 0; 7; 12 ]
        );
        ( Utf8 "$width = (other)",
          None,
          "6:variable 7:- 8:operator 9:- 10:- 15:variable 16:-",
          [ 0; -2; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 2; 2; 2; 0; -7; 0; 7 ]
        );
        ( Utf8 "v[a] = (y)",
          None,
          "1:variable 2:- 3:atom 4:- 5:- 6:operator 7:- 8:- 9:variable 10:-",
          [ 0; -2; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; -7; 0; 0 ]
        );
        ( Utf8 "(one)",
          None,
          "1:- 4:variable 5:-",
          [ 0; -2; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; -7; 0; 0 ]
        );
        ( Utf8 "1(two)",
          None,
          "1:number 2:- 5:variable 6:-",
          [ 0; -2; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; -7; 0; 0 ]
        );
        ( Utf8 "(i) rest",
          None,
          "1:- 2:variable 3:- 4:- 8:atom",
          [ 0; -2; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; -7; 0; 0 ]
        );
        ( Utf8 "div (b)",
          None,
          "3:tag 4:- 5:- 6:variable 7:-",
          [ 2; 0; 2; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 2; 2; 2; 2; -5; 2; 7 ]
        );
        ( Utf8 "div (x) rest",
          None,
          "3:tag 4:- 5:- 6:variable 7:- 8:- 12:atom",
          [ 2; 0; 2; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 2; 2; 2; 2; -5; 2; 7 ]
        );
        ( Utf8 "x = ((a) + b)",
          None,
          "1:variable 2:- 3:operator 4:- 5:- 6:- 7:variable 8:- 9:- \
           10:operator 11:- 12:variable 13:-",
          [ 0; -2; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; -7; 0; 0 ]
        );
        ( Utf8 "if (x)",
          None,
          "2:keyword 3:- 4:- 5:variable 6:-",
          [ 2; 0; 2; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 2; -5; 2; 0 ]
        );
        ( Utf8 "  * 2",
          None,
          "2:- 3:operator 4:- 5:number",
          [ 2; 0; 2; 2; 2; 2; 2; 2; 2; 2; 2; 2; 2; 2; 2; 2; 2; 2; 2; -5; 2; 7 ]
        );
        ( Utf8 "somefunc() {",
          None,
          "8:keyword 9:- 10:- 11:- 12:-",
          [ 2; 0; 2; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 2; -5; 2; 0 ]
        );
        ( Utf8 "}",
          None,
          "1:-",
          [ 0; -2; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; -7; 0; 0 ]
        );
        ( Utf8 ")",
          None,
          "1:-",
          [ 0; -2; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; -7; 0; 0 ]
        );
      ] );
    ( "vendor and directives",
      4,
      2,
      [
        ( Utf8 "@import \"file\"",
          None,
          "7:def 8:- 14:string",
          [ 0; -2; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 2; 2; 2; 0; -7; 0; 7 ]
        );
        ( Utf8 "@require \"file\"",
          None,
          "8:def 9:- 15:string",
          [ 0; -2; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 2; 2; 2; 0; -7; 0; 7 ]
        );
        ( Utf8 "@charset \"utf-8\"",
          None,
          "8:def 9:- 16:string",
          [ 0; -2; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 2; 2; 2; 0; -7; 0; 7 ]
        );
        ( Utf8 "@import-extra stuff",
          None,
          "13:def 14:- 19:variable",
          [ 0; -2; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 2; 2; 2; 0; -7; 0; 7 ]
        );
        ( Utf8 "@mediaquery",
          None,
          "11:def",
          [ 2; 0; 2; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 2; 2; 2; 2; -5; 2; 7 ]
        );
        ( Utf8 "@FOO line",
          None,
          "4:def 5:- 9:variable",
          [ 2; 0; 2; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 2; -5; 2; 0 ]
        );
        ( Utf8 "@media only screen and (max-width: 10px) {",
          None,
          "6:def 7:- 11:keyword 12:- 18:attribute 19:- 22:keyword 23:- 24:- \
           33:property 34:- 35:- 39:number 40:- 41:- 42:-",
          [ 2; 0; 2; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 2; 2; 2; 2; -5; 2; 7 ]
        );
        ( Utf8 "\tdiv",
          None,
          "1:- 4:tag",
          [ 6; 4; 6; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 4; 4; 6; 6; 6; 6; -1; 6; 11 ]
        );
        ( Utf8 "\t\t-webkit-border-radius: 2px",
          None,
          "2:- 10:meta 23:property 24:- 25:- 28:number",
          [ 8; 6; 8; 8; 8; 8; 8; 8; 8; 8; 8; 8; 8; 8; 8; 8; 8; 8; 8; 1; 8; 8 ]
        );
        ( Utf8 "\t\t-MOZ- color -o-] -ms-another",
          None,
          "2:- 7:meta 8:- 13:property 14:- 17:meta 18:- 19:- 23:meta \
           30:property",
          [ 8; 6; 8; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 8; 1; 8; 0 ]
        );
        ( Utf8 "}",
          None,
          "1:-",
          [ 0; -2; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; -7; 0; 0 ]
        );
        ( Utf8 "@supports (display: grid) and (not only) or (width: 1px)",
          None,
          "9:def 10:- 11:- 18:property 19:- 20:- 24:property 25:- 26:- \
           29:keyword 30:- 31:- 34:keyword 35:- 39:variable 40:- 41:- \
           43:keyword 44:- 45:- 50:property 51:- 52:- 55:number 56:-",
          [ 2; 0; 2; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 2; 2; 2; 2; -5; 2; 7 ]
        );
        ( Utf8 "@media print or tv not (min-aspect-ratio: 3/2)",
          None,
          "6:def 7:- 12:attribute 13:- 15:keyword 16:- 18:attribute 19:- \
           22:keyword 23:- 24:- 40:property 41:- 42:- 43:number 44:operator \
           45:number 46:-",
          [ 2; 0; 2; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 2; 2; 2; 2; -5; 2; 7 ]
        );
        ( Utf8 "@media DOMain screen width zoom FooBar, div",
          None,
          "6:def 7:- 13:tag 14:- 20:attribute 21:- 26:property 27:- \
           31:string.special 32:- 38:string 39:- 40:- 43:tag",
          [ 2; 0; 2; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 2; 2; 2; 2; -5; 2; 7 ]
        );
        ( Utf8
            "@media (div, a, max-thing, min-thing, min{danger}, other) pending",
          None,
          "6:def 7:- 8:- 11:atom 12:- 13:- 14:variable 15:- 16:- 25:property \
           26:- 27:- 36:property 37:- 38:- 41:property 42:- 48:variable 49:- \
           50:- 51:- 56:variable 57:- 58:- 65:variable",
          [ 2; 0; 2; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 2; 2; 2; 2; -5; 2; 7 ]
        );
        ( Utf8 "@-moz-document url-prefix(https://), domain(example.com)",
          None,
          "14:def 15:- 25:tag 26:- 34:string 35:- 36:- 37:- 43:tag 44:- \
           55:string 56:-",
          [ 2; 0; 2; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 2; 2; 2; 2; -5; 2; 7 ]
        );
        ( Utf8 "@font-face",
          None,
          "10:def",
          [ 2; 0; 2; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 2; 2; 2; 2; -5; 2; 7 ]
        );
        ( Utf8 "\tfont-style italic",
          None,
          "1:- 11:property 12:- 18:atom",
          [ 4; 2; 4; 4; 4; 4; 4; 4; 4; 4; 4; 4; 4; 4; 4; 4; 4; 4; 4; -3; 4; 4 ]
        );
        ( Utf8 "@font-face font-family test",
          None,
          "10:def 11:- 22:property 23:- 27:variable",
          [ 2; 0; 2; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 2; 2; 2; 2; -5; 2; 7 ]
        );
        ( Utf8 "@viewport",
          None,
          "9:def",
          [ 2; 0; 2; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 2; 2; 2; 2; -5; 2; 7 ]
        );
        ( Utf8 "@extend [colour=red]",
          None,
          "7:def 8:- 9:- 15:variable 16:operator 19:keyword 20:-",
          [ 2; 0; 2; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 2; 2; 2; 2; -5; 2; 7 ]
        );
        ( Utf8 "@extends div more words",
          None,
          "8:def 9:- 12:tag 13:- 17:variable 18:- 23:atom",
          [ 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 2; 2; 2; 0; 0; 0; 7 ]
        );
        ( Utf8 "@extends .other",
          None,
          "8:def 9:- 15:qualifier",
          [ 2; 0; 2; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 2; 2; 2; 2; -5; 2; 7 ]
        );
        ( Utf8 "@foo@extend x",
          None,
          "4:def 11:def 12:- 13:variable",
          [ 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 2; 2; 2; 0; 0; 0; 7 ]
        );
      ] );
    ( "keyframe contexts",
      4,
      2,
      [
        ( Utf8 "@keyframes fade {",
          None,
          "10:def 11:- 15:variable 16:- 17:-",
          [ 2; 0; 2; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 2; 2; 2; 2; -5; 2; 7 ]
        );
        ( Utf8 "  from {",
          None,
          "2:- 6:keyword 7:- 8:-",
          [ 4; 2; 4; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 2; 2; 2; 4; -3; 4; 2 ]
        );
        ( Utf8 "    color orange",
          None,
          "4:- 9:property 10:- 16:keyword",
          [ 4; 2; 4; 4; 4; 4; 4; 4; 4; 4; 4; 4; 4; 4; 4; 4; 4; 4; 4; -3; 4; 9 ]
        );
        ( Utf8 "  }",
          None,
          "2:- 3:-",
          [ 2; 0; 2; 2; 2; 2; 2; 2; 2; 2; 2; 2; 2; 2; 2; 2; 2; 2; 2; -5; 2; 2 ]
        );
        ( Utf8 "  to { opacity .1 }",
          None,
          "2:- 4:keyword 5:- 6:- 7:- 14:property 15:- 17:number 18:- 19:-",
          [ 4; 2; 4; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 2; 2; 2; 4; -3; 4; 2 ]
        );
        ( Utf8 "  10%, 20% { transform none }",
          None,
          "2:- 5:number 6:- 7:- 10:number 11:- 12:- 13:- 22:property 23:- \
           27:atom 28:- 29:-",
          [ 4; 2; 4; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 4; -3; 4; 0 ]
        );
        ( Utf8 "  100% {",
          None,
          "2:- 4:number 6:number 7:- 8:-",
          [ 4; 2; 4; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 4; -3; 4; 0 ]
        );
        ( Utf8 "    @supports (display: grid)",
          None,
          "4:- 13:def 14:- 15:- 22:property 23:- 24:- 28:property 29:-",
          [ 6; 4; 6; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 6; 6; 6; 6; -1; 6; 11 ]
        );
        ( Utf8 "    f(2)",
          None,
          "4:- 5:keyword 6:- 7:number 8:-",
          [ 4; 2; 4; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 4; -3; 4; 0 ]
        );
        ( Utf8 "  }",
          None,
          "2:- 3:-",
          [ 2; 0; 2; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 2; -5; 2; 0 ]
        );
        ( Utf8 "}",
          None,
          "1:-",
          [ 0; -2; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; -7; 0; 0 ]
        );
        ( Utf8 "@-webkit-keyframes fade",
          None,
          "18:def 19:- 23:variable",
          [ 2; 0; 2; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 2; 2; 2; 2; -5; 2; 7 ]
        );
        ( Utf8 ".outside",
          None,
          "8:qualifier",
          [ 2; 0; 2; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 2; 2; 2; 2; -5; 2; 7 ]
        );
        ( Utf8 "@-ms-keyframes a",
          None,
          "14:def 15:- 16:variable",
          [ 0; -2; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 2; 2; 2; 0; -7; 0; 7 ]
        );
        ( Utf8 "#outside",
          None,
          "8:builtin",
          [ 2; 0; 2; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 2; 2; 2; 2; -5; 2; 7 ]
        );
        ( Utf8 "@-moz-keyframes b",
          None,
          "15:def 16:- 17:variable",
          [ 0; -2; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 2; 2; 2; 0; -7; 0; 7 ]
        );
        ( Utf8 "[thing]",
          None,
          "1:- 6:variable 7:-",
          [ 2; 0; 2; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 2; 2; 2; 2; -5; 2; 7 ]
        );
        ( Utf8 "@-o-keyframes c",
          None,
          "13:def 14:- 15:variable",
          [ 2; 0; 2; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 2; 2; 2; 2; -5; 2; 7 ]
        );
        ( Utf8 "a",
          None,
          "1:tag",
          [ 2; 0; 2; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 2; 2; 2; 2; -5; 2; 7 ]
        );
        ( Utf8 "@keyframes ending",
          None,
          "10:def 11:- 17:variable",
          [ 2; 0; 2; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 2; 2; 2; 2; -5; 2; 7 ]
        );
        ( Utf8 "}",
          None,
          "1:-",
          [ 0; -2; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 2; 2; 2; 0; -7; 0; 7 ]
        );
      ] );
    ( "interpolation",
      4,
      2,
      [
        ( Utf8 "div{$name}",
          None,
          "3:tag 4:- 9:variable 10:-",
          [ 2; 0; 2; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 2; 2; 2; 2; -5; 2; 7 ]
        );
        ( Utf8 ".foo{a}more",
          None,
          "4:qualifier 5:- 6:atom 7:- 11:variable",
          [ 2; 0; 2; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 2; 2; 2; 2; -5; 2; 7 ]
        );
        ( Utf8 "#{$id}",
          None,
          "2:- 5:variable 6:-",
          [ 0; -2; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; -7; 0; 0 ]
        );
        ( Utf8 "&{$class}",
          None,
          "1:- 2:- 8:variable 9:-",
          [ 2; 0; 2; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 2; -5; 2; 0 ]
        );
        ( Utf8 "&{$class} more",
          None,
          "1:- 2:- 8:variable 9:- 10:- 14:variable",
          [ 2; 0; 2; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 2; -5; 2; 0 ]
        );
        ( Utf8 ".foo{item {",
          None,
          "4:qualifier 5:- 9:variable 10:- 11:-",
          [ 2; 0; 2; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 2; 2; 2; 2; -5; 2; 7 ]
        );
        ( Utf8 "  color red",
          None,
          "2:- 7:property 8:- 11:keyword",
          [ 2; 0; 2; 2; 2; 2; 2; 2; 2; 2; 2; 2; 2; 2; 2; 2; 2; 2; 2; -5; 2; 2 ]
        );
        ( Utf8 "}",
          None,
          "1:-",
          [ 0; -2; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; -7; 0; 0 ]
        );
        ( Utf8 "thing{$obj.key}",
          None,
          "5:variable 6:- 11:variable 14:variable 15:-",
          [ 0; -2; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; -7; 0; 0 ]
        );
        ( Utf8 "thing{name}",
          None,
          "5:variable 6:- 10:variable 11:-",
          [ 0; -2; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; -7; 0; 0 ]
        );
        ( Utf8 "{name}",
          None,
          "1:- 5:variable 6:-",
          [ 2; 0; 2; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 2; -5; 2; 0 ]
        );
        ( Utf8 "  {name}",
          None,
          "2:- 3:- 7:variable 8:-",
          [ 2; 0; 2; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 2; -5; 2; 0 ]
        );
        ( Utf8 "@media only {item}",
          None,
          "6:def 7:- 11:keyword 12:- 13:- 17:variable 18:-",
          [ 0; -2; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 2; 2; 2; 0; -7; 0; 7 ]
        );
        ( Utf8 "  &_{x}",
          None,
          "2:- 3:variableName.special 4:- 5:- 6:variable 7:-",
          [ 4; 2; 4; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 4; -3; 4; 0 ]
        );
        ( Utf8 "div { nested {value} }",
          None,
          "3:tag 4:- 5:- 6:- 12:variable 13:- 14:- 19:variable 20:- 21:- 22:-",
          [ 0; -2; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 2; 2; 2; 0; -7; 0; 7 ]
        );
      ] );
    ( "prototype and case behavior",
      4,
      2,
      [
        ( Utf8 "constructor __proto__ toString hasOwnProperty",
          None,
          "11:tag 12:- 21:tag 22:- 30:variable 31:- 45:variable",
          [ 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0 ]
        );
        ( Utf8 "[constructorx] constructor x__proto__] __proto__",
          None,
          "1:- 13:variable 14:- 15:- 26:atom 27:- 37:variable 38:- 39:- 48:atom",
          [ 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0 ]
        );
        ( Utf8 "DIV PRE color COLOR rebeccapurple RED Blue",
          None,
          "3:tag 4:- 7:tag 8:- 13:atom 14:- 19:atom 20:- 33:keyword 34:- \
           37:keyword 38:- 42:keyword",
          [ 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0 ]
        );
        ( Utf8 "rotateX rotatex visibleFill geometricPrecision url URL",
          None,
          "7:variable 8:- 15:variable 16:- 27:variable 28:- 46:variable 47:- \
           50:atom 51:- 54:atom",
          [ 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0 ]
        );
        ( Utf8 "@media ONLY NOT AND OR all GRID dynamic-range zoom constructor",
          None,
          "6:def 7:- 11:keyword 12:- 15:keyword 16:- 19:keyword 20:- \
           22:keyword 23:- 26:attribute 27:- 31:property 32:- 45:property 46:- \
           50:string.special 51:- 62:tag",
          [ 2; 0; 2; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 2; 2; 2; 2; -5; 2; 7 ]
        );
        ( Utf8 "@media (MAXxy width RED PRE B ONLY)",
          None,
          "6:def 7:- 8:- 13:property 14:- 19:property 20:- 23:keyword 24:- \
           27:atom 28:- 29:variable 30:- 34:variable 35:-",
          [ 2; 0; 2; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 2; 2; 2; 2; -5; 2; 7 ]
        );
      ] );
    ( "indent heuristics and tabs",
      8,
      4,
      [
        ( Utf8 "main",
          None,
          "4:tag",
          [ 4; 2; 4; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 2; 2; 2; 4; -3; 4; 7 ]
        );
        ( Utf8 "\t.sub",
          None,
          "1:- 5:qualifier",
          [
            12;
            10;
            12;
            0;
            0;
            0;
            0;
            0;
            0;
            0;
            0;
            0;
            0;
            8;
            8;
            10;
            10;
            10;
            12;
            5;
            12;
            15;
          ] );
        ( Utf8 "\t\tcolor red",
          None,
          "2:- 7:property 8:- 11:keyword",
          [
            16;
            14;
            16;
            16;
            16;
            16;
            16;
            16;
            16;
            16;
            16;
            16;
            16;
            16;
            16;
            16;
            16;
            16;
            16;
            9;
            16;
            16;
          ] );
        ( Utf8 "   color red",
          None,
          "3:- 8:property 9:- 12:keyword",
          [ 3; 1; 3; 3; 3; 3; 3; 3; 3; 3; 3; 3; 3; 3; 3; 3; 3; 3; 3; -4; 3; 3 ]
        );
        ( Utf8 "border 0",
          None,
          "6:property 7:- 8:number",
          [ 0; -2; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; -7; 0; 0 ]
        );
        ( Utf8 "    .aligned,",
          None,
          "4:- 12:qualifier 13:-",
          [ 4; 2; 4; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 4; 4; 6; 6; 6; 4; -3; 4; 11 ]
        );
        ( Utf8 "   .continued",
          None,
          "3:- 13:qualifier",
          [ 7; 5; 7; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 3; 3; 5; 5; 5; 7; 0; 7; 10 ]
        );
        ( Utf8 "if foo",
          None,
          "2:keyword 3:- 6:variable",
          [ 4; 2; 4; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 4; -3; 4; 0 ]
        );
        ( Utf8 "   color red",
          None,
          "3:- 8:property 9:- 12:keyword",
          [ 3; 1; 3; 3; 3; 3; 3; 3; 3; 3; 3; 3; 3; 3; 3; 3; 3; 3; 3; -4; 3; 3 ]
        );
        ( Utf8 " {",
          None,
          "1:- 2:-",
          [ 5; 3; 5; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 5; -2; 5; 0 ]
        );
        ( Utf8 "color red",
          None,
          "5:property 6:- 9:keyword",
          [ 0; -2; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; -7; 0; 0 ]
        );
        ( Utf8 "foo =",
          None,
          "3:variable 4:- 5:operator",
          [ 4; 2; 4; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 2; 2; 2; 4; -3; 4; 7 ]
        );
        ( Utf8 "  color red",
          None,
          "2:- 7:property 8:- 11:keyword",
          [ 2; 0; 2; 2; 2; 2; 2; 2; 2; 2; 2; 2; 2; 2; 2; 2; 2; 2; 2; -5; 2; 2 ]
        );
        ( Utf8 "    $obj.foo",
          None,
          "4:- 9:variable 12:variable",
          [ 2; 0; 2; 4; 4; 4; 4; 4; 4; 4; 4; 4; 4; 4; 4; 2; 2; 2; 2; -5; 2; 2 ]
        );
        ( Utf8 "  color blue",
          None,
          "2:- 7:property 8:- 12:keyword",
          [ 2; 0; 2; 2; 2; 2; 2; 2; 2; 2; 2; 2; 2; 2; 2; 2; 2; 2; 2; -5; 2; 2 ]
        );
        ( Utf8 "  li",
          Some 13,
          "2:- 4:tag",
          [
            17;
            15;
            17;
            0;
            0;
            0;
            0;
            0;
            0;
            0;
            0;
            0;
            0;
            13;
            13;
            15;
            15;
            15;
            17;
            10;
            17;
            20;
          ] );
        ( Utf8 "\t\t/*x",
          None,
          "2:- 5:comment",
          [ 0; 14; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 9; 0; 0 ]
        );
        ( Utf8 "      y*/",
          None,
          "9:comment",
          [ 6; 4; 6; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 6; -1; 6; 0 ]
        );
        ( Utf8 "   p",
          None,
          "3:- 4:tag",
          [ 7; 5; 7; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 3; 3; 5; 5; 5; 7; 0; 7; 10 ]
        );
        ( Utf8 " background red",
          None,
          "1:- 11:property 12:- 15:keyword",
          [ 1; -1; 1; 1; 1; 1; 1; 1; 1; 1; 1; 1; 1; 1; 1; 1; 1; 1; 1; -6; 1; 1 ]
        );
        ( Utf8 "   ",
          None,
          "3:-",
          [ 1; -1; 1; 1; 1; 1; 1; 1; 1; 1; 1; 1; 1; 1; 1; 1; 1; 1; 1; -6; 1; 1 ]
        );
        ( Utf8 ".a .a",
          None,
          "2:qualifier 3:- 5:qualifier",
          [ 4; 2; 4; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 2; 2; 2; 4; -3; 4; 7 ]
        );
        ( Utf8 " padding padding",
          None,
          "1:- 8:property 9:- 16:property",
          [ 1; -1; 1; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 1; -6; 1; 0 ]
        );
        ( Utf8 " :tag",
          None,
          "1:- 2:- 5:variableName.special",
          [ 5; 3; 5; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 1; 1; 3; 3; 3; 5; -2; 5; 8 ]
        );
        ( Utf8 " x\n  ",
          None,
          "1:- 2:variable 5:-",
          [ 5; 3; 5; 1; 1; 1; 1; 1; 1; 1; 1; 1; 1; 1; 1; 3; 3; 3; 5; -2; 5; 8 ]
        );
      ] );
    ( "keyframe children",
      4,
      2,
      [
        ( Utf8 "@keyframes fade",
          None,
          "10:def 11:- 15:variable",
          [ 2; 0; 2; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 2; 2; 2; 2; -5; 2; 7 ]
        );
        ( Utf8 "  @font-face",
          None,
          "2:- 12:def",
          [ 4; 2; 4; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 4; 4; 4; 4; -3; 4; 9 ]
        );
        ( Utf8 "@keyframes slide",
          None,
          "10:def 11:- 16:atom",
          [ 2; 0; 2; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 2; 2; 2; 2; -5; 2; 7 ]
        );
        ( Utf8 "  fn(2)",
          None,
          "2:- 4:keyword 5:- 6:number 7:-",
          [ 2; 0; 2; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 2; -5; 2; 0 ]
        );
      ] );
    ( "extend brackets",
      4,
      2,
      [
        ( Utf8 "@extend [red=blue]",
          None,
          "7:def 8:- 9:- 12:keyword 13:operator 17:keyword 18:-",
          [ 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0 ]
        );
        ( Utf8 "@extend [color=]",
          None,
          "7:def 8:- 9:- 14:property 15:operator 16:-",
          [ 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0 ]
        );
        ( Utf8 "@extends b",
          None,
          "8:def 9:- 10:tag",
          [ 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 2; 2; 2; 0; 0; 0; 7 ]
        );
      ] );
    ( "brace indentation",
      8,
      4,
      [
        ( Utf8 "{a",
          None,
          "1:- 2:atom",
          [ 4; 4; 4; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 4; 4; 4; 0 ]
        );
        ( Utf8 "\tunknown",
          None,
          "1:- 8:variable",
          [ 4; 4; 4; 8; 8; 8; 8; 8; 8; 8; 8; 8; 8; 8; 8; 2; 2; 2; 4; 4; 4; 7 ]
        );
        ( Utf8 "  unknown",
          None,
          "2:- 9:variable",
          [ 4; 4; 4; 2; 2; 2; 2; 2; 2; 2; 2; 2; 2; 2; 2; 2; 2; 2; 4; 4; 4; 7 ]
        );
        ( Utf8 "}",
          None,
          "1:-",
          [ 0; -2; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; -7; 0; 0 ]
        );
      ] );
    ( "indented vendor prefix",
      8,
      2,
      [
        ( Utf8 "  -MoZ-foo = ",
          None,
          "2:- 7:meta 10:property 11:- 12:operator 13:-",
          [ 4; 2; 4; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 4; -3; 4; 0 ]
        );
        ( Utf8 "    foo",
          None,
          "4:- 7:variable",
          [ 4; 2; 4; 4; 4; 4; 4; 4; 4; 4; 4; 4; 4; 4; 4; 2; 2; 2; 4; -3; 4; 2 ]
        );
        ( Utf8 ".some",
          None,
          "5:qualifier",
          [ 2; 0; 2; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 2; 2; 2; 2; -5; 2; 7 ]
        );
      ] );
  ]
