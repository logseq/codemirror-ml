(* Pinned @lezer/sass 1.1.0 corpus, see LICENSE.
   Trees and UTF-16 spans captured from the released parser after running
   the original fixture assertions with @lezer/generator/test. *)

let upstream_cases =
  [
    ( "declarations Function calls",
      ( "a {\010  color: rgba(0, 255, 0, 0.5);\010}",
        true,
        false,
        "StyleSheet(RuleSet(TagSelector(TagName),Block(\"{\",Declaration(PropertyName,\":\",CallExpression(Callee,ArgList(\"(\",NumberLiteral,\",\",NumberLiteral,\",\",NumberLiteral,\",\",NumberLiteral,\")\"))),\";\",\"}\")))",
        "0:36 0:36 0:1 0:1 2:36 2:3 6:33 6:11 11:12 13:33 13:17 17:33 17:18 \
         18:19 19:20 21:24 24:25 26:27 27:28 29:32 32:33 33:34 35:36" ) );
    ( "declarations Calls where each argument has multiple values",
      ( "div {\010  background: repeating-linear-gradient(red, orange \
         50px);\010  clip-path: polygon(50% 0%, 60% 40%, 100% 50%, 60% 60%, \
         50% 100%, 40% 60%, 0% 50%, 40% 40%)\010}",
        true,
        false,
        "StyleSheet(RuleSet(TagSelector(TagName),Block(\"{\",Declaration(PropertyName,\":\",CallExpression(Callee,ArgList(\"(\",ValueName,\",\",ValueName,NumberLiteral(Unit),\")\"))),\";\",Declaration(PropertyName,\":\",CallExpression(Callee,ArgList(\"(\",NumberLiteral(Unit),NumberLiteral(Unit),\",\",NumberLiteral(Unit),NumberLiteral(Unit),\",\",NumberLiteral(Unit),NumberLiteral(Unit),\",\",NumberLiteral(Unit),NumberLiteral(Unit),\",\",NumberLiteral(Unit),NumberLiteral(Unit),\",\",NumberLiteral(Unit),NumberLiteral(Unit),\",\",NumberLiteral(Unit),NumberLiteral(Unit),\",\",NumberLiteral(Unit),NumberLiteral(Unit),\")\"))),\"}\")))",
        "0:159 0:159 0:3 0:3 4:159 4:5 8:63 8:18 18:19 20:63 20:45 45:63 45:46 \
         46:49 49:50 51:57 58:62 60:62 62:63 63:64 67:157 67:76 76:77 78:157 \
         78:85 85:157 85:86 86:89 88:89 90:92 91:92 92:93 94:97 96:97 98:101 \
         100:101 101:102 103:107 106:107 108:111 110:111 111:112 113:116 \
         115:116 117:120 119:120 120:121 122:125 124:125 126:130 129:130 \
         130:131 132:135 134:135 136:139 138:139 139:140 141:143 142:143 \
         144:147 146:147 147:148 149:152 151:152 153:156 155:156 156:157 \
         158:159" ) );
    ( "declarations Color literals",
      ( "a {\010  b: #fafd04;\010  c: #fafd0401;\010}",
        true,
        false,
        "StyleSheet(RuleSet(TagSelector(TagName),Block(\"{\",Declaration(PropertyName,\":\",ColorLiteral),\";\",Declaration(PropertyName,\":\",ColorLiteral),\";\",\"}\")))",
        "0:35 0:35 0:1 0:1 2:35 2:3 6:16 6:7 7:8 9:16 16:17 20:32 20:21 21:22 \
         23:32 32:33 34:35" ) );
    ( "declarations Numbers",
      ( "a {\010  b: 0.5%;\010  c: 5em;\010  margin: 10E3px;\010  margin: \
         -456.8px;\010  margin: -0.0px;\010}",
        true,
        false,
        "StyleSheet(RuleSet(TagSelector(TagName),Block(\"{\",Declaration(PropertyName,\":\",NumberLiteral(Unit)),\";\",Declaration(PropertyName,\":\",NumberLiteral(Unit)),\";\",Declaration(PropertyName,\":\",NumberLiteral(Unit)),\";\",Declaration(PropertyName,\":\",NumberLiteral(Unit)),\";\",Declaration(PropertyName,\":\",NumberLiteral(Unit)),\";\",\"}\")))",
        "0:82 0:82 0:1 0:1 2:82 2:3 6:13 6:7 7:8 9:13 12:13 13:14 17:23 17:18 \
         18:19 20:23 21:23 23:24 27:41 27:33 33:34 35:41 39:41 41:42 45:61 \
         45:51 51:52 53:61 59:61 61:62 65:79 65:71 71:72 73:79 77:79 79:80 \
         81:82" ) );
    ( "declarations Binary arithmetic operators",
      ( "a {\010  width: calc(100% - 80px);\010  aspect-ratio: 1/2;\010  \
         font-size: calc(10px + (56 - 10) * ((100vw - 320px) / (1920 - \
         320)));\010}",
        true,
        false,
        "StyleSheet(RuleSet(TagSelector(TagName),Block(\"{\",Declaration(PropertyName,\":\",CallExpression(Callee,ArgList(\"(\",BinaryExpression(NumberLiteral(Unit),BinOp,NumberLiteral(Unit)),\")\"))),\";\",Declaration(PropertyName,\":\",BinaryExpression(NumberLiteral,BinOp,NumberLiteral)),\";\",Declaration(PropertyName,\":\",CallExpression(Callee,ArgList(\"(\",BinaryExpression(BinaryExpression(NumberLiteral(Unit),BinOp,ParenthesizedValue(\"(\",BinaryExpression(NumberLiteral,BinOp,NumberLiteral),\")\")),BinOp,ParenthesizedValue(\"(\",BinaryExpression(ParenthesizedValue(\"(\",BinaryExpression(NumberLiteral(Unit),BinOp,NumberLiteral(Unit)),\")\"),BinOp,ParenthesizedValue(\"(\",BinaryExpression(NumberLiteral,BinOp,NumberLiteral),\")\")),\")\")),\")\"))),\";\",\"}\")))",
        "0:126 0:126 0:1 0:1 2:126 2:3 6:30 6:11 11:12 13:30 13:17 17:30 17:18 \
         18:29 18:22 21:22 23:24 25:29 27:29 29:30 30:31 34:51 34:46 46:47 \
         48:51 48:49 49:50 50:51 51:52 55:123 55:64 64:65 66:123 66:70 70:123 \
         70:71 71:122 71:87 71:75 73:75 76:77 78:87 78:79 79:86 79:81 82:83 \
         84:86 86:87 88:89 90:122 90:91 91:121 91:106 91:92 92:105 92:97 95:97 \
         98:99 100:105 103:105 105:106 107:108 109:121 109:110 110:120 110:114 \
         115:116 117:120 120:121 121:122 122:123 123:124 125:126" ) );
    ( "declarations Strings",
      ( "a {\010  b: '';\010  c: '\\'hi\\'';\010}",
        true,
        false,
        "StyleSheet(RuleSet(TagSelector(TagName),Block(\"{\",Declaration(PropertyName,\":\",StringLiteral),\";\",Declaration(PropertyName,\":\",StringLiteral),\";\",\"}\")))",
        "0:29 0:29 0:1 0:1 2:29 2:3 6:11 6:7 7:8 9:11 11:12 15:26 15:16 16:17 \
         18:26 26:27 28:29" ) );
    ( "declarations URLs",
      ( "a {\010  b: url(http://something-else?foo=bar);\010}",
        true,
        false,
        "StyleSheet(RuleSet(TagSelector(TagName),Block(\"{\",Declaration(PropertyName,\":\",CallLiteral(CallTag,\"(\",ParenthesizedContent,\")\")),\";\",\"}\")))",
        "0:46 0:46 0:1 0:1 2:46 2:3 6:43 6:7 7:8 9:43 9:12 12:13 13:42 42:43 \
         43:44 45:46" ) );
    ( "declarations Important declarations",
      ( "a {\010  b: c !important;\010}",
        true,
        false,
        "StyleSheet(RuleSet(TagSelector(TagName),Block(\"{\",Declaration(PropertyName,\":\",ValueName,Important),\";\",\"}\")))",
        "0:24 0:24 0:1 0:1 2:24 2:3 6:21 6:7 7:8 9:10 11:21 21:22 23:24" ) );
    ( "declarations Comments right after numbers",
      ( "a {\010\009shape-outside: circle(20em/*=*/at 50% \
         50%);\010\009shape-outside: inset(1em, 1em, 1em, 1em);\010}",
        true,
        false,
        "StyleSheet(RuleSet(TagSelector(TagName),Block(\"{\",Declaration(PropertyName,\":\",CallExpression(Callee,ArgList(\"(\",NumberLiteral(Unit),Comment,ValueName,NumberLiteral(Unit),NumberLiteral(Unit),\")\"))),\";\",Declaration(PropertyName,\":\",CallExpression(Callee,ArgList(\"(\",NumberLiteral(Unit),\",\",NumberLiteral(Unit),\",\",NumberLiteral(Unit),\",\",NumberLiteral(Unit),\")\"))),\";\",\"}\")))",
        "0:93 0:93 0:1 0:1 2:93 2:3 5:47 5:18 18:19 20:47 20:26 26:47 26:27 \
         27:31 29:31 31:36 36:38 39:42 41:42 43:46 45:46 46:47 47:48 50:90 \
         50:63 63:64 65:90 65:70 70:90 70:71 71:74 72:74 74:75 76:79 77:79 \
         79:80 81:84 82:84 84:85 86:89 87:89 89:90 90:91 92:93" ) );
    ( "declarations Unfinished rule",
      ( "a { foo: 2",
        false,
        false,
        "StyleSheet(RuleSet(TagSelector(TagName),Block(\"{\",Declaration(PropertyName,\":\",NumberLiteral),\226\154\160)))",
        "0:10 0:10 0:1 0:1 2:10 2:3 4:10 4:7 7:8 9:10 10:10" ) );
    ( "declarations Variable names",
      ( "foo {\010  --my-variable: white;\010  color: var(--my-variable);\010}",
        true,
        false,
        "StyleSheet(RuleSet(TagSelector(TagName),Block(\"{\",Declaration(VariableName,\":\",ValueName),\";\",Declaration(PropertyName,\":\",CallExpression(Callee,ArgList(\"(\",VariableName,\")\"))),\";\",\"}\")))",
        "0:60 0:60 0:3 0:3 4:60 4:5 8:28 8:21 21:22 23:28 28:29 32:57 32:37 \
         37:38 39:57 39:42 42:57 42:43 43:56 56:57 57:58 59:60" ) );
    ( "sass Include",
      ( "nav ul {\010  @include horizontal-list;\010}",
        true,
        false,
        "StyleSheet(RuleSet(DescendantSelector(TagSelector(TagName),TagSelector(TagName)),Block(\"{\",IncludeStatement(include,ValueName,\";\"),\"}\")))",
        "0:38 0:38 0:6 0:3 0:3 4:6 4:6 7:38 7:8 11:36 11:19 20:35 35:36 37:38"
      ) );
    ( "sass Line comment",
      ( "foo { // blah\010  // Something\010  color: green;\010}",
        true,
        false,
        "StyleSheet(RuleSet(TagSelector(TagName),Block(\"{\",LineComment,LineComment,Declaration(PropertyName,\":\",ValueName),\";\",\"}\")))",
        "0:46 0:46 0:3 0:3 4:46 4:5 6:13 16:28 31:43 31:36 36:37 38:43 43:44 \
         45:46" ) );
    ( "sass Top level properties",
      ( "$color: red;",
        true,
        false,
        "StyleSheet(Declaration(SassVariableName,\":\",ValueName),\";\")",
        "0:12 0:11 0:6 6:7 8:11 11:12" ) );
    ( "sass Interpolation",
      ( "#{$prefix} {\010  border-#{$stuff}-#{$side}: #{$value};\010}",
        true,
        false,
        "StyleSheet(RuleSet(Interpolation(InterpolationStart,SassVariableName,InterpolationEnd),Block(\"{\",Declaration(Interpolation(InterpolationStart,SassVariableName,InterpolationContinue,SassVariableName,InterpolationEnd),\":\",Interpolation(InterpolationStart,SassVariableName,InterpolationEnd)),\";\",\"}\")))",
        "0:54 0:54 0:10 0:2 2:9 9:10 11:54 11:12 15:51 15:40 15:24 24:30 30:34 \
         34:39 39:40 40:41 42:51 42:44 44:50 50:51 51:52 53:54" ) );
    ( "sass Mixin",
      ( "@mixin reset-list {\010  padding: 0;\010}\010\010@mixin \
         horizontal-list {\010  @include reset-list;\010  li {\010    display: \
         inline-block;\010    margin: {\010      left: -2px;\010      right: \
         2em;\010    }\010  }\010}",
        true,
        false,
        "StyleSheet(MixinStatement(mixin,ValueName,Block(\"{\",Declaration(PropertyName,\":\",NumberLiteral),\";\",\"}\")),MixinStatement(mixin,ValueName,Block(\"{\",IncludeStatement(include,ValueName,\";\"),RuleSet(TagSelector(TagName),Block(\"{\",Declaration(PropertyName,\":\",ValueName),\";\",Declaration(PropertyName,\":\",Block(\"{\",Declaration(PropertyName,\":\",NumberLiteral(Unit)),\";\",Declaration(PropertyName,\":\",NumberLiteral(Unit)),\";\",\"}\")),\"}\")),\"}\")))",
        "0:180 0:35 0:6 7:17 18:35 18:19 22:32 22:29 29:30 31:32 32:33 34:35 \
         37:180 37:43 44:59 60:180 60:61 64:84 64:72 73:83 83:84 87:178 87:89 \
         87:89 90:178 90:91 96:117 96:103 103:104 105:117 117:118 123:174 \
         123:129 129:130 131:174 131:132 139:149 139:143 143:144 145:149 \
         147:149 149:150 157:167 157:162 162:163 164:167 165:167 167:168 \
         173:174 177:178 179:180" ) );
    ( "sass Forward",
      ( "@forward \"src/list\" hide list-reset, \
         $horizontal-list-gap;\010@forward \"module\" as m-*;",
        true,
        false,
        "StyleSheet(ForwardStatement(forward,StringLiteral,Keyword,ValueName,\",\",SassVariableName,\";\"),ForwardStatement(forward,StringLiteral,Keyword,ValueName,Star,\";\"))",
        "0:84 0:58 0:8 9:19 20:24 25:35 35:36 37:57 57:58 59:84 59:67 68:76 \
         77:79 80:82 82:83 83:84" ) );
    ( "sass At-root",
      ( "@mixin unify-parent($child) {\010  @at-root #{selector.unify(&, \
         $child)} {\010    @content;\010  }\010}\010\010.wrapper .field {\010  \
         @include unify-parent(\"input\") {\010    /* ... */\010  }\010  \
         @include unify-parent(\"select\") {\010    /* ... */\010  }\010}",
        true,
        false,
        "StyleSheet(MixinStatement(mixin,CallExpression(Callee,ArgList(\"(\",SassVariableName,\")\")),Block(\"{\",RootStatement(\"at-root\",Interpolation(InterpolationStart,NamespacedValue(ValueName,\".\",CallExpression(Callee,ArgList(\"(\",NestingSelector,\",\",SassVariableName,\")\"))),InterpolationEnd),Block(\"{\",AtRule(AtKeyword,\";\"),\"}\")),\"}\")),RuleSet(DescendantSelector(ClassSelector(\".\",ClassName),ClassSelector(\".\",ClassName)),Block(\"{\",IncludeStatement(include,CallExpression(Callee,ArgList(\"(\",StringLiteral,\")\")),Block(\"{\",Comment,\"}\")),IncludeStatement(include,CallExpression(Callee,ArgList(\"(\",StringLiteral,\")\")),Block(\"{\",Comment,\"}\")),\"}\")))",
        "0:219 0:91 0:6 7:27 7:19 19:27 19:20 20:26 26:27 28:91 28:29 32:89 \
         32:40 41:69 41:43 43:68 43:51 51:52 52:68 52:57 57:68 57:58 58:59 \
         59:60 61:67 67:68 68:69 70:89 70:71 76:85 76:84 84:85 88:89 90:91 \
         93:219 93:108 93:101 93:94 94:101 102:108 102:103 103:108 109:219 \
         109:110 113:163 113:121 122:143 122:134 134:143 134:135 135:142 \
         142:143 144:163 144:145 150:159 162:163 166:217 166:174 175:197 \
         175:187 187:197 187:188 188:196 196:197 198:217 198:199 204:213 \
         216:217 218:219" ) );
    ( "sass Query At-root",
      ( "@media print {\010  .page {\010    width: 8in;\010\010    @at-root \
         (without: media) {\010      color: #111;\010    }\010\010    @at-root \
         (with: rule) {\010      font-size: 1.2em;\010    }\010  }\010}",
        true,
        false,
        "StyleSheet(MediaStatement(media,KeywordQuery,Block(\"{\",RuleSet(ClassSelector(\".\",ClassName),Block(\"{\",Declaration(PropertyName,\":\",NumberLiteral(Unit)),\";\",RootStatement(\"at-root\",\"(\",Keyword,\":\",KeywordQuery,\")\",Block(\"{\",Declaration(PropertyName,\":\",ColorLiteral),\";\",\"}\")),RootStatement(\"at-root\",\"(\",Keyword,\":\",KeywordQuery,\")\",Block(\"{\",Declaration(PropertyName,\":\",NumberLiteral(Unit)),\";\",\"}\")),\"}\")),\"}\")))",
        "0:163 0:163 0:6 7:12 13:163 13:14 17:161 17:22 17:18 18:22 23:161 \
         23:24 29:39 29:34 34:35 36:39 37:39 39:40 46:98 46:54 55:56 56:63 \
         63:64 65:70 70:71 72:98 72:73 80:91 80:85 85:86 87:91 91:92 97:98 \
         104:157 104:112 113:114 114:118 118:119 120:124 124:125 126:157 \
         126:127 134:150 134:143 143:144 145:150 148:150 150:151 156:157 \
         160:161 162:163" ) );
    ( "sass Control flow",
      ( "@function pow($base, $exponent) {\010  $result: 1;\010  @for $_ from \
         1 through $exponent {\010    $result: $result * $base;\010  }\010  \
         @if $direction == up {\010    border-bottom-color: $color;\010  } \
         @else if $direction == right {\010    border-left-color: $color;\010  \
         } @else {\010    @error \"Unknown direction #{$direction}.\";\010  \
         }\010  @while $one and $two < 55 {\010    $result: 0;\010  }\010  \
         @return $result;\010}",
        true,
        false,
        "StyleSheet(MixinStatement(mixin,CallExpression(Callee,ArgList(\"(\",SassVariableName,\",\",SassVariableName,\")\")),Block(\"{\",Declaration(SassVariableName,\":\",NumberLiteral),\";\",ForStatement(ControlKeyword,SassVariableName,Keyword,NumberLiteral,Keyword,SassVariableName,Block(\"{\",Declaration(SassVariableName,\":\",BinaryExpression(SassVariableName,BinOp,SassVariableName)),\";\",\"}\")),IfStatement(ControlKeyword,BinaryExpression(SassVariableName,BinOp,ValueName),Block(\"{\",Declaration(PropertyName,\":\",SassVariableName),\";\",\"}\"),ControlKeyword,Keyword,BinaryExpression(SassVariableName,BinOp,ValueName),Block(\"{\",Declaration(PropertyName,\":\",SassVariableName),\";\",\"}\"),ControlKeyword,Block(\"{\",OutputStatement(ControlKeyword,StringLiteral,\";\"),\"}\")),WhileStatement(ControlKeyword,BinaryExpression(BinaryExpression(SassVariableName,LogicOp,SassVariableName),BinOp,NumberLiteral),Block(\"{\",Declaration(SassVariableName,\":\",NumberLiteral),\";\",\"}\")),OutputStatement(ControlKeyword,SassVariableName,\";\"),\"}\")))",
        "0:376 0:376 0:9 10:31 10:13 13:31 13:14 14:19 19:20 21:30 30:31 \
         32:376 32:33 36:46 36:43 43:44 45:46 46:47 50:118 50:54 55:57 58:62 \
         63:64 65:72 73:82 83:118 83:84 89:113 89:96 96:97 98:113 98:105 \
         106:107 108:113 113:114 117:118 121:305 121:124 125:141 125:135 \
         136:138 139:141 142:180 142:143 148:175 148:167 167:168 169:175 \
         175:176 179:180 181:186 187:189 190:209 190:200 201:203 204:209 \
         210:246 210:211 216:241 216:233 233:234 235:241 241:242 245:246 \
         247:252 253:305 253:254 259:301 259:265 266:300 300:301 304:305 \
         308:355 308:314 315:333 315:328 315:319 320:323 324:328 329:330 \
         331:333 334:355 334:335 340:350 340:347 347:348 349:350 350:351 \
         354:355 358:374 358:365 366:373 373:374 375:376" ) );
    ( "sass Indented ",
      ( "@mixin button-base()\010  @include typography(button)\010  @include \
         ripple-surface\010  @include ripple-radius-bounded\010\010  display: \
         inline-flex\010  position: relative\010  height: $button-height\010  \
         border: none\010  vertical-align: middle\010\010  &:hover\010    \
         cursor: pointer\010\010  &:disabled\010    color: \
         $mdc-button-disabled-ink-color\010    cursor: default\010    \
         pointer-events: none\010\010$i: 0",
        true,
        true,
        "StyleSheet(MixinStatement(mixin,CallExpression(Callee,ArgList(\"(\",\")\")),Block(IncludeStatement(include,CallExpression(Callee,ArgList(\"(\",ValueName,\")\"))),IncludeStatement(include,ValueName),IncludeStatement(include,ValueName),Declaration(PropertyName,\":\",ValueName),Declaration(PropertyName,\":\",ValueName),Declaration(PropertyName,\":\",SassVariableName),Declaration(PropertyName,\":\",ValueName),Declaration(PropertyName,\":\",ValueName),RuleSet(PseudoClassSelector(NestingSelector,\":\",PseudoClassName),Block(Declaration(PropertyName,\":\",ValueName))),RuleSet(PseudoClassSelector(NestingSelector,\":\",PseudoClassName),Block(Declaration(PropertyName,\":\",SassVariableName),Declaration(PropertyName,\":\",ValueName),Declaration(PropertyName,\":\",ValueName))))),Declaration(SassVariableName,\":\",NumberLiteral))",
        "0:358 0:352 0:6 7:20 7:18 18:20 18:19 19:20 20:352 23:51 23:31 32:50 \
         32:42 42:50 42:43 43:49 49:50 53:77 53:61 62:76 79:110 79:87 88:109 \
         113:133 113:120 120:121 122:133 136:154 136:144 144:145 146:154 \
         157:179 157:163 163:164 165:179 182:194 182:188 188:189 190:194 \
         197:219 197:211 211:212 213:219 223:251 223:230 223:224 224:225 \
         225:230 230:251 235:250 235:241 241:242 243:250 254:352 254:264 \
         254:255 255:256 256:264 264:352 269:306 269:274 274:275 276:306 \
         311:326 311:317 317:318 319:326 331:351 331:345 345:346 347:351 \
         353:358 353:355 355:356 357:358" ) );
    ( "sass Comments in indented ",
      ( "// Nothing\010p\010  /* blah\010     and more comment\010  color: \
         blue\010\010  // More comments\010  display: /* inline block */ none",
        true,
        true,
        "StyleSheet(LineComment,RuleSet(TagSelector(TagName),Block(Comment,Declaration(PropertyName,\":\",ValueName),LineComment,Declaration(PropertyName,\":\",Comment,ValueName))))",
        "0:113 0:10 11:113 11:12 11:12 12:113 15:44 47:58 47:52 52:53 54:58 \
         62:78 81:113 81:88 88:89 90:108 109:113" ) );
    ( "sass Indented mixin ",
      ( "=reset-list\010  margin: 0\010  padding: 0\010  list-style: \
         none\010\010=horizontal-list\010  +reset-list\010\010  li\010    \
         display: inline-block\010    margin:\010      left: -2px\010      \
         right: 2em\010\010nav ul\010  +horizontal-list",
        true,
        true,
        "StyleSheet(MixinStatement(IndentedMixin,ValueName,Block(Declaration(PropertyName,\":\",NumberLiteral),Declaration(PropertyName,\":\",NumberLiteral),Declaration(PropertyName,\":\",ValueName))),MixinStatement(IndentedMixin,ValueName,Block(IncludeStatement(IndentedInclude,ValueName),RuleSet(TagSelector(TagName),Block(Declaration(PropertyName,\":\",ValueName),Declaration(PropertyName,\":\",Block(Declaration(PropertyName,\":\",NumberLiteral(Unit)),Declaration(PropertyName,\":\",NumberLiteral(Unit)))))))),RuleSet(DescendantSelector(TagSelector(TagName),TagSelector(TagName)),Block(IncludeStatement(IndentedInclude,ValueName))))",
        "0:192 0:56 0:1 1:11 11:56 14:23 14:20 20:21 22:23 26:36 26:33 33:34 \
         35:36 39:55 39:49 49:50 51:55 57:166 57:58 58:73 73:166 76:88 76:77 \
         77:87 91:166 91:93 91:93 93:166 98:119 98:105 105:106 107:119 124:166 \
         124:130 130:131 131:166 138:148 138:142 142:143 144:148 146:148 \
         155:165 155:160 160:161 162:165 163:165 167:192 167:173 167:170 \
         167:170 171:173 171:173 173:192 176:192 176:177 177:192" ) );
    ( "sass Use",
      ( "@use 'foundation/code';\010@use \"module\" as m;\010@use \"module\" \
         as *;\010@use 'library' with (\010  $black: #222,\010  \
         $border-radius: 0.1rem\010);",
        true,
        false,
        "StyleSheet(UseStatement(use,StringLiteral,\";\"),UseStatement(use,StringLiteral,Keyword,ValueName,\";\"),UseStatement(use,StringLiteral,Keyword,Star,\";\"),UseStatement(use,StringLiteral,Keyword,ArgList(\"(\",SassVariableName,\":\",ColorLiteral,\",\",SassVariableName,\":\",NumberLiteral(Unit),\")\"),\";\"))",
        "0:129 0:23 0:4 5:22 22:23 24:43 24:28 29:37 38:40 41:42 42:43 44:63 \
         44:48 49:57 58:60 61:62 62:63 64:129 64:68 69:78 79:83 84:128 84:85 \
         88:94 94:95 96:100 100:101 104:118 118:119 120:126 123:126 127:128 \
         128:129" ) );
    ( "sass Map declaration",
      ( "$units: (\010  \"px\": 1px,\010  \"rem\": 1rem,\010  \"%\": 1%,\010  \
         \"em\": 1em,\010);",
        true,
        false,
        "StyleSheet(Declaration(SassVariableName,\":\",Map(\"(\",StringLiteral,\":\",NumberLiteral(Unit),\",\",StringLiteral,\":\",NumberLiteral(Unit),\",\",StringLiteral,\":\",NumberLiteral(Unit),\",\",StringLiteral,\":\",NumberLiteral(Unit),\",\",\")\")),\";\")",
        "0:64 0:63 0:6 6:7 8:63 8:9 12:16 16:17 18:21 19:21 21:22 25:30 30:31 \
         32:36 33:36 36:37 40:43 43:44 45:47 46:47 47:48 51:55 55:56 57:60 \
         58:60 60:61 62:63 63:64" ) );
    ( "sass Map declaration on a single line",
      ( "$units: (\"px\": 1px, \"rem\": 1rem, \"%\": 1%, \"em\": 1em);",
        true,
        false,
        "StyleSheet(Declaration(SassVariableName,\":\",Map(\"(\",StringLiteral,\":\",NumberLiteral(Unit),\",\",StringLiteral,\":\",NumberLiteral(Unit),\",\",StringLiteral,\":\",NumberLiteral(Unit),\",\",StringLiteral,\":\",NumberLiteral(Unit),\")\")),\";\")",
        "0:53 0:52 0:6 6:7 8:52 8:9 9:13 13:14 15:18 16:18 18:19 20:25 25:26 \
         27:31 28:31 31:32 33:36 36:37 38:40 39:40 40:41 42:46 46:47 48:51 \
         49:51 51:52 52:53" ) );
    ( "sass Map of maps",
      ( "$text-styles: (\010    \"title\": (\010        \"small-screen\": \
         (\010            \"font-size\": $small-font-size,\010            \
         \"line-height\": $small-line-height,\010            \"font-weight\": \
         $small-font-weight,\010        ),\010        \"large-screen\": \
         (\010            \"font-size\": $base-font-size,\010            \
         \"line-height\": $base-line-height,\010            \"font-weight\": \
         $base-font-weight,\010        )\010    )\010);",
        true,
        false,
        "StyleSheet(Declaration(SassVariableName,\":\",Map(\"(\",StringLiteral,\":\",Map(\"(\",StringLiteral,\":\",Map(\"(\",StringLiteral,\":\",SassVariableName,\",\",StringLiteral,\":\",SassVariableName,\",\",StringLiteral,\":\",SassVariableName,\",\",\")\"),\",\",StringLiteral,\":\",Map(\"(\",StringLiteral,\":\",SassVariableName,\",\",StringLiteral,\":\",SassVariableName,\",\",StringLiteral,\":\",SassVariableName,\",\",\")\"),\")\"),\")\")),\";\")",
        "0:383 0:382 0:12 12:13 14:382 14:15 20:27 27:28 29:380 29:30 39:53 \
         53:54 55:203 55:56 69:80 80:81 82:98 98:99 112:125 125:126 127:145 \
         145:146 159:172 172:173 174:192 192:193 202:203 203:204 213:227 \
         227:228 229:374 229:230 243:254 254:255 256:271 271:272 285:298 \
         298:299 300:317 317:318 331:344 344:345 346:363 363:364 373:374 \
         379:380 381:382 382:383" ) );
    ( "selector Universal selectors",
      ( "* {}",
        true,
        false,
        "StyleSheet(RuleSet(UniversalSelector,Block(\"{\",\"}\")))",
        "0:4 0:4 0:1 2:4 2:3 3:4" ) );
    ( "selector Type selectors",
      ( "div, span {}\010h1, h2, h3, h4 {}",
        true,
        false,
        "StyleSheet(RuleSet(TagSelector(TagName),\",\",TagSelector(TagName),Block(\"{\",\"}\")),RuleSet(TagSelector(TagName),\",\",TagSelector(TagName),\",\",TagSelector(TagName),\",\",TagSelector(TagName),Block(\"{\",\"}\")))",
        "0:30 0:12 0:3 0:3 3:4 5:9 5:9 10:12 10:11 11:12 13:30 13:15 13:15 \
         15:16 17:19 17:19 19:20 21:23 21:23 23:24 25:27 25:27 28:30 28:29 \
         29:30" ) );
    ( "selector Class selectors",
      ( ".class-a {}\010div.class-b, .class-c.class-d {}",
        true,
        false,
        "StyleSheet(RuleSet(ClassSelector(\".\",ClassName),Block(\"{\",\"}\")),RuleSet(ClassSelector(TagSelector(TagName),\".\",ClassName),\",\",ClassSelector(ClassSelector(\".\",ClassName),\".\",ClassName),Block(\"{\",\"}\")))",
        "0:44 0:11 0:8 0:1 1:8 9:11 9:10 10:11 12:44 12:23 12:15 12:15 15:16 \
         16:23 23:24 25:41 25:33 25:26 26:33 33:34 34:41 42:44 42:43 43:44" ) );
    ( "selector Id selectors",
      ( "#some-id, a#another-id {}",
        true,
        false,
        "StyleSheet(RuleSet(IdSelector(\"#\",IdName),\",\",IdSelector(TagSelector(TagName),\"#\",IdName),Block(\"{\",\"}\")))",
        "0:25 0:25 0:8 0:1 1:8 8:9 10:22 10:11 10:11 11:12 12:22 23:25 23:24 \
         24:25" ) );
    ( "selector Attribute selectors",
      ( "[a] {}\010[b=c] {}\010[d~=e] {}\010a[b] {}",
        true,
        false,
        "StyleSheet(RuleSet(AttributeSelector(\"[\",AttributeName,\"]\"),Block(\"{\",\"}\")),RuleSet(AttributeSelector(\"[\",AttributeName,MatchOp,ValueName,\"]\"),Block(\"{\",\"}\")),RuleSet(AttributeSelector(\"[\",AttributeName,MatchOp,ValueName,\"]\"),Block(\"{\",\"}\")),RuleSet(AttributeSelector(TagSelector(TagName),\"[\",AttributeName,\"]\"),Block(\"{\",\"}\")))",
        "0:33 0:6 0:3 0:1 1:2 2:3 4:6 4:5 5:6 7:15 7:12 7:8 8:9 9:10 10:11 \
         11:12 13:15 13:14 14:15 16:25 16:22 16:17 17:18 18:20 20:21 21:22 \
         23:25 23:24 24:25 26:33 26:30 26:27 26:27 27:28 28:29 29:30 31:33 \
         31:32 32:33" ) );
    ( "selector Pseudo-class selectors",
      ( "a:hover {}\010:nth-child(2) {}",
        true,
        false,
        "StyleSheet(RuleSet(PseudoClassSelector(TagSelector(TagName),\":\",PseudoClassName),Block(\"{\",\"}\")),RuleSet(PseudoClassSelector(\":\",PseudoClassName,ArgList(\"(\",NumberLiteral,\")\")),Block(\"{\",\"}\")))",
        "0:27 0:10 0:7 0:1 0:1 1:2 2:7 8:10 8:9 9:10 11:27 11:24 11:12 12:21 \
         21:24 21:22 22:23 23:24 25:27 25:26 26:27" ) );
    ( "selector Pseudo-element selectors",
      ( "a::first-line {}",
        true,
        false,
        "StyleSheet(RuleSet(PseudoClassSelector(TagSelector(TagName),\"::\",PseudoClassName),Block(\"{\",\"}\")))",
        "0:16 0:16 0:13 0:1 0:1 1:3 3:13 14:16 14:15 15:16" ) );
    ( "selector Child selectors",
      ( "a > b {}\010c > d > e {}",
        true,
        false,
        "StyleSheet(RuleSet(ChildSelector(TagSelector(TagName),ChildOp,TagSelector(TagName)),Block(\"{\",\"}\")),RuleSet(ChildSelector(ChildSelector(TagSelector(TagName),ChildOp,TagSelector(TagName)),ChildOp,TagSelector(TagName)),Block(\"{\",\"}\")))",
        "0:21 0:8 0:5 0:1 0:1 2:3 4:5 4:5 6:8 6:7 7:8 9:21 9:18 9:14 9:10 9:10 \
         11:12 13:14 13:14 15:16 17:18 17:18 19:21 19:20 20:21" ) );
    ( "selector Descendant selectors",
      ( "a b {}\010c d e {}",
        true,
        false,
        "StyleSheet(RuleSet(DescendantSelector(TagSelector(TagName),TagSelector(TagName)),Block(\"{\",\"}\")),RuleSet(DescendantSelector(DescendantSelector(TagSelector(TagName),TagSelector(TagName)),TagSelector(TagName)),Block(\"{\",\"}\")))",
        "0:15 0:6 0:3 0:1 0:1 2:3 2:3 4:6 4:5 5:6 7:15 7:12 7:10 7:8 7:8 9:10 \
         9:10 11:12 11:12 13:15 13:14 14:15" ) );
    ( "selector Nesting selectors",
      ( "a {\010  &.b {}\010  & c {}\010  & > d {}\010}",
        true,
        false,
        "StyleSheet(RuleSet(TagSelector(TagName),Block(\"{\",RuleSet(ClassSelector(NestingSelector,\".\",ClassName),Block(\"{\",\"}\")),RuleSet(DescendantSelector(NestingSelector,TagSelector(TagName)),Block(\"{\",\"}\")),RuleSet(ChildSelector(NestingSelector,ChildOp,TagSelector(TagName)),Block(\"{\",\"}\")),\"}\")))",
        "0:34 0:34 0:1 0:1 2:34 2:3 6:12 6:9 6:7 7:8 8:9 10:12 10:11 11:12 \
         15:21 15:18 15:16 17:18 17:18 19:21 19:20 20:21 24:32 24:29 24:25 \
         26:27 28:29 28:29 30:32 30:31 31:32 33:34" ) );
    ( "selector Sibling selectors",
      ( "a.b ~ c.d {}\010.e.f + .g.h {}",
        true,
        false,
        "StyleSheet(RuleSet(SiblingSelector(ClassSelector(TagSelector(TagName),\".\",ClassName),SiblingOp,ClassSelector(TagSelector(TagName),\".\",ClassName)),Block(\"{\",\"}\")),RuleSet(SiblingSelector(ClassSelector(ClassSelector(\".\",ClassName),\".\",ClassName),SiblingOp,ClassSelector(ClassSelector(\".\",ClassName),\".\",ClassName)),Block(\"{\",\"}\")))",
        "0:27 0:12 0:9 0:3 0:1 0:1 1:2 2:3 4:5 6:9 6:7 6:7 7:8 8:9 10:12 10:11 \
         11:12 13:27 13:24 13:17 13:15 13:14 14:15 15:16 16:17 18:19 20:24 \
         20:22 20:21 21:22 22:23 23:24 25:27 25:26 26:27" ) );
    ( "selector The :not selector",
      ( "a:not(:hover) {}\010.b:not(c > .d) {}",
        true,
        false,
        "StyleSheet(RuleSet(PseudoClassSelector(TagSelector(TagName),\":\",PseudoClassName,ArgList(\"(\",PseudoClassSelector(\":\",PseudoClassName),\")\")),Block(\"{\",\"}\")),RuleSet(PseudoClassSelector(ClassSelector(\".\",ClassName),\":\",PseudoClassName,ArgList(\"(\",ChildSelector(TagSelector(TagName),ChildOp,ClassSelector(\".\",ClassName)),\")\")),Block(\"{\",\"}\")))",
        "0:34 0:16 0:13 0:1 0:1 1:2 2:5 5:13 5:6 6:12 6:7 7:12 12:13 14:16 \
         14:15 15:16 17:34 17:31 17:19 17:18 18:19 19:20 20:23 23:31 23:24 \
         24:30 24:25 24:25 26:27 28:30 28:29 29:30 30:31 32:34 32:33 33:34" ) );
    ( "selector Suffixed Outer",
      ( ".foo {\010  &__bar {\010  }\010}",
        true,
        false,
        "StyleSheet(RuleSet(ClassSelector(\".\",ClassName),Block(\"{\",RuleSet(SuffixedSelector(NestingSelector,Suffix),Block(\"{\",\"}\")),\"}\")))",
        "0:23 0:23 0:4 0:1 1:4 5:23 5:6 9:21 9:15 9:10 10:15 16:21 16:17 20:21 \
         22:23" ) );
    ( "selector NestingSelector after selector",
      ( ".foo {\010  .bar & {\010  }\010}",
        true,
        false,
        "StyleSheet(RuleSet(ClassSelector(\".\",ClassName),Block(\"{\",RuleSet(DescendantSelector(ClassSelector(\".\",ClassName),NestingSelector),Block(\"{\",\"}\")),\"}\")))",
        "0:23 0:23 0:4 0:1 1:4 5:23 5:6 9:21 9:15 9:13 9:10 10:13 14:15 16:21 \
         16:17 20:21 22:23" ) );
    ( "selector Placeholder selector",
      ( "%theme-button {}",
        true,
        false,
        "StyleSheet(RuleSet(PlaceholderSelector(ClassName),Block(\"{\",\"}\")))",
        "0:16 0:16 0:13 1:13 14:16 14:15 15:16" ) );
    ( "selector Placeholder selector after class selector",
      ( ".primary-button, %theme-button {}",
        true,
        false,
        "StyleSheet(RuleSet(ClassSelector(\".\",ClassName),\",\",PlaceholderSelector(ClassName),Block(\"{\",\"}\")))",
        "0:33 0:33 0:15 0:1 1:15 15:16 17:30 18:30 31:33 31:32 32:33" ) );
    ( "statements Empty stylesheets",
      ("/* Just a comment */", true, false, "StyleSheet(Comment)", "0:20 0:20")
    );
    ( "statements Import statements",
      ( "@import url(\"fineprint.css\") print;\010@import url(\"bluish.css\") \
         speech;\010@import 'custom.css';\010@import \
         url(\"chrome://communicator/skin/\");\010@import \"common.css\" \
         screen;",
        true,
        false,
        "StyleSheet(ImportStatement(import,CallLiteral(CallTag,\"(\",StringLiteral,\")\"),KeywordQuery,\";\"),ImportStatement(import,CallLiteral(CallTag,\"(\",StringLiteral,\")\"),KeywordQuery,\";\"),ImportStatement(import,StringLiteral,\";\"),ImportStatement(import,CallLiteral(CallTag,\"(\",StringLiteral,\")\"),\";\"),ImportStatement(import,StringLiteral,KeywordQuery,\";\"))",
        "0:164 0:35 0:7 8:28 8:11 11:12 12:27 27:28 29:34 34:35 36:69 36:43 \
         44:61 44:47 47:48 48:60 60:61 62:68 68:69 70:91 70:77 78:90 90:91 \
         92:135 92:99 100:134 100:103 103:104 104:133 133:134 134:135 136:164 \
         136:143 144:156 157:163 163:164" ) );
    ( "statements Namespace statements",
      ( "/* Default namespace */\010@namespace \
         url(XML-namespace-URL);\010@namespace \
         \"XML-namespace-URL\";\010@namespace \
         url(http://www.w3.org/1999/xhtml);\010@namespace svg \
         url(http://www.w3.org/2000/svg);\010\010/* Prefixed namespace \
         */\010@namespace prefix url(XML-namespace-URL);\010@namespace prefix \
         \"XML-namespace-URL\";",
        true,
        false,
        "StyleSheet(Comment,NamespaceStatement(namespace,CallLiteral(CallTag,\"(\",ParenthesizedContent,\")\"),\";\"),NamespaceStatement(namespace,StringLiteral,\";\"),NamespaceStatement(namespace,CallLiteral(CallTag,\"(\",ParenthesizedContent,\")\"),\";\"),NamespaceStatement(namespace,NamespaceName,CallLiteral(CallTag,\"(\",ParenthesizedContent,\")\"),\";\"),Comment,NamespaceStatement(namespace,NamespaceName,CallLiteral(CallTag,\"(\",ParenthesizedContent,\")\"),\";\"),NamespaceStatement(namespace,NamespaceName,StringLiteral,\";\"))",
        "0:291 0:23 24:58 24:34 35:57 35:38 38:39 39:56 56:57 57:58 59:90 \
         59:69 70:89 89:90 91:136 91:101 102:135 102:105 105:106 106:134 \
         134:135 135:136 137:184 137:147 148:151 152:183 152:155 155:156 \
         156:182 182:183 183:184 186:210 211:252 211:221 222:228 229:251 \
         229:232 232:233 233:250 250:251 251:252 253:291 253:263 264:270 \
         271:290 290:291" ) );
    ( "statements Keyframes statements",
      ( "@keyframes important1 {\010  from { margin-top: 50px; }\010  50%  { \
         margin-top: 150px !important; } /* ignored */\010  to   { margin-top: \
         100px; }\010}",
        true,
        false,
        "StyleSheet(KeyframesStatement(keyframes,KeyframeName,KeyframeList(\"{\",KeyframeSelector(KeyframeRangeName),Block(\"{\",Declaration(PropertyName,\":\",NumberLiteral(Unit)),\";\",\"}\"),KeyframeSelector(NumberLiteral(Unit)),Block(\"{\",Declaration(PropertyName,\":\",NumberLiteral(Unit),Important),\";\",\"}\"),Comment,KeyframeSelector(KeyframeRangeName),Block(\"{\",Declaration(PropertyName,\":\",NumberLiteral(Unit)),\";\",\"}\"),\"}\")))",
        "0:139 0:139 0:10 11:21 22:139 22:23 26:30 26:30 31:52 31:32 33:49 \
         33:43 43:44 45:49 47:49 49:50 51:52 55:58 55:58 57:58 60:93 60:61 \
         62:90 62:72 72:73 74:79 77:79 80:90 90:91 92:93 94:107 110:112 \
         110:112 115:137 115:116 117:134 117:127 127:128 129:134 132:134 \
         134:135 136:137 138:139" ) );
    ( "statements Media statements",
      ( "@media screen and (min-width: 30em) and (orientation: landscape) \
         {}\010@media (min-height: 680px), screen and (orientation: portrait) \
         {}\010@media not all and (monochrome) {}\010@media only screen {}",
        true,
        false,
        "StyleSheet(MediaStatement(media,BinaryQuery(BinaryQuery(KeywordQuery,LogicOp,FeatureQuery(\"(\",FeatureName,\":\",NumberLiteral(Unit),\")\")),LogicOp,FeatureQuery(\"(\",FeatureName,\":\",ValueName,\")\")),Block(\"{\",\"}\")),MediaStatement(media,FeatureQuery(\"(\",FeatureName,\":\",NumberLiteral(Unit),\")\"),\",\",BinaryQuery(KeywordQuery,LogicOp,FeatureQuery(\"(\",FeatureName,\":\",ValueName,\")\")),Block(\"{\",\"}\")),MediaStatement(media,UnaryQuery(LogicOp,BinaryQuery(KeywordQuery,LogicOp,ParenthesizedQuery(\"(\",KeywordQuery,\")\"))),Block(\"{\",\"}\")),MediaStatement(media,UnaryQuery(LogicOp,KeywordQuery),Block(\"{\",\"}\")))",
        "0:190 0:67 0:6 7:64 7:35 7:13 14:17 18:35 18:19 19:28 28:29 30:34 \
         32:34 34:35 36:39 40:64 40:41 41:52 52:53 54:63 63:64 65:67 65:66 \
         66:67 68:133 68:74 75:94 75:76 76:86 86:87 88:93 91:93 93:94 94:95 \
         96:130 96:102 103:106 107:130 107:108 108:119 119:120 121:129 129:130 \
         131:133 131:132 132:133 134:168 134:140 141:165 141:144 145:165 \
         145:148 149:152 153:165 153:154 154:164 164:165 166:168 166:167 \
         167:168 169:190 169:175 176:187 176:180 181:187 188:190 188:189 \
         189:190" ) );
    ( "statements Supports statements",
      ( "@supports (animation-name: test) {\010  div { animation-name: test; \
         }\010}\010@supports (transform-style: preserve) or \
         (-moz-transform-style: preserve) {}\010@supports not \
         ((text-align-last: justify) or (-moz-text-align-last: justify)) \
         {}\010@supports not selector(:matches(a, b)) {}",
        true,
        false,
        "StyleSheet(SupportsStatement(supports,FeatureQuery(\"(\",FeatureName,\":\",ValueName,\")\"),Block(\"{\",RuleSet(TagSelector(TagName),Block(\"{\",Declaration(PropertyName,\":\",ValueName),\";\",\"}\")),\"}\")),SupportsStatement(supports,BinaryQuery(FeatureQuery(\"(\",FeatureName,\":\",ValueName,\")\"),LogicOp,FeatureQuery(\"(\",FeatureName,\":\",ValueName,\")\")),Block(\"{\",\"}\")),SupportsStatement(supports,UnaryQuery(LogicOp,ParenthesizedQuery(\"(\",BinaryQuery(FeatureQuery(\"(\",FeatureName,\":\",ValueName,\")\"),LogicOp,FeatureQuery(\"(\",FeatureName,\":\",ValueName,\")\")),\")\")),Block(\"{\",\"}\")),SupportsStatement(supports,UnaryQuery(LogicOp,SelectorQuery(selector,\"(\",PseudoClassSelector(\":\",PseudoClassName,ArgList(\"(\",TagSelector(TagName),\",\",TagSelector(TagName),\")\")),\")\")),Block(\"{\",\"}\")))",
        "0:268 0:68 0:9 10:32 10:11 11:25 25:26 27:31 31:32 33:68 33:34 37:66 \
         37:40 37:40 41:66 41:42 43:63 43:57 57:58 59:63 63:64 65:66 67:68 \
         69:145 69:78 79:142 79:106 79:80 80:95 95:96 97:105 105:106 107:109 \
         110:142 110:111 111:131 131:132 133:141 141:142 143:145 143:144 \
         144:145 146:226 146:155 156:223 156:159 160:223 160:161 161:222 \
         161:187 161:162 162:177 177:178 179:186 186:187 188:190 191:222 \
         191:192 192:212 212:213 214:221 221:222 222:223 224:226 224:225 \
         225:226 227:268 227:236 237:265 237:240 241:265 241:249 249:250 \
         250:264 250:251 251:258 258:264 258:259 259:260 259:260 260:261 \
         262:263 262:263 263:264 264:265 266:268 266:267 267:268" ) );
    ( "statements Charset statements",
      ( "@charset \"utf-8\";",
        true,
        false,
        "StyleSheet(CharsetStatement(charset,StringLiteral,\";\"))",
        "0:17 0:17 0:8 9:16 16:17" ) );
    ( "statements Other at-statements",
      ( "@font-face {\010  font-family: \"Open Sans\";\010  src: url(\"/a\") \
         format(\"woff2\"), url(\"/b/c\") format(\"woff\");\010}",
        true,
        false,
        "StyleSheet(AtRule(AtKeyword,Block(\"{\",Declaration(PropertyName,\":\",StringLiteral),\";\",Declaration(PropertyName,\":\",CallLiteral(CallTag,\"(\",StringLiteral,\")\"),CallExpression(Callee,ArgList(\"(\",StringLiteral,\")\")),\",\",CallLiteral(CallTag,\"(\",StringLiteral,\")\"),CallExpression(Callee,ArgList(\"(\",StringLiteral,\")\"))),\";\",\"}\")))",
        "0:104 0:104 0:10 11:104 11:12 15:39 15:26 26:27 28:39 39:40 43:101 \
         43:46 46:47 48:57 48:51 51:52 52:56 56:57 58:73 58:64 64:73 64:65 \
         65:72 72:73 73:74 75:86 75:78 78:79 79:85 85:86 87:101 87:93 93:101 \
         93:94 94:100 100:101 101:102 103:104" ) );
  ]

