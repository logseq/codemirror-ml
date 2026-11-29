(* Generated from the @lezer/python 1.1.20 fixture registrations at
   411ed29248c897877cec6f81e262057ff869db1d. Expected trees and spans are from
   the pinned JavaScript parser after each upstream fileTests assertion passes.
   See lezer/python/LICENSE. *)

let cases =
  [
    ("test/expression.txt / Operator precedence",
     ("a + b * c - d**3\010a or b > 2 and c or d == None\010a + b | c & d", true,
      "Script(ExpressionStatement(BinaryExpression(BinaryExpression(VariableName,ArithOp,BinaryExpression(VariableName,ArithOp(\"*\"),VariableName)),ArithOp,BinaryExpression(VariableName,ArithOp(\"**\"),Number))),ExpressionStatement(BinaryExpression(BinaryExpression(VariableName,or,BinaryExpression(BinaryExpression(VariableName,CompareOp,Number),and,VariableName)),or,BinaryExpression(VariableName,CompareOp,None))),ExpressionStatement(BinaryExpression(BinaryExpression(VariableName,ArithOp,VariableName),BitOp,BinaryExpression(VariableName,BitOp,VariableName))))",
      "0:60 0:16 0:16 0:9 0:1 2:3 4:9 4:5 6:7 6:7 8:9 10:11 12:16 12:13 13:15 13:15 15:16 17:46 17:46 17:33 17:18 19:21 22:33 22:27 22:23 24:25 26:27 28:31 32:33 34:36 37:46 37:38 39:41 42:46 47:60 47:60 47:52 47:48 49:50 51:52 53:54 55:60 55:56 57:58 59:60"));
    ("test/expression.txt / Strings",
     ("'foo' \"bar\"\010b'baz'\010'''long string\010on two lines'''\010\010\"\"\"also with double\010\010quotes\"\"\"", true,
      "Script(ExpressionStatement(ContinuedString(String,String)),ExpressionStatement(String),ExpressionStatement(String),ExpressionStatement(String))",
      "0:81 0:11 0:11 0:5 6:11 12:18 12:18 19:49 19:49 51:81 51:81"));
    ("test/expression.txt / Raw string",
     ("r\"foo\\\"\" + r'\\\\'", true,
      "Script(ExpressionStatement(BinaryExpression(String,ArithOp,String)))",
      "0:16 0:16 0:16 0:8 9:10 11:16"));
    ("test/expression.txt / Bracketed continued string",
     ("print('00300:'\010      '03630:')", true,
      "Script(ExpressionStatement(CallExpression(VariableName,ArgList(\"(\",ContinuedString(String,String),\")\"))))",
      "0:30 0:30 0:30 0:5 5:30 5:6 6:29 6:14 21:29 29:30"));
    ("test/expression.txt / Format strings",
     ("f'hello{22} abc\\' {{ }} {d-1}'\010f\"double\\\" {quoted !s}\"\010f\"\"\"big long format\010  {string :foo}\"\"\"\010f'''well {{ \\x }} {2 :{bar}}'''\010f\"\"\"one\"{two}\"three\"\"\"\010f'{user=!s}  {delta.days=:,d}'", true,
      "Script(ExpressionStatement(FormatString(FormatReplacement(\"{\",Number,\"}\"),Escape,FormatReplacement(\"{\",BinaryExpression(VariableName,ArithOp,Number),\"}\"))),ExpressionStatement(FormatString(Escape,FormatReplacement(\"{\",VariableName,FormatConversion,\"}\"))),ExpressionStatement(FormatString(FormatReplacement(\"{\",VariableName,FormatSpec(\":\"),\"}\"))),ExpressionStatement(FormatString(Escape,FormatReplacement(\"{\",Number,FormatSpec(\":\",FormatReplacement(\"{\",VariableName,\"}\")),\"}\"))),ExpressionStatement(FormatString(FormatReplacement(\"{\",VariableName,\"}\"))),ExpressionStatement(FormatString(FormatReplacement(\"{\",VariableName,FormatSelfDoc,FormatConversion,\"}\"),FormatReplacement(\"{\",MemberExpression(VariableName,\".\",PropertyName),FormatSelfDoc,FormatSpec(\":\"),\"}\"))))",
      "0:179 0:30 0:30 7:11 7:8 8:10 10:11 15:17 24:29 24:25 25:28 25:26 26:27 27:28 28:29 31:54 31:54 39:41 42:53 42:43 43:49 50:52 52:53 55:93 55:93 77:90 77:78 78:84 85:89 85:86 89:90 94:125 94:125 106:108 112:122 112:113 113:114 115:121 115:116 116:121 116:117 117:120 120:121 121:122 126:148 126:148 134:139 134:135 135:138 138:139 149:179 149:179 151:160 151:152 152:156 156:157 157:159 159:160 162:178 162:163 163:173 163:168 168:169 169:173 173:174 174:177 174:175 177:178"));
    ("test/expression.txt / Nested quote types",
     ("f\"a{'b'}c\"", true,
      "Script(ExpressionStatement(FormatString(FormatReplacement(\"{\",String,\"}\"))))",
      "0:10 0:10 0:10 3:8 3:4 4:7 7:8"));
    ("test/expression.txt / Lambda",
     ("something.map(lambda x: x + 1)\010foo = lambda a, b = 0: a ^ b", true,
      "Script(ExpressionStatement(CallExpression(MemberExpression(VariableName,\".\",PropertyName),ArgList(\"(\",LambdaExpression(lambda,ParamList(VariableName),\":\",BinaryExpression(VariableName,ArithOp,Number)),\")\"))),AssignStatement(VariableName,AssignOp,LambdaExpression(lambda,ParamList(VariableName,\",\",VariableName,AssignOp,Number),\":\",BinaryExpression(VariableName,BitOp,VariableName))))",
      "0:59 0:30 0:30 0:13 0:9 9:10 10:13 13:30 13:14 14:29 14:20 21:22 21:22 22:23 24:29 24:25 26:27 28:29 29:30 31:59 31:34 35:36 37:59 37:43 44:52 44:45 45:46 47:48 49:50 51:52 52:53 54:59 54:55 56:57 58:59"));
    ("test/expression.txt / Member expressions",
     ("x[1]\010x.foo\010x.if.True", true,
      "Script(ExpressionStatement(MemberExpression(VariableName,\"[\",Number,\"]\")),ExpressionStatement(MemberExpression(VariableName,\".\",PropertyName)),ExpressionStatement(MemberExpression(MemberExpression(VariableName,\".\",PropertyName),\".\",PropertyName)))",
      "0:20 0:4 0:4 0:1 1:2 2:3 3:4 5:10 5:10 5:6 6:7 7:10 11:20 11:20 11:15 11:12 12:13 13:15 15:16 16:20"));
    ("test/expression.txt / Call expressions",
     ("foo(x, y, **z) + bar(blah=20)", true,
      "Script(ExpressionStatement(BinaryExpression(CallExpression(VariableName,ArgList(\"(\",VariableName,\",\",VariableName,\",\",\"**\",VariableName,\")\")),ArithOp,CallExpression(VariableName,ArgList(\"(\",VariableName,AssignOp,Number,\")\")))))",
      "0:29 0:29 0:29 0:14 0:3 3:14 3:4 4:5 5:6 7:8 8:9 10:12 12:13 13:14 15:16 17:29 17:20 20:29 20:21 21:25 25:26 26:28 28:29"));
    ("test/expression.txt / Collection expressions",
     ("[True, False, None]\010{foo: 22, bar: False, **other}\010{1, 2, 3}\010(3)\010(3,)\010(3, 4)", true,
      "Script(ExpressionStatement(ArrayExpression(\"[\",Boolean,\",\",Boolean,\",\",None,\"]\")),ExpressionStatement(DictionaryExpression(\"{\",VariableName,\":\",Number,\",\",VariableName,\":\",Boolean,\",\",\"**\",VariableName,\"}\")),ExpressionStatement(SetExpression(\"{\",Number,\",\",Number,\",\",Number,\"}\")),ExpressionStatement(ParenthesizedExpression(\"(\",Number,\")\")),ExpressionStatement(TupleExpression(\"(\",Number,\",\",\")\")),ExpressionStatement(TupleExpression(\"(\",Number,\",\",Number,\")\")))",
      "0:76 0:19 0:19 0:1 1:5 5:6 7:12 12:13 14:18 18:19 20:50 20:50 20:21 21:24 24:25 26:28 28:29 30:33 33:34 35:40 40:41 42:44 44:49 49:50 51:60 51:60 51:52 52:53 53:54 55:56 56:57 58:59 59:60 61:64 61:64 61:62 62:63 63:64 65:69 65:69 65:66 66:67 67:68 68:69 70:76 70:76 70:71 71:72 72:73 74:75 75:76"));
    ("test/expression.txt / Comprehension expressions",
     ("[i + 1 for i in range(1, 10) if x % 2 == 0]\010(x for x in [3, 4])\010{key: value for (key, value) in blah}\010{a - b for a in foo for b in bar}", true,
      "Script(ExpressionStatement(ArrayComprehensionExpression(\"[\",BinaryExpression(VariableName,ArithOp,Number),for,VariableName,in,CallExpression(VariableName,ArgList(\"(\",Number,\",\",Number,\")\")),if,BinaryExpression(BinaryExpression(VariableName,ArithOp,Number),CompareOp,Number),\"]\")),ExpressionStatement(ComprehensionExpression(\"(\",VariableName,for,VariableName,in,ArrayExpression(\"[\",Number,\",\",Number,\"]\"),\")\")),ExpressionStatement(DictionaryComprehensionExpression(\"{\",VariableName,\":\",VariableName,for,TupleExpression(\"(\",VariableName,\",\",VariableName,\")\"),in,VariableName,\"}\")),ExpressionStatement(SetComprehensionExpression(\"{\",BinaryExpression(VariableName,ArithOp,VariableName),for,VariableName,in,VariableName,for,VariableName,in,VariableName,\"}\")))",
      "0:135 0:43 0:43 0:1 1:6 1:2 3:4 5:6 7:10 11:12 13:15 16:28 16:21 21:28 21:22 22:23 23:24 25:27 27:28 29:31 32:42 32:37 32:33 34:35 36:37 38:40 41:42 42:43 44:63 44:63 44:45 45:46 47:50 51:52 53:55 56:62 56:57 57:58 58:59 60:61 61:62 62:63 64:101 64:101 64:65 65:68 68:69 70:75 76:79 80:92 80:81 81:84 84:85 86:91 91:92 93:95 96:100 100:101 102:135 102:135 102:103 103:108 103:104 105:106 107:108 109:112 113:114 115:117 118:121 122:125 126:127 128:130 131:134 134:135"));
    ("test/expression.txt / Yield expressions",
     ("def foo():\010  yield 1\010  return 1 + (yield 2)", true,
      "Script(FunctionDefinition(def,VariableName,ParamList(\"(\",\")\"),Body(\":\",YieldStatement(yield,Number),ReturnStatement(return,BinaryExpression(Number,ArithOp,ParenthesizedExpression(\"(\",YieldExpression(yield,Number),\")\"))))))",
      "0:43 0:43 0:3 4:7 7:9 7:8 8:9 9:43 9:10 13:20 13:18 19:20 23:43 23:29 30:43 30:31 32:33 34:43 34:35 35:42 35:40 41:42 42:43"));
    ("test/expression.txt / Unary expressions",
     ("[-1, +2 * 3, ~2**2]", true,
      "Script(ExpressionStatement(ArrayExpression(\"[\",UnaryExpression(ArithOp,Number),\",\",BinaryExpression(UnaryExpression(ArithOp,Number),ArithOp(\"*\"),Number),\",\",UnaryExpression(BitOp,BinaryExpression(Number,ArithOp(\"**\"),Number)),\"]\")))",
      "0:19 0:19 0:19 0:1 1:3 1:2 2:3 3:4 5:11 5:7 5:6 6:7 8:9 8:9 10:11 11:12 13:18 13:14 14:18 14:15 15:17 15:17 17:18 18:19"));
    ("test/expression.txt / Await",
     ("await something()", true,
      "Script(ExpressionStatement(AwaitExpression(await,CallExpression(VariableName,ArgList(\"(\",\")\")))))",
      "0:17 0:17 0:17 0:5 6:17 6:15 15:17 15:16 16:17"));
    ("test/expression.txt / Newlines in brackets",
     ("x = [\010  1, 2,\010  # And\010  3, 4,\010]", true,
      "Script(AssignStatement(VariableName,AssignOp,ArrayExpression(\"[\",Number,\",\",Number,\",\",Comment,Number,\",\",Number,\",\",\"]\")))",
      "0:31 0:31 0:1 2:3 4:31 4:5 8:9 9:10 11:12 12:13 16:21 24:25 25:26 27:28 28:29 30:31"));
    ("test/expression.txt / Too many commas in brackets",
     ("x = [\010  1, 2,,\010]", false,
      "Script(AssignStatement(VariableName,AssignOp,ArrayExpression(\"[\",Number,\",\",Number,\",\",\226\154\160(\",\"),\"]\")))",
      "0:16 0:16 0:1 2:3 4:16 4:5 8:9 9:10 11:12 12:13 13:14 13:14 15:16"));
    ("test/expression.txt / Conditional expression",
     ("x = 5 if True else 1 if False else 0", true,
      "Script(AssignStatement(VariableName,AssignOp,ConditionalExpression(Number,if,Boolean,else,ConditionalExpression(Number,if,Boolean,else,Number))))",
      "0:36 0:36 0:1 2:3 4:36 4:5 6:8 9:13 14:18 19:36 19:20 21:23 24:29 30:34 35:36"));
    ("test/expression.txt / Exponent is R-to-L associative",
     ("2 ** 3 ** 2", true,
      "Script(ExpressionStatement(BinaryExpression(Number,ArithOp(\"**\"),BinaryExpression(Number,ArithOp(\"**\"),Number))))",
      "0:11 0:11 0:11 0:1 2:4 2:4 5:11 5:6 7:9 7:9 10:11"));
    ("test/statement.txt / Function definition",
     ("def foo():\010  pass\010def bar(a: str, b = 22, **c) -> num:\010  pass", true,
      "Script(FunctionDefinition(def,VariableName,ParamList(\"(\",\")\"),Body(\":\",PassStatement(pass))),FunctionDefinition(def,VariableName,ParamList(\"(\",VariableName,TypeDef(\":\",VariableName),\",\",VariableName,AssignOp,Number,\",\",\"**\",VariableName,\")\"),TypeDef(VariableName),Body(\":\",PassStatement(pass))))",
      "0:61 0:18 0:3 4:7 7:9 7:8 8:9 9:18 9:10 13:17 13:17 18:61 18:21 22:25 25:46 25:26 26:27 27:32 27:28 29:32 32:33 34:35 36:37 38:40 40:41 42:44 44:45 45:46 47:53 50:53 53:61 53:54 57:61 57:61"));
    ("test/statement.txt / Single-line function definition",
     ("def foo(a, b): return a + b", true,
      "Script(FunctionDefinition(def,VariableName,ParamList(\"(\",VariableName,\",\",VariableName,\")\"),Body(\":\",ReturnStatement(return,BinaryExpression(VariableName,ArithOp,VariableName)))))",
      "0:27 0:27 0:3 4:7 7:13 7:8 8:9 9:10 11:12 12:13 13:27 13:14 15:27 15:21 22:27 22:23 24:25 26:27"));
    ("test/statement.txt / Return with no body",
     ("def foo(a, b):\010  a = b\010  return", true,
      "Script(FunctionDefinition(def,VariableName,ParamList(\"(\",VariableName,\",\",VariableName,\")\"),Body(\":\",AssignStatement(VariableName,AssignOp,VariableName),ReturnStatement(return))))",
      "0:31 0:31 0:3 4:7 7:13 7:8 8:9 9:10 11:12 12:13 13:31 13:14 17:22 17:18 19:20 21:22 25:31 25:31"));
    ("test/statement.txt / Conditional",
     ("if a: b()\010\010if 1 + 3:\010  pass\010elif 55 < 2:\010  pass\010else:\010  pass", true,
      "Script(IfStatement(if,VariableName,Body(\":\",ExpressionStatement(CallExpression(VariableName,ArgList(\"(\",\")\"))))),IfStatement(if,BinaryExpression(Number,ArithOp,Number),Body(\":\",PassStatement(pass)),elif,BinaryExpression(Number,CompareOp,Number),Body(\":\",PassStatement(pass)),else,Body(\":\",PassStatement(pass))))",
      "0:60 0:10 0:2 3:4 4:10 4:5 6:9 6:9 6:7 7:9 7:8 8:9 11:60 11:13 14:19 14:15 16:17 18:19 19:28 19:20 23:27 23:27 28:32 33:39 33:35 36:37 38:39 39:48 39:40 43:47 43:47 48:52 52:60 52:53 56:60 56:60"));
    ("test/statement.txt / Assignment",
     ("a = 4\010b: str = \"hi\"\010c, d, e = None\010f = g = False\010h += 1", true,
      "Script(AssignStatement(VariableName,AssignOp,Number),AssignStatement(VariableName,TypeDef(\":\",VariableName),AssignOp,String),AssignStatement(VariableName,\",\",VariableName,\",\",VariableName,AssignOp,None),AssignStatement(VariableName,AssignOp,VariableName,AssignOp,Boolean),UpdateStatement(VariableName,UpdateOp,Number))",
      "0:55 0:5 0:1 2:3 4:5 6:19 6:7 7:12 7:8 9:12 13:14 15:19 20:34 20:21 21:22 23:24 24:25 26:27 28:29 30:34 35:48 35:36 37:38 39:40 41:42 43:48 49:55 49:50 51:53 54:55"));
    ("test/statement.txt / For loops",
     ("for a, b in woop():\010  doStuff(b, a)", true,
      "Script(ForStatement(for,VariableName,\",\",VariableName,in,CallExpression(VariableName,ArgList(\"(\",\")\")),Body(\":\",ExpressionStatement(CallExpression(VariableName,ArgList(\"(\",VariableName,\",\",VariableName,\")\"))))))",
      "0:35 0:35 0:3 4:5 5:6 7:8 9:11 12:18 12:16 16:18 16:17 17:18 18:35 18:19 22:35 22:35 22:29 29:35 29:30 30:31 31:32 33:34 34:35"));
    ("test/statement.txt / Try statements",
     ("try:\010  pass\010except SomeException as e:\010  pass\010except OtherException:\010  pass\010else:\010  pass\010finally:\010  pass", true,
      "Script(TryStatement(try,Body(\":\",PassStatement(pass)),except,VariableName,as,VariableName,Body(\":\",PassStatement(pass)),except,VariableName,Body(\":\",PassStatement(pass)),else,Body(\":\",PassStatement(pass)),finally,Body(\":\",PassStatement(pass))))",
      "0:104 0:104 0:3 3:12 3:4 7:11 7:11 12:18 19:32 33:35 36:37 37:46 37:38 41:45 41:45 46:52 53:67 67:76 67:68 71:75 71:75 76:80 80:89 80:81 84:88 84:88 89:96 96:104 96:97 100:104 100:104"));
    ("test/statement.txt / With statements",
     ("with open(\"x\") as file:\010  pass\010async with foo as bar:\010  pass\010with (open('a') as f, open('b') as g):\010  pass", true,
      "Script(WithStatement(with,CallExpression(VariableName,ArgList(\"(\",String,\")\")),as,VariableName,Body(\":\",PassStatement(pass))),WithStatement(async,with,VariableName,as,VariableName,Body(\":\",PassStatement(pass))),WithStatement(with,\"(\",CallExpression(VariableName,ArgList(\"(\",String,\")\")),as,VariableName,\",\",CallExpression(VariableName,ArgList(\"(\",String,\")\")),as,VariableName,\")\",Body(\":\",PassStatement(pass))))",
      "0:106 0:31 0:4 5:14 5:9 9:14 9:10 10:13 13:14 15:17 18:22 22:31 22:23 26:30 26:30 31:61 31:36 37:41 42:45 46:48 49:52 52:61 52:53 56:60 56:60 61:106 61:65 66:67 67:76 67:71 71:76 71:72 72:75 75:76 77:79 80:81 81:82 83:92 83:87 87:92 87:88 88:91 91:92 93:95 96:97 97:98 98:106 98:99 102:106 102:106"));
    ("test/statement.txt / Class definition",
     ("class Foo:\010  prop = 0\010  def __init__(self):\010    pass\010  def plus(self):\010    self.prop += 1\010\010class Bar(Foo): pass", true,
      "Script(ClassDefinition(class,VariableName,Body(\":\",AssignStatement(VariableName,AssignOp,Number),FunctionDefinition(def,VariableName,ParamList(\"(\",VariableName,\")\"),Body(\":\",PassStatement(pass))),FunctionDefinition(def,VariableName,ParamList(\"(\",VariableName,\")\"),Body(\":\",UpdateStatement(MemberExpression(VariableName,\".\",PropertyName),UpdateOp,Number))))),ClassDefinition(class,VariableName,ArgList(\"(\",VariableName,\")\"),Body(\":\",PassStatement(pass))))",
      "0:111 0:90 0:5 6:9 9:90 9:10 13:21 13:17 18:19 20:21 24:53 24:27 28:36 36:42 36:37 37:41 41:42 42:53 42:43 48:52 48:52 55:90 55:58 59:63 63:69 63:64 64:68 68:69 69:90 69:70 75:89 75:84 75:79 79:80 80:84 85:87 88:89 91:111 91:96 97:100 100:105 100:101 101:104 104:105 105:111 105:106 107:111 107:111"));
    ("test/statement.txt / Scope statements",
     ("global a\010nonlocal b, c", true,
      "Script(ScopeStatement(global,VariableName),ScopeStatement(nonlocal,VariableName,\",\",VariableName))",
      "0:22 0:8 0:6 7:8 9:22 9:17 18:19 19:20 21:22"));
    ("test/statement.txt / Decorators",
     ("@Something.X\010def f(): pass\010\010@Other(arg1, arg2)\010class C: pass", true,
      "Script(DecoratedStatement(Decorator(At,VariableName,\".\",VariableName),FunctionDefinition(def,VariableName,ParamList(\"(\",\")\"),Body(\":\",PassStatement(pass)))),DecoratedStatement(Decorator(At,VariableName,ArgList(\"(\",VariableName,\",\",VariableName,\")\")),ClassDefinition(class,VariableName,Body(\":\",PassStatement(pass)))))",
      "0:60 0:27 0:13 0:1 1:10 10:11 11:12 13:27 13:16 17:18 18:20 18:19 19:20 20:27 20:21 22:26 22:26 28:60 28:47 28:29 29:34 34:46 34:35 35:39 39:40 41:45 45:46 47:60 47:52 53:54 54:60 54:55 56:60 56:60"));
    ("test/statement.txt / Small statements",
     ("def x(): return 5\010raise Exception(\"woop\")\010while False:\010  break\010  continue\010assert 1 == 2\010del x[2]", true,
      "Script(FunctionDefinition(def,VariableName,ParamList(\"(\",\")\"),Body(\":\",ReturnStatement(return,Number))),RaiseStatement(raise,CallExpression(VariableName,ArgList(\"(\",String,\")\"))),WhileStatement(while,Boolean,Body(\":\",BreakStatement(break),ContinueStatement(continue))),AssertStatement(assert,BinaryExpression(Number,CompareOp,Number)),DeleteStatement(del,MemberExpression(VariableName,\"[\",Number,\"]\")))",
      "0:96 0:18 0:3 4:5 5:7 5:6 6:7 7:18 7:8 9:17 9:15 16:17 18:41 18:23 24:41 24:33 33:41 33:34 34:40 40:41 42:74 42:47 48:53 53:74 53:54 57:62 57:62 65:73 65:73 74:87 74:80 81:87 81:82 83:85 86:87 88:96 88:91 92:96 92:93 93:94 94:95 95:96"));
    ("test/statement.txt / Import statements",
     ("import datetime\010from something.other import one, two", true,
      "Script(ImportStatement(import,VariableName),ImportStatement(from,VariableName,\".\",VariableName,import,VariableName,\",\",VariableName))",
      "0:52 0:15 0:6 7:15 16:52 16:20 21:30 30:31 31:36 37:43 44:47 47:48 49:52"));
    ("test/statement.txt / One-line small statements",
     ("x; y(); z = 2\010raise \"oh\"", true,
      "Script(StatementGroup(ExpressionStatement(VariableName),\";\",ExpressionStatement(CallExpression(VariableName,ArgList(\"(\",\")\"))),\";\",AssignStatement(VariableName,AssignOp,Number)),RaiseStatement(raise,String))",
      "0:24 0:14 0:1 0:1 1:2 3:6 3:6 3:4 4:6 4:5 5:6 6:7 8:13 8:9 10:11 12:13 14:24 14:19 20:24"));
    ("test/statement.txt / Nested bodies",
     ("def x():\010  ok\010  if not ok:\010    while True:\010      one\010      two\010  three\010  if None:\010    four\010  else:\010    five\010  six\010seven", true,
      "Script(FunctionDefinition(def,VariableName,ParamList(\"(\",\")\"),Body(\":\",ExpressionStatement(VariableName),IfStatement(if,UnaryExpression(not,VariableName),Body(\":\",WhileStatement(while,Boolean,Body(\":\",ExpressionStatement(VariableName),ExpressionStatement(VariableName))))),ExpressionStatement(VariableName),IfStatement(if,None,Body(\":\",ExpressionStatement(VariableName)),else,Body(\":\",ExpressionStatement(VariableName))),ExpressionStatement(VariableName))),ExpressionStatement(VariableName))",
      "0:119 0:114 0:3 4:5 5:7 5:6 6:7 7:114 7:8 11:13 11:13 16:63 16:18 19:25 19:22 23:25 25:63 25:26 31:63 31:36 37:41 41:63 41:42 49:52 49:52 59:62 59:62 65:70 65:70 73:108 73:75 76:80 80:91 80:81 86:90 86:90 93:97 97:108 97:98 103:107 103:107 110:113 110:113 114:119 114:119"));
    ("test/statement.txt / Empty and commented lines",
     ("if None:\010  one\010\010  two\010\010  four\010# comment\010  five\010six", true,
      "Script(IfStatement(if,None,Body(\":\",ExpressionStatement(VariableName),ExpressionStatement(VariableName),ExpressionStatement(VariableName),Comment,ExpressionStatement(VariableName))),ExpressionStatement(VariableName))",
      "0:50 0:47 0:2 3:7 7:47 7:8 11:14 11:14 18:21 18:21 25:29 25:29 30:39 42:46 42:46 47:50 47:50"));
    ("test/statement.txt / Script ending in a comment",
     ("x = 1\010\010# End", true,
      "Script(AssignStatement(VariableName,AssignOp,Number),Comment)",
      "0:12 0:5 0:1 2:3 4:5 7:12"));
    ("test/statement.txt / Escaped newlines",
     ("x = 1 + \\\010  2", true,
      "Script(AssignStatement(VariableName,AssignOp,BinaryExpression(Number,ArithOp,Number)))",
      "0:13 0:13 0:1 2:3 4:13 4:5 6:7 12:13"));
    ("test/statement.txt / Python 2 compatibility",
     ("print \"hi\"\010print(print.something)\010\010try:\010  raise Exception, \"foo\"\010except Exception, foo:\010  pass", true,
      "Script(PrintStatement(print,String),ExpressionStatement(CallExpression(VariableName,ArgList(\"(\",MemberExpression(VariableName,\".\",PropertyName),\")\"))),TryStatement(try,Body(\":\",RaiseStatement(raise,VariableName,\",\",String)),except,VariableName,\",\",VariableName,Body(\":\",PassStatement(pass))))",
      "0:94 0:10 0:5 6:10 11:33 11:33 11:16 16:33 16:17 17:32 17:22 22:23 23:32 32:33 35:94 35:38 38:65 38:39 42:64 42:47 48:57 57:58 59:64 65:71 72:81 81:82 83:86 86:94 86:87 90:94 90:94"));
    ("test/statement.txt / Require indentation on body",
     ("def foo():\010pass", false,
      "Script(FunctionDefinition(def,VariableName,ParamList(\"(\",\")\"),Body(\":\",\226\154\160)),PassStatement(pass))",
      "0:15 0:11 0:3 4:7 7:9 7:8 8:9 9:11 9:10 11:11 11:15 11:15"));
    ("test/statement.txt / Nested else",
     ("if a:\010  if b:\010    pass\010else:\010  pass", true,
      "Script(IfStatement(if,VariableName,Body(\":\",IfStatement(if,VariableName,Body(\":\",PassStatement(pass)))),else,Body(\":\",PassStatement(pass))))",
      "0:35 0:35 0:2 3:4 4:23 4:5 8:23 8:10 11:12 12:23 12:13 18:22 18:22 23:27 27:35 27:28 31:35 31:35"));
    ("test/statement.txt / Self not reserved",
     ("self = True", true,
      "Script(AssignStatement(VariableName,AssignOp,Boolean))",
      "0:11 0:11 0:4 5:6 7:11"));
    ("test/statement.txt / Trailing whitespace in block",
     ("def x():\010  one\010  \010  two", true,
      "Script(FunctionDefinition(def,VariableName,ParamList(\"(\",\")\"),Body(\":\",ExpressionStatement(VariableName),ExpressionStatement(VariableName))))",
      "0:23 0:23 0:3 4:5 5:7 5:6 6:7 7:23 7:8 11:14 11:14 20:23 20:23"));
    ("test/statement.txt / Can handle tab indentation",
     ("class Employee:\010\009first_name: str\010        last_name: str\010\010\009def __init__(self, a):\010\009\009self.first_name = a\010\009  \009self.last_name = a", true,
      "Script(ClassDefinition(class,VariableName,Body(\":\",AssignStatement(VariableName,TypeDef(\":\",VariableName)),AssignStatement(VariableName,TypeDef(\":\",VariableName)),FunctionDefinition(def,VariableName,ParamList(\"(\",VariableName,\",\",VariableName,\")\"),Body(\":\",AssignStatement(MemberExpression(VariableName,\".\",PropertyName),AssignOp,VariableName),AssignStatement(MemberExpression(VariableName,\".\",PropertyName),AssignOp,VariableName))))))",
      "0:125 0:125 0:5 6:14 14:125 14:15 17:32 17:27 27:32 27:28 29:32 41:55 41:50 50:55 50:51 52:55 58:125 58:61 62:70 70:79 70:71 71:75 75:76 77:78 78:79 79:125 79:80 83:102 83:98 83:87 87:88 88:98 99:100 101:102 107:125 107:121 107:111 111:112 112:121 122:123 124:125"));
    ("test/statement.txt / Parses match statements",
     ("match foo:\010  case 1:\010    pass\010  case Point(\"a\", True) as z | a.b | {x: None, **y}:\010    pass\010  case [a, b, *rest] | (p, q):\010    pass\010  case (1, 2) if bar == 2:\010    pass", true,
      "Script(MatchStatement(match,VariableName,MatchBody(\":\",MatchClause(case,LiteralPattern(Number),Body(\":\",PassStatement(pass))),MatchClause(case,OrPattern(AsPattern(ClassPattern(VariableName,PatternArgList(\"(\",LiteralPattern(String),\",\",LiteralPattern(Boolean),\")\")),as,VariableName),LogicOp,AttributePattern(VariableName,\".\",PropertyName),LogicOp,MappingPattern(\"{\",VariableName,\":\",LiteralPattern(None),\",\",\"**\",CapturePattern(VariableName),\"}\")),Body(\":\",PassStatement(pass))),MatchClause(case,OrPattern(SequencePattern(\"[\",CapturePattern(VariableName),\",\",CapturePattern(VariableName),\",\",StarPattern(\"*\",CapturePattern(VariableName)),\"]\"),LogicOp,SequencePattern(\"(\",CapturePattern(VariableName),\",\",CapturePattern(VariableName),\")\")),Body(\":\",PassStatement(pass))),MatchClause(case,SequencePattern(\"(\",LiteralPattern(Number),\",\",LiteralPattern(Number),\")\"),Guard(if,BinaryExpression(VariableName,CompareOp,Number)),Body(\":\",PassStatement(pass))))))",
      "0:167 0:167 0:5 6:9 9:167 9:10 13:30 13:17 18:19 18:19 19:30 19:20 25:29 25:29 32:92 32:36 37:81 37:58 37:53 37:42 42:53 42:43 43:46 43:46 46:47 48:52 48:52 52:53 54:56 57:58 59:60 61:64 61:62 62:63 63:64 65:66 67:81 67:68 68:69 69:70 71:75 71:75 75:76 77:79 79:80 79:80 80:81 81:92 81:82 87:91 87:91 94:132 94:98 99:121 99:112 99:100 100:101 100:101 101:102 103:104 103:104 104:105 106:111 106:107 107:111 107:111 111:112 113:114 115:121 115:116 116:117 116:117 117:118 119:120 119:120 120:121 121:132 121:122 127:131 127:131 134:167 134:138 139:145 139:140 140:141 140:141 141:142 143:144 143:144 144:145 146:157 146:148 149:157 149:152 153:155 156:157 157:167 157:158 163:167 163:167"));
    ("test/statement.txt / Type Params",
     ("class ClassA[T: str]:\010  def method1(self) -> T:\010    pass\010\010def func[**T](a: T, b: T) -> T:\010  pass", true,
      "Script(ClassDefinition(class,VariableName,TypeParamList(\"[\",TypeParam(VariableName,TypeDef(\":\",VariableName)),\"]\"),Body(\":\",FunctionDefinition(def,VariableName,ParamList(\"(\",VariableName,\")\"),TypeDef(VariableName),Body(\":\",PassStatement(pass))))),FunctionDefinition(def,VariableName,TypeParamList(\"[\",TypeParam(\"**\",VariableName),\"]\"),ParamList(\"(\",VariableName,TypeDef(\":\",VariableName),\",\",VariableName,TypeDef(\":\",VariableName),\")\"),TypeDef(VariableName),Body(\":\",PassStatement(pass))))",
      "0:96 0:57 0:5 6:12 12:20 12:13 13:19 13:14 14:19 14:15 16:19 19:20 20:57 20:21 24:57 24:27 28:35 35:41 35:36 36:40 40:41 42:46 45:46 46:57 46:47 52:56 52:56 58:96 58:61 62:66 66:71 66:67 67:70 67:69 69:70 70:71 71:83 71:72 72:73 73:76 73:74 75:76 76:77 78:79 79:82 79:80 81:82 82:83 84:88 87:88 88:96 88:89 92:96 92:96"));
    ("test/statement.txt / Type Definition",
     ("type Point = tuple[float, float]", true,
      "Script(TypeDefinition(type,VariableName,MemberExpression(VariableName,\"[\",VariableName,\",\",VariableName,\"]\")))",
      "0:32 0:32 0:4 5:10 13:32 13:18 18:19 19:24 24:25 26:31 31:32"));
    ("test/statement.txt / Rest arg with type",
     ("def f(*args: tuple[int]) -> int:\010  return 1", true,
      "Script(FunctionDefinition(def,VariableName,ParamList(\"(\",\"*\",VariableName,TypeDef(\":\",MemberExpression(VariableName,\"[\",VariableName,\"]\")),\")\"),TypeDef(VariableName),Body(\":\",ReturnStatement(return,Number))))",
      "0:43 0:43 0:3 4:5 5:24 5:6 6:7 7:11 11:23 11:12 13:23 13:18 18:19 19:22 22:23 23:24 25:31 28:31 31:43 31:32 35:43 35:41 42:43"));
  ]
