(* From the pinned @lezer/css test suite at 78087d942b033f4e5979ca12dfbea76ea2b881a5.
   Copyright (C) 2018 by Marijn Haverbeke and others. See LICENSE. *)

let upstream_cases =
  [
    ( "declarations Function calls",
      ( "a {\010  color: rgba(0, 255, 0, 0.5);\010}",
        true,
        "StyleSheet(RuleSet(TagSelector(TagName),Block(\"{\",Declaration(PropertyName,\":\",CallExpression(Callee,ArgList(\"(\",NumberLiteral,\",\",NumberLiteral,\",\",NumberLiteral,\",\",NumberLiteral,\")\"))),\";\",\"}\")))",
        "0:36 0:36 0:1 0:1 2:36 2:3 6:33 6:11 11:12 13:33 13:17 17:33 17:18 \
         18:19 19:20 21:24 24:25 26:27 27:28 29:32 32:33 33:34 35:36" ) );
    ( "declarations Calls where each argument has multiple values",
      ( "div {\010  background: repeating-linear-gradient(red, orange \
         50px);\010  clip-path: polygon(50% 0%, 60% 40%, 100% 50%, 60% 60%, \
         50% 100%, 40% 60%, 0% 50%, 40% 40%)\010}",
        true,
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
      ( "a {\010  b: #fafd04;\010  c: #fafd0401;\010  d: #000;\010  e: \
         #4321;\010}",
        true,
        "StyleSheet(RuleSet(TagSelector(TagName),Block(\"{\",Declaration(PropertyName,\":\",ColorLiteral),\";\",Declaration(PropertyName,\":\",ColorLiteral),\";\",Declaration(PropertyName,\":\",ColorLiteral),\";\",Declaration(PropertyName,\":\",ColorLiteral),\";\",\"}\")))",
        "0:58 0:58 0:1 0:1 2:58 2:3 6:16 6:7 7:8 9:16 16:17 20:32 20:21 21:22 \
         23:32 32:33 36:43 36:37 37:38 39:43 43:44 47:55 47:48 48:49 50:55 \
         55:56 57:58" ) );
    ( "declarations Numbers",
      ( "a {\010  b: 0.5%;\010  c: 5em;\010  margin: 10E3px;\010  margin: \
         -456.8px;\010  margin: -0.0px;\010}",
        true,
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
        "StyleSheet(RuleSet(TagSelector(TagName),Block(\"{\",Declaration(PropertyName,\":\",StringLiteral),\";\",Declaration(PropertyName,\":\",StringLiteral),\";\",\"}\")))",
        "0:29 0:29 0:1 0:1 2:29 2:3 6:11 6:7 7:8 9:11 11:12 15:26 15:16 16:17 \
         18:26 26:27 28:29" ) );
    ( "declarations URLs",
      ( "a {\010  b: url(http://something-else?foo=bar);\010  c: url();\010}",
        true,
        "StyleSheet(RuleSet(TagSelector(TagName),Block(\"{\",Declaration(PropertyName,\":\",CallLiteral(CallTag,\"(\",ParenthesizedContent,\")\")),\";\",Declaration(PropertyName,\":\",CallLiteral(CallTag,\"(\",\")\")),\";\",\"}\")))",
        "0:58 0:58 0:1 0:1 2:58 2:3 6:43 6:7 7:8 9:43 9:12 12:13 13:42 42:43 \
         43:44 47:55 47:48 48:49 50:55 50:53 53:54 54:55 55:56 57:58" ) );
    ( "declarations Important declarations",
      ( "a {\010  b: c !important;\010  d: e ! /* foo */ important;\010}",
        true,
        "StyleSheet(RuleSet(TagSelector(TagName),Block(\"{\",Declaration(PropertyName,\":\",ValueName,Important),\";\",Declaration(PropertyName,\":\",ValueName,Important(Comment)),\";\",\"}\")))",
        "0:54 0:54 0:1 0:1 2:54 2:3 6:21 6:7 7:8 9:10 11:21 21:22 25:51 25:26 \
         26:27 28:29 30:51 32:41 51:52 53:54" ) );
    ( "declarations Comments right after numbers",
      ( "a {\010\009shape-outside: circle(20em/*=*/at 50% \
         50%);\010\009shape-outside: inset(1em, 1em, 1em, 1em);\010}",
        true,
        "StyleSheet(RuleSet(TagSelector(TagName),Block(\"{\",Declaration(PropertyName,\":\",CallExpression(Callee,ArgList(\"(\",NumberLiteral(Unit),Comment,ValueName,NumberLiteral(Unit),NumberLiteral(Unit),\")\"))),\";\",Declaration(PropertyName,\":\",CallExpression(Callee,ArgList(\"(\",NumberLiteral(Unit),\",\",NumberLiteral(Unit),\",\",NumberLiteral(Unit),\",\",NumberLiteral(Unit),\")\"))),\";\",\"}\")))",
        "0:93 0:93 0:1 0:1 2:93 2:3 5:47 5:18 18:19 20:47 20:26 26:47 26:27 \
         27:31 29:31 31:36 36:38 39:42 41:42 43:46 45:46 46:47 47:48 50:90 \
         50:63 63:64 65:90 65:70 70:90 70:71 71:74 72:74 74:75 76:79 77:79 \
         79:80 81:84 82:84 84:85 86:89 87:89 89:90 90:91 92:93" ) );
    ( "declarations Unfinished rule",
      ( "a { foo: 2",
        false,
        "StyleSheet(RuleSet(TagSelector(TagName),Block(\"{\",Declaration(PropertyName,\":\",NumberLiteral),\226\154\160)))",
        "0:10 0:10 0:1 0:1 2:10 2:3 4:10 4:7 7:8 9:10 10:10" ) );
    ( "declarations Variable names",
      ( "foo {\010  --my-variable: white;\010  color: var(--my-variable);\010  \
         ---other-var: blue;\010}",
        true,
        "StyleSheet(RuleSet(TagSelector(TagName),Block(\"{\",Declaration(VariableName,\":\",ValueName),\";\",Declaration(PropertyName,\":\",CallExpression(Callee,ArgList(\"(\",VariableName,\")\"))),\";\",Declaration(VariableName,\":\",ValueName),\";\",\"}\")))",
        "0:82 0:82 0:3 0:3 4:82 4:5 8:28 8:21 21:22 23:28 28:29 32:57 32:37 \
         37:38 39:57 39:42 42:57 42:43 43:56 56:57 57:58 61:79 61:73 73:74 \
         75:79 79:80 81:82" ) );
    ( "declarations Trailing comma",
      ( "div { color: var(--c,) }",
        true,
        "StyleSheet(RuleSet(TagSelector(TagName),Block(\"{\",Declaration(PropertyName,\":\",CallExpression(Callee,ArgList(\"(\",VariableName,\",\",\")\"))),\"}\")))",
        "0:24 0:24 0:3 0:3 4:24 4:5 6:22 6:11 11:12 13:22 13:16 16:22 16:17 \
         17:20 20:21 21:22 23:24" ) );
    ( "declarations Space before colon",
      ( "div {\010  color : red;\010  .x :active {\010    color : blue;\010  \
         }\010}",
        true,
        "StyleSheet(RuleSet(TagSelector(TagName),Block(\"{\",Declaration(PropertyName,\":\",ValueName),\";\",RuleSet(DescendantSelector(ClassSelector(\".\",ClassName),PseudoClassSelector(\":\",PseudoClassName)),Block(\"{\",Declaration(PropertyName,\":\",ValueName),\";\",\"}\")),\"}\")))",
        "0:59 0:59 0:3 0:3 4:59 4:5 8:19 8:13 14:15 16:19 19:20 23:57 23:33 \
         23:25 23:24 24:25 26:33 26:27 27:33 34:57 34:35 40:52 40:45 46:47 \
         48:52 52:53 56:57 58:59" ) );
    ( "declarations Empty value",
      ( "p {\010  --var-name: ;\010}",
        true,
        "StyleSheet(RuleSet(TagSelector(TagName),Block(\"{\",Declaration(VariableName,\":\"),\";\",\"}\")))",
        "0:21 0:21 0:1 0:1 2:21 2:3 6:17 6:16 16:17 18:19 20:21" ) );
    ( "declarations Bracketed values",
      ( "div {\010  --myvar: [ some: value; ]\010}",
        true,
        "StyleSheet(RuleSet(TagSelector(TagName),Block(\"{\",Declaration(VariableName,\":\",BracketedValue(\"[\",ValueName,\":\",ValueName,\";\",\"]\")),\"}\")))",
        "0:35 0:35 0:3 0:3 4:35 4:5 8:33 8:15 15:16 17:33 17:18 19:23 23:24 \
         25:30 30:31 32:33 34:35" ) );
    ( "declarations Call to variables",
      ( ".foo {\010  box-shadow: --shadow(blue);\010}",
        true,
        "StyleSheet(RuleSet(ClassSelector(\".\",ClassName),Block(\"{\",Declaration(PropertyName,\":\",CallExpression(VariableName,ArgList(\"(\",ValueName,\")\"))),\";\",\"}\")))",
        "0:38 0:38 0:4 0:1 1:4 5:38 5:6 9:35 9:19 19:20 21:35 21:29 29:35 \
         29:30 30:34 34:35 35:36 37:38" ) );
    ( "declarations Pseudo Page Selector",
      ( "@page :left {\010  margin: 2in 3in;\010}",
        true,
        "StyleSheet(AtRule(AtKeyword,PseudoQuery(\":\"),Block(\"{\",Declaration(PropertyName,\":\",NumberLiteral(Unit),NumberLiteral(Unit)),\";\",\"}\")))",
        "0:34 0:34 0:5 6:11 6:7 12:34 12:13 16:31 16:22 22:23 24:27 25:27 \
         28:31 29:31 31:32 33:34" ) );
    ( "declarations Font Feature Values",
      ( "@font-feature-values Font Name {\010  font-display: swap;\010  \
         @styleset {\010    nice-style: 12;\010  }\010}",
        true,
        "StyleSheet(FontFeatureStatement(\"font-feature-values\",FontName,Block(\"{\",Declaration(PropertyName,\":\",ValueName),\";\",AtRule(AtKeyword,Block(\"{\",Declaration(PropertyName,\":\",NumberLiteral),\";\",\"}\")),\"}\")))",
        "0:94 0:94 0:20 21:30 31:94 31:32 35:53 35:47 47:48 49:53 53:54 57:92 \
         57:66 67:92 67:68 73:87 73:83 83:84 85:87 87:88 91:92 93:94" ) );
    ( "declarations Container with name",
      ( "@container tall (height > 30rem) {}",
        true,
        "StyleSheet(AtRule(AtKeyword,KeywordQuery,ComparisonQuery(\"(\",FeatureName,CompareOp,NumberLiteral(Unit),\")\"),Block(\"{\",\"}\")))",
        "0:35 0:35 0:10 11:15 16:32 16:17 17:23 24:25 26:31 28:31 31:32 33:35 \
         33:34 34:35" ) );
    ( "selector Universal selectors",
      ( "* {}\010div * {}",
        true,
        "StyleSheet(RuleSet(UniversalSelector,Block(\"{\",\"}\")),RuleSet(DescendantSelector(TagSelector(TagName),UniversalSelector),Block(\"{\",\"}\")))",
        "0:13 0:4 0:1 2:4 2:3 3:4 5:13 5:10 5:8 5:8 9:10 11:13 11:12 12:13" ) );
    ( "selector Type selectors",
      ( "div, span {}\010h1, h2, h3, h4 {}",
        true,
        "StyleSheet(RuleSet(TagSelector(TagName),\",\",TagSelector(TagName),Block(\"{\",\"}\")),RuleSet(TagSelector(TagName),\",\",TagSelector(TagName),\",\",TagSelector(TagName),\",\",TagSelector(TagName),Block(\"{\",\"}\")))",
        "0:30 0:12 0:3 0:3 3:4 5:9 5:9 10:12 10:11 11:12 13:30 13:15 13:15 \
         15:16 17:19 17:19 19:20 21:23 21:23 23:24 25:27 25:27 28:30 28:29 \
         29:30" ) );
    ( "selector Class selectors",
      ( ".class-a {}\010div.class-b, .class-c.class-d {}",
        true,
        "StyleSheet(RuleSet(ClassSelector(\".\",ClassName),Block(\"{\",\"}\")),RuleSet(ClassSelector(TagSelector(TagName),\".\",ClassName),\",\",ClassSelector(ClassSelector(\".\",ClassName),\".\",ClassName),Block(\"{\",\"}\")))",
        "0:44 0:11 0:8 0:1 1:8 9:11 9:10 10:11 12:44 12:23 12:15 12:15 15:16 \
         16:23 23:24 25:41 25:33 25:26 26:33 33:34 34:41 42:44 42:43 43:44" ) );
    ( "selector Id selectors",
      ( "#some-id, a#another-id {}",
        true,
        "StyleSheet(RuleSet(IdSelector(IdName),\",\",IdSelector(TagSelector(TagName),IdName),Block(\"{\",\"}\")))",
        "0:25 0:25 0:8 0:8 8:9 10:22 10:11 10:11 11:22 23:25 23:24 24:25" ) );
    ( "selector Id selections that look like colors",
      ( "#fff, #background {}",
        true,
        "StyleSheet(RuleSet(IdSelector(IdName),\",\",IdSelector(IdName),Block(\"{\",\"}\")))",
        "0:20 0:20 0:4 0:4 4:5 6:17 6:17 18:20 18:19 19:20" ) );
    ( "selector Attribute selectors",
      ( "[a] {}\010[b=c] {}\010[d~=e] {}\010a[b] {}\010a[href*=\"m\" i] {}",
        true,
        "StyleSheet(RuleSet(AttributeSelector(\"[\",AttributeName,\"]\"),Block(\"{\",\"}\")),RuleSet(AttributeSelector(\"[\",AttributeName,MatchOp,ValueName,\"]\"),Block(\"{\",\"}\")),RuleSet(AttributeSelector(\"[\",AttributeName,MatchOp,ValueName,\"]\"),Block(\"{\",\"}\")),RuleSet(AttributeSelector(TagSelector(TagName),\"[\",AttributeName,\"]\"),Block(\"{\",\"}\")),RuleSet(AttributeSelector(TagSelector(TagName),\"[\",AttributeName,MatchOp,StringLiteral,MatchFlag,\"]\"),Block(\"{\",\"}\")))",
        "0:51 0:6 0:3 0:1 1:2 2:3 4:6 4:5 5:6 7:15 7:12 7:8 8:9 9:10 10:11 \
         11:12 13:15 13:14 14:15 16:25 16:22 16:17 17:18 18:20 20:21 21:22 \
         23:25 23:24 24:25 26:33 26:30 26:27 26:27 27:28 28:29 29:30 31:33 \
         31:32 32:33 34:51 34:48 34:35 34:35 35:36 36:40 40:42 42:45 46:47 \
         47:48 49:51 49:50 50:51" ) );
    ( "selector Pseudo-class selectors",
      ( "a:hover {}\010:nth-child(2) {}",
        true,
        "StyleSheet(RuleSet(PseudoClassSelector(TagSelector(TagName),\":\",PseudoClassName),Block(\"{\",\"}\")),RuleSet(PseudoClassSelector(\":\",PseudoClassName,ArgList(\"(\",NumberLiteral,\")\")),Block(\"{\",\"}\")))",
        "0:27 0:10 0:7 0:1 0:1 1:2 2:7 8:10 8:9 9:10 11:27 11:24 11:12 12:21 \
         21:24 21:22 22:23 23:24 25:27 25:26 26:27" ) );
    ( "selector Pseudo-element selectors",
      ( "a::first-line {}",
        true,
        "StyleSheet(RuleSet(PseudoClassSelector(TagSelector(TagName),\"::\",PseudoClassName),Block(\"{\",\"}\")))",
        "0:16 0:16 0:13 0:1 0:1 1:3 3:13 14:16 14:15 15:16" ) );
    ( "selector Child selectors",
      ( "a > b {}\010c > d > e {}",
        true,
        "StyleSheet(RuleSet(ChildSelector(TagSelector(TagName),ChildOp,TagSelector(TagName)),Block(\"{\",\"}\")),RuleSet(ChildSelector(ChildSelector(TagSelector(TagName),ChildOp,TagSelector(TagName)),ChildOp,TagSelector(TagName)),Block(\"{\",\"}\")))",
        "0:21 0:8 0:5 0:1 0:1 2:3 4:5 4:5 6:8 6:7 7:8 9:21 9:18 9:14 9:10 9:10 \
         11:12 13:14 13:14 15:16 17:18 17:18 19:21 19:20 20:21" ) );
    ( "selector Descendant selectors",
      ( "a b {}\010c d e {}",
        true,
        "StyleSheet(RuleSet(DescendantSelector(TagSelector(TagName),TagSelector(TagName)),Block(\"{\",\"}\")),RuleSet(DescendantSelector(DescendantSelector(TagSelector(TagName),TagSelector(TagName)),TagSelector(TagName)),Block(\"{\",\"}\")))",
        "0:15 0:6 0:3 0:1 0:1 2:3 2:3 4:6 4:5 5:6 7:15 7:12 7:10 7:8 7:8 9:10 \
         9:10 11:12 11:12 13:15 13:14 14:15" ) );
    ( "selector Nesting selectors",
      ( "a {\010  &.b {}\010  & c {}\010  c & {}\010  & > d {}\010}",
        true,
        "StyleSheet(RuleSet(TagSelector(TagName),Block(\"{\",RuleSet(ClassSelector(NestingSelector,\".\",ClassName),Block(\"{\",\"}\")),RuleSet(DescendantSelector(NestingSelector,TagSelector(TagName)),Block(\"{\",\"}\")),RuleSet(DescendantSelector(TagSelector(TagName),NestingSelector),Block(\"{\",\"}\")),RuleSet(ChildSelector(NestingSelector,ChildOp,TagSelector(TagName)),Block(\"{\",\"}\")),\"}\")))",
        "0:43 0:43 0:1 0:1 2:43 2:3 6:12 6:9 6:7 7:8 8:9 10:12 10:11 11:12 \
         15:21 15:18 15:16 17:18 17:18 19:21 19:20 20:21 24:30 24:27 24:25 \
         24:25 26:27 28:30 28:29 29:30 33:41 33:38 33:34 35:36 37:38 37:38 \
         39:41 39:40 40:41 42:43" ) );
    ( "selector Relative selectors",
      ( "a {\010  p {}\010  > f {}\010  + g {}\010}",
        true,
        "StyleSheet(RuleSet(TagSelector(TagName),Block(\"{\",RuleSet(TagSelector(TagName),Block(\"{\",\"}\")),RuleSet(ChildSelector(ChildOp,TagSelector(TagName)),Block(\"{\",\"}\")),RuleSet(SiblingSelector(SiblingOp,TagSelector(TagName)),Block(\"{\",\"}\")),\"}\")))",
        "0:30 0:30 0:1 0:1 2:30 2:3 6:10 6:7 6:7 8:10 8:9 9:10 13:19 13:16 \
         13:14 15:16 15:16 17:19 17:18 18:19 22:28 22:25 22:23 24:25 24:25 \
         26:28 26:27 27:28 29:30" ) );
    ( "selector Sibling selectors",
      ( "a.b ~ c.d {}\010.e.f + .g.h {}",
        true,
        "StyleSheet(RuleSet(SiblingSelector(ClassSelector(TagSelector(TagName),\".\",ClassName),SiblingOp,ClassSelector(TagSelector(TagName),\".\",ClassName)),Block(\"{\",\"}\")),RuleSet(SiblingSelector(ClassSelector(ClassSelector(\".\",ClassName),\".\",ClassName),SiblingOp,ClassSelector(ClassSelector(\".\",ClassName),\".\",ClassName)),Block(\"{\",\"}\")))",
        "0:27 0:12 0:9 0:3 0:1 0:1 1:2 2:3 4:5 6:9 6:7 6:7 7:8 8:9 10:12 10:11 \
         11:12 13:27 13:24 13:17 13:15 13:14 14:15 15:16 16:17 18:19 20:24 \
         20:22 20:21 21:22 22:23 23:24 25:27 25:26 26:27" ) );
    ( "selector The :not selector",
      ( "a:not(:hover) {}\010.b:not(c > .d) {}",
        true,
        "StyleSheet(RuleSet(PseudoClassSelector(TagSelector(TagName),\":\",PseudoClassName,ArgList(\"(\",PseudoClassSelector(\":\",PseudoClassName),\")\")),Block(\"{\",\"}\")),RuleSet(PseudoClassSelector(ClassSelector(\".\",ClassName),\":\",PseudoClassName,ArgList(\"(\",ChildSelector(TagSelector(TagName),ChildOp,ClassSelector(\".\",ClassName)),\")\")),Block(\"{\",\"}\")))",
        "0:34 0:16 0:13 0:1 0:1 1:2 2:5 5:13 5:6 6:12 6:7 7:12 12:13 14:16 \
         14:15 15:16 17:34 17:31 17:19 17:18 18:19 19:20 20:23 23:31 23:24 \
         24:30 24:25 24:25 26:27 28:30 28:29 29:30 30:31 32:34 32:33 33:34" ) );
    ( "selector Namespaced Selector",
      ( "svg|circle { file: red; }\010|a {}\010*|link {}",
        true,
        "StyleSheet(RuleSet(NamespacedTagSelector(NamespaceName,TagName),Block(\"{\",Declaration(PropertyName,\":\",ValueName),\";\",\"}\")),RuleSet(NamespacedTagSelector(TagName),Block(\"{\",\"}\")),RuleSet(NamespacedTagSelector(UniversalSelector,TagName),Block(\"{\",\"}\")))",
        "0:41 0:25 0:10 0:3 4:10 11:25 11:12 13:22 13:17 17:18 19:22 22:23 \
         24:25 26:31 26:28 27:28 29:31 29:30 30:31 32:41 32:38 32:33 34:38 \
         39:41 39:40 40:41" ) );
    ( "selector Namespaced Attribute Selector",
      ( "[ns|attr] {}\010[|attr=\"x\"] {}\010[*|attrs] {}",
        true,
        "StyleSheet(RuleSet(AttributeSelector(\"[\",NamespacedAttribute(NamespaceName,AttributeName),\"]\"),Block(\"{\",\"}\")),RuleSet(AttributeSelector(\"[\",NamespacedAttribute(AttributeName),MatchOp,StringLiteral,\"]\"),Block(\"{\",\"}\")),RuleSet(AttributeSelector(\"[\",NamespacedAttribute(UniversalSelector,AttributeName),\"]\"),Block(\"{\",\"}\")))",
        "0:40 0:12 0:9 0:1 1:8 1:3 4:8 8:9 10:12 10:11 11:12 13:27 13:24 13:14 \
         14:19 15:19 19:20 20:23 23:24 25:27 25:26 26:27 28:40 28:37 28:29 \
         29:36 29:30 31:36 36:37 38:40 38:39 39:40" ) );
    ( "statements Empty stylesheets",
      ("/* Just a comment */", true, "StyleSheet(Comment)", "0:20 0:20") );
    ( "statements Import statements",
      ( "@import url(\"fineprint.css\") print;\010@import url(\"bluish.css\") \
         speech;\010@import 'custom.css';\010@import \
         url(\"chrome://communicator/skin/\");\010@import \"common.css\" \
         screen;\010@import \"reset.css\" \
         layer(framework.component);\010@import \"components.css\" layer \
         screen;",
        true,
        "StyleSheet(ImportStatement(import,CallLiteral(CallTag,\"(\",StringLiteral,\")\"),KeywordQuery,\";\"),ImportStatement(import,CallLiteral(CallTag,\"(\",StringLiteral,\")\"),KeywordQuery,\";\"),ImportStatement(import,StringLiteral,\";\"),ImportStatement(import,CallLiteral(CallTag,\"(\",StringLiteral,\")\"),\";\"),ImportStatement(import,StringLiteral,KeywordQuery,\";\"),ImportStatement(import,StringLiteral,Layer(layer,\"(\",LayerName,\".\",LayerName,\")\"),\";\"),ImportStatement(import,StringLiteral,Layer(layer),KeywordQuery,\";\"))",
        "0:251 0:35 0:7 8:28 8:11 11:12 12:27 27:28 29:34 34:35 36:69 36:43 \
         44:61 44:47 47:48 48:60 60:61 62:68 68:69 70:91 70:77 78:90 90:91 \
         92:135 92:99 100:134 100:103 103:104 104:133 133:134 134:135 136:164 \
         136:143 144:156 157:163 163:164 165:212 165:172 173:184 185:211 \
         185:190 190:191 191:200 200:201 201:210 210:211 211:212 213:251 \
         213:220 221:237 238:243 238:243 244:250 250:251" ) );
    ( "statements Namespace statements",
      ( "/* Default namespace */\010@namespace \
         url(XML-namespace-URL);\010@namespace \
         \"XML-namespace-URL\";\010@namespace \
         url(http://www.w3.org/1999/xhtml);\010@namespace svg \
         url(http://www.w3.org/2000/svg);\010\010/* Prefixed namespace \
         */\010@namespace prefix url(XML-namespace-URL);\010@namespace prefix \
         \"XML-namespace-URL\";",
        true,
        "StyleSheet(Comment,NamespaceStatement(namespace,CallLiteral(CallTag,\"(\",ParenthesizedContent,\")\"),\";\"),NamespaceStatement(namespace,StringLiteral,\";\"),NamespaceStatement(namespace,CallLiteral(CallTag,\"(\",ParenthesizedContent,\")\"),\";\"),NamespaceStatement(namespace,NamespaceName,CallLiteral(CallTag,\"(\",ParenthesizedContent,\")\"),\";\"),Comment,NamespaceStatement(namespace,NamespaceName,CallLiteral(CallTag,\"(\",ParenthesizedContent,\")\"),\";\"),NamespaceStatement(namespace,NamespaceName,StringLiteral,\";\"))",
        "0:291 0:23 24:58 24:34 35:57 35:38 38:39 39:56 56:57 57:58 59:90 \
         59:69 70:89 89:90 91:136 91:101 102:135 102:105 105:106 106:134 \
         134:135 135:136 137:184 137:147 148:151 152:183 152:155 155:156 \
         156:182 182:183 183:184 186:210 211:252 211:221 222:228 229:251 \
         229:232 232:233 233:250 250:251 251:252 253:291 253:263 264:270 \
         271:290 290:291" ) );
    ( "statements Keyframes statements",
      ( "@keyframes important1 {\010  from { margin-top: 50px; }\010  50%, \
         60%  { margin-top: 150px !important; } /* ignored */\010  to   { \
         margin-top: 100px; }\010}",
        true,
        "StyleSheet(KeyframesStatement(keyframes,KeyframeName,KeyframeList(\"{\",KeyframeSelector(KeyframeRangeName),Block(\"{\",Declaration(PropertyName,\":\",NumberLiteral(Unit)),\";\",\"}\"),KeyframeSelector(NumberLiteral(Unit)),\",\",KeyframeSelector(NumberLiteral(Unit)),Block(\"{\",Declaration(PropertyName,\":\",NumberLiteral(Unit),Important),\";\",\"}\"),Comment,KeyframeSelector(KeyframeRangeName),Block(\"{\",Declaration(PropertyName,\":\",NumberLiteral(Unit)),\";\",\"}\"),\"}\")))",
        "0:144 0:144 0:10 11:21 22:144 22:23 26:30 26:30 31:52 31:32 33:49 \
         33:43 43:44 45:49 47:49 49:50 51:52 55:58 55:58 57:58 58:59 60:63 \
         60:63 62:63 65:98 65:66 67:95 67:77 77:78 79:84 82:84 85:95 95:96 \
         97:98 99:112 115:117 115:117 120:142 120:121 122:139 122:132 132:133 \
         134:139 137:139 139:140 141:142 143:144" ) );
    ( "statements Keyframes statements with range",
      ( "@keyframes anim-1 {\010  entry 0%  { margin-top: 50px; }\010  entry \
         100%  { margin-top: 50px; }\010  exit 0% { margin-top: 50px; }\010  \
         exit 100% { margin-top: 50px; }\010}",
        true,
        "StyleSheet(KeyframesStatement(keyframes,KeyframeName,KeyframeList(\"{\",KeyframeSelector(KeyframeRangeName,NumberLiteral(Unit)),Block(\"{\",Declaration(PropertyName,\":\",NumberLiteral(Unit)),\";\",\"}\"),KeyframeSelector(KeyframeRangeName,NumberLiteral(Unit)),Block(\"{\",Declaration(PropertyName,\":\",NumberLiteral(Unit)),\";\",\"}\"),KeyframeSelector(KeyframeRangeName,NumberLiteral(Unit)),Block(\"{\",Declaration(PropertyName,\":\",NumberLiteral(Unit)),\";\",\"}\"),KeyframeSelector(KeyframeRangeName,NumberLiteral(Unit)),Block(\"{\",Declaration(PropertyName,\":\",NumberLiteral(Unit)),\";\",\"}\"),\"}\")))",
        "0:157 0:157 0:10 11:17 18:157 18:19 22:30 22:27 28:30 29:30 32:53 \
         32:33 34:50 34:44 44:45 46:50 48:50 50:51 52:53 56:66 56:61 62:66 \
         65:66 68:89 68:69 70:86 70:80 80:81 82:86 84:86 86:87 88:89 92:99 \
         92:96 97:99 98:99 100:121 100:101 102:118 102:112 112:113 114:118 \
         116:118 118:119 120:121 124:133 124:128 129:133 132:133 134:155 \
         134:135 136:152 136:146 146:147 148:152 150:152 152:153 154:155 \
         156:157" ) );
    ( "statements Keyframes statements with range and multiple keyframe \
       selectors",
      ( "@keyframes fade-in-out-animation {\010  entry 0%, exit 100% { \
         opacity: 0 }\010  entry 100%, exit 0% { opacity: 1 }\010}",
        true,
        "StyleSheet(KeyframesStatement(keyframes,KeyframeName,KeyframeList(\"{\",KeyframeSelector(KeyframeRangeName,NumberLiteral(Unit)),\",\",KeyframeSelector(KeyframeRangeName,NumberLiteral(Unit)),Block(\"{\",Declaration(PropertyName,\":\",NumberLiteral),\"}\"),KeyframeSelector(KeyframeRangeName,NumberLiteral(Unit)),\",\",KeyframeSelector(KeyframeRangeName,NumberLiteral(Unit)),Block(\"{\",Declaration(PropertyName,\":\",NumberLiteral),\"}\"),\"}\")))",
        "0:110 0:110 0:10 11:32 33:110 33:34 37:45 37:42 43:45 44:45 45:46 \
         47:56 47:51 52:56 55:56 57:71 57:58 59:69 59:66 66:67 68:69 70:71 \
         74:84 74:79 80:84 83:84 84:85 86:93 86:90 91:93 92:93 94:108 94:95 \
         96:106 96:103 103:104 105:106 107:108 109:110" ) );
    ( "statements Media statements",
      ( "@media screen and (min-width: 30em) and (orientation: landscape) \
         {}\010@media (min-height: 680px), screen and (orientation: portrait) \
         {}\010@media not all and (monochrome) {}\010@media only screen \
         {}\010@media (10em <= width < 30em) {}",
        true,
        "StyleSheet(MediaStatement(media,BinaryQuery(BinaryQuery(KeywordQuery,LogicOp,FeatureQuery(\"(\",FeatureName,\":\",NumberLiteral(Unit),\")\")),LogicOp,FeatureQuery(\"(\",FeatureName,\":\",ValueName,\")\")),Block(\"{\",\"}\")),MediaStatement(media,FeatureQuery(\"(\",FeatureName,\":\",NumberLiteral(Unit),\")\"),\",\",BinaryQuery(KeywordQuery,LogicOp,FeatureQuery(\"(\",FeatureName,\":\",ValueName,\")\")),Block(\"{\",\"}\")),MediaStatement(media,UnaryQuery(UnaryQueryOp,BinaryQuery(KeywordQuery,LogicOp,ParenthesizedQuery(\"(\",KeywordQuery,\")\"))),Block(\"{\",\"}\")),MediaStatement(media,UnaryQuery(UnaryQueryOp,KeywordQuery),Block(\"{\",\"}\")),MediaStatement(media,ComparisonQuery(\"(\",NumberLiteral(Unit),CompareOp,FeatureName,CompareOp,NumberLiteral(Unit),\")\"),Block(\"{\",\"}\")))",
        "0:223 0:67 0:6 7:64 7:35 7:13 14:17 18:35 18:19 19:28 28:29 30:34 \
         32:34 34:35 36:39 40:64 40:41 41:52 52:53 54:63 63:64 65:67 65:66 \
         66:67 68:133 68:74 75:94 75:76 76:86 86:87 88:93 91:93 93:94 94:95 \
         96:130 96:102 103:106 107:130 107:108 108:119 119:120 121:129 129:130 \
         131:133 131:132 132:133 134:168 134:140 141:165 141:144 145:165 \
         145:148 149:152 153:165 153:154 154:164 164:165 166:168 166:167 \
         167:168 169:190 169:175 176:187 176:180 181:187 188:190 188:189 \
         189:190 191:223 191:197 198:220 198:199 199:203 201:203 204:206 \
         207:212 213:214 215:219 217:219 219:220 221:223 221:222 222:223" ) );
    ( "statements Supports statements",
      ( "@supports (animation-name: test) {\010  div { animation-name: test; \
         }\010}\010@supports (transform-style: preserve) or \
         (-moz-transform-style: preserve) {}\010@supports not \
         ((text-align-last: justify) or (-moz-text-align-last: justify)) \
         {}\010@supports not selector(:matches(a, b)) {}",
        true,
        "StyleSheet(SupportsStatement(supports,FeatureQuery(\"(\",FeatureName,\":\",ValueName,\")\"),Block(\"{\",RuleSet(TagSelector(TagName),Block(\"{\",Declaration(PropertyName,\":\",ValueName),\";\",\"}\")),\"}\")),SupportsStatement(supports,BinaryQuery(FeatureQuery(\"(\",FeatureName,\":\",ValueName,\")\"),LogicOp,FeatureQuery(\"(\",FeatureName,\":\",ValueName,\")\")),Block(\"{\",\"}\")),SupportsStatement(supports,UnaryQuery(UnaryQueryOp,ParenthesizedQuery(\"(\",BinaryQuery(FeatureQuery(\"(\",FeatureName,\":\",ValueName,\")\"),LogicOp,FeatureQuery(\"(\",FeatureName,\":\",ValueName,\")\")),\")\")),Block(\"{\",\"}\")),SupportsStatement(supports,UnaryQuery(UnaryQueryOp,SelectorQuery(selector,ParenthesizedSelector(\"(\",PseudoClassSelector(\":\",PseudoClassName,ArgList(\"(\",TagSelector(TagName),\",\",TagSelector(TagName),\")\")),\")\"))),Block(\"{\",\"}\")))",
        "0:268 0:68 0:9 10:32 10:11 11:25 25:26 27:31 31:32 33:68 33:34 37:66 \
         37:40 37:40 41:66 41:42 43:63 43:57 57:58 59:63 63:64 65:66 67:68 \
         69:145 69:78 79:142 79:106 79:80 80:95 95:96 97:105 105:106 107:109 \
         110:142 110:111 111:131 131:132 133:141 141:142 143:145 143:144 \
         144:145 146:226 146:155 156:223 156:159 160:223 160:161 161:222 \
         161:187 161:162 162:177 177:178 179:186 186:187 188:190 191:222 \
         191:192 192:212 212:213 214:221 221:222 222:223 224:226 224:225 \
         225:226 227:268 227:236 237:265 237:240 241:265 241:249 249:265 \
         249:250 250:264 250:251 251:258 258:264 258:259 259:260 259:260 \
         260:261 262:263 262:263 263:264 264:265 266:268 266:267 267:268" ) );
    ( "statements Charset statements",
      ( "@charset \"utf-8\";",
        true,
        "StyleSheet(CharsetStatement(charset,StringLiteral,\";\"))",
        "0:17 0:17 0:8 9:16 16:17" ) );
    ( "statements Other at-statements",
      ( "@font-face {\010  font-family: \"Open Sans\";\010  src: url(\"/a\") \
         format(\"woff2\"), url(\"/b/c\") format(\"woff\");\010}",
        true,
        "StyleSheet(AtRule(AtKeyword,Block(\"{\",Declaration(PropertyName,\":\",StringLiteral),\";\",Declaration(PropertyName,\":\",CallLiteral(CallTag,\"(\",StringLiteral,\")\"),CallExpression(Callee,ArgList(\"(\",StringLiteral,\")\")),\",\",CallLiteral(CallTag,\"(\",StringLiteral,\")\"),CallExpression(Callee,ArgList(\"(\",StringLiteral,\")\"))),\";\",\"}\")))",
        "0:104 0:104 0:10 11:104 11:12 15:39 15:26 26:27 28:39 39:40 43:101 \
         43:46 46:47 48:57 48:51 51:52 52:56 56:57 58:73 58:64 64:73 64:65 \
         65:72 72:73 73:74 75:86 75:78 78:79 79:85 85:86 87:101 87:93 93:101 \
         93:94 94:100 100:101 101:102 103:104" ) );
    ( "statements Unterminated Comment",
      ( "p {}\010/*\010div {}",
        true,
        "StyleSheet(RuleSet(TagSelector(TagName),Block(\"{\",\"}\")),Comment)",
        "0:14 0:4 0:1 0:1 2:4 2:3 3:4 5:14" ) );
    ( "statements Escaped identifiers",
      ( "#foo\\ bar {\010  --weird\\\\var: 5px;\010  width: \
         var(--weird\\\\var);\010  c\\6f lor: b\\6c ue;\010}",
        true,
        "StyleSheet(RuleSet(IdSelector(IdName),Block(\"{\",Declaration(VariableName,\":\",NumberLiteral(Unit)),\";\",Declaration(PropertyName,\":\",CallExpression(Callee,ArgList(\"(\",VariableName,\")\"))),\";\",Declaration(PropertyName,\":\",ValueName),\";\",\"}\")))",
        "0:83 0:83 0:9 0:9 10:83 10:11 14:31 14:26 26:27 28:31 29:31 31:32 \
         35:59 35:40 40:41 42:59 42:45 45:59 45:46 46:58 58:59 59:60 63:80 \
         63:71 71:72 73:80 80:81 82:83" ) );
    ( "statements Scope",
      ( "@scope { .x {} }\010@scope (div) {}\010@scope (.a) to (.b) {}",
        true,
        "StyleSheet(ScopeStatement(scope,Block(\"{\",RuleSet(ClassSelector(\".\",ClassName),Block(\"{\",\"}\")),\"}\")),ScopeStatement(scope,ParenthesizedSelector(\"(\",TagSelector(TagName),\")\"),Block(\"{\",\"}\")),ScopeStatement(scope,ParenthesizedSelector(\"(\",ClassSelector(\".\",ClassName),\")\"),to,ParenthesizedSelector(\"(\",ClassSelector(\".\",ClassName),\")\"),Block(\"{\",\"}\")))",
        "0:55 0:16 0:6 7:16 7:8 9:14 9:11 9:10 10:11 12:14 12:13 13:14 15:16 \
         17:32 17:23 24:29 24:25 25:28 25:28 28:29 30:32 30:31 31:32 33:55 \
         33:39 40:44 40:41 41:43 41:42 42:43 43:44 45:47 48:52 48:49 49:51 \
         49:50 50:51 51:52 53:55 53:54 54:55" ) );
    ( "statements If Expressions",
      ( "p {\010  background-color: if(\010    style(--color: white): \
         black;\010    supports(foo: bar): red;\010    else: pink\010  );\010}",
        true,
        "StyleSheet(RuleSet(TagSelector(TagName),Block(\"{\",Declaration(PropertyName,\":\",IfExpression(if,ArgList(\"(\",IfBranch(StyleQuery(style,\"(\",StyleFeature(PropertyName,\":\",ValueName),\")\"),\":\",ValueName),\";\",IfBranch(CallQuery(QueryCallee,ArgList(\"(\",PropertyName,\":\",ValueName,\")\")),\":\",ValueName),\";\",IfBranch(KeywordQuery,\":\",ValueName),\")\"))),\";\",\"}\")))",
        "0:112 0:112 0:1 0:1 2:112 2:3 6:109 6:22 22:23 24:109 24:26 26:109 \
         26:27 32:60 32:53 32:37 37:38 38:52 38:45 45:46 47:52 52:53 53:54 \
         55:60 60:61 66:89 66:84 66:74 74:84 74:75 75:78 78:79 80:83 83:84 \
         84:85 86:89 89:90 95:105 95:99 99:100 101:105 108:109 109:110 111:112"
      ) );
    ( "statements Nested Pseudo-Class",
      ( "div {\010  dialog:hover {\010    color: red;\010  }\010}",
        true,
        "StyleSheet(RuleSet(TagSelector(TagName),Block(\"{\",RuleSet(PseudoClassSelector(TagSelector(TagName),\":\",PseudoClassName),Block(\"{\",Declaration(PropertyName,\":\",ValueName),\";\",\"}\")),\"}\")))",
        "0:44 0:44 0:3 0:3 4:44 4:5 8:42 8:20 8:14 8:14 14:15 15:20 21:42 \
         21:22 27:37 27:32 32:33 34:37 37:38 41:42 43:44" ) );
    ( "statements Comparison in if",
      ( "p {\010  width: if(style(3 = --q): 10px; style(2 < --u > 5): -2px; \
         else: 0);\010}",
        true,
        "StyleSheet(RuleSet(TagSelector(TagName),Block(\"{\",Declaration(PropertyName,\":\",IfExpression(if,ArgList(\"(\",IfBranch(StyleQuery(style,\"(\",StyleRange(NumberLiteral,CompareOp,FeatureName),\")\"),\":\",NumberLiteral(Unit)),\";\",IfBranch(StyleQuery(style,\"(\",StyleRange(NumberLiteral,CompareOp,FeatureName,CompareOp,NumberLiteral),\")\"),\":\",NumberLiteral(Unit)),\";\",IfBranch(KeywordQuery,\":\",NumberLiteral),\")\"))),\";\",\"}\")))",
        "0:75 0:75 0:1 0:1 2:75 2:3 6:72 6:11 11:12 13:72 13:15 15:72 15:16 \
         16:36 16:30 16:21 21:22 22:29 22:23 24:25 26:29 29:30 30:31 32:36 \
         34:36 36:37 38:62 38:56 38:43 43:44 44:55 44:45 46:47 48:51 52:53 \
         54:55 55:56 56:57 58:62 60:62 62:63 64:71 64:68 68:69 70:71 71:72 \
         72:73 74:75" ) );
    ( "statements Calls in comparison",
      ( "* {\010  width: if(style((calc(var(--a)) > 10px) and (not (--c: d))): \
         10px);\010}",
        true,
        "StyleSheet(RuleSet(UniversalSelector,Block(\"{\",Declaration(PropertyName,\":\",IfExpression(if,ArgList(\"(\",IfBranch(StyleQuery(style,\"(\",BinaryQuery(ParenthesedQuery(\"(\",StyleRange(CallQuery(QueryCallee,ArgList(\"(\",CallQuery(QueryCallee,ArgList(\"(\",KeywordQuery,\")\")),\")\")),CompareOp,NumberLiteral(Unit)),\")\"),LogicOp,ParenthesedQuery(\"(\",UnaryQuery(UnaryQueryOp,ParenthesedQuery(\"(\",StyleFeature(PropertyName,\":\",ValueName),\")\")),\")\")),\")\"),\":\",NumberLiteral(Unit)),\")\"))),\";\",\"}\")))",
        "0:75 0:75 0:1 2:75 2:3 6:72 6:11 11:12 13:72 13:15 15:72 15:16 16:71 \
         16:65 16:21 21:22 22:64 22:45 22:23 23:44 23:37 23:27 27:37 27:28 \
         28:36 28:31 31:36 31:32 32:35 35:36 36:37 38:39 40:44 42:44 44:45 \
         46:49 50:64 50:51 51:63 51:54 55:63 55:56 56:62 56:59 59:60 61:62 \
         62:63 63:64 64:65 65:66 67:71 69:71 71:72 72:73 74:75" ) );
  ]