let reference_cases =
  [
    ( "SCSS UTF-16 spans in selectors, strings, and comments",
      ( ".\240\159\152\128 { content: '\206\187\240\159\152\128'; } // \
         \240\159\152\128",
        true,
        false,
        "StyleSheet(RuleSet(ClassSelector(\".\",ClassName),Block(\"{\",Declaration(PropertyName,\":\",StringLiteral),\";\",\"}\")),LineComment)",
        "0:29 0:23 0:3 0:1 1:3 4:23 4:5 6:20 6:13 13:14 15:20 20:21 22:23 24:29"
      ) );
    ( "Indented Sass UTF-16 spans and interpolation",
      ( "$name: blue\010#{$name}-#{$name}end\010  content: \
         '\240\159\152\128'\010",
        true,
        true,
        "StyleSheet(Declaration(SassVariableName,\":\",ValueName),RuleSet(Interpolation(InterpolationStart,SassVariableName,InterpolationContinue,SassVariableName,InterpolationEnd),Block(Declaration(PropertyName,\":\",StringLiteral))))",
        "0:49 0:11 0:5 5:6 7:11 12:49 12:32 12:14 14:19 19:23 23:28 28:32 \
         32:49 35:48 35:42 42:43 44:48" ) );
    ( "Indented Sass recovery after removing a nested indent",
      ( ".outer\010  color: '\240\159\152\128'\010  & .inner\010  width: \
         2px\010  margin: 1px\010",
        false,
        true,
        "StyleSheet(RuleSet(ClassSelector(\".\",ClassName),Block(Declaration(PropertyName,\":\",StringLiteral),RuleSet(DescendantSelector(NestingSelector,ClassSelector(\".\",ClassName)),Block(\226\154\160)),Declaration(PropertyName,\":\",NumberLiteral(Unit)),Declaration(PropertyName,\":\",NumberLiteral(Unit)))))",
        "0:59 0:59 0:6 0:1 1:6 6:59 9:20 9:14 14:15 16:20 23:34 23:31 23:24 \
         25:31 25:26 26:31 31:34 34:34 34:44 34:39 39:40 41:44 42:44 47:58 \
         47:53 53:54 55:58 56:58" ) );
  ]
