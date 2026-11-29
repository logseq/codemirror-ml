(* Syntax cases from @codemirror/lang-jinja 6.0.1, test/examples.txt,
   e317d9b9da2ab0e04ad8f181348870ca44c18e1c.
   Copyright (C) 2025 by Marijn Haverbeke and others. See the package LICENSE.
   The pinned @lezer/generator fileTests runner passed all examples before
   capturing the complete trees and UTF-16 spans from jinjaLanguage.parser. *)

let examples_cases =
  [
    ( "examples Comments",
      ("{# Just a comment #}\nNot a comment", true,
       "Template(Comment(\"{#\",\"#}\"),Text)",
       "0:34 0:20 0:2 18:20 20:34") );
    ( "examples Interpolation",
      ("{{ a }}\n{{ a | upper }}", true,
       "Template(Interpolation(\"{{\",VariableName,\"}}\"),Text,Interpolation(\"{{\",FilterExpression(VariableName,FilterOp,FilterName),\"}}\"))",
       "0:23 0:7 0:2 3:4 5:7 7:8 8:23 8:10 11:20 11:12 13:14 15:20 21:23") );
    ( "examples If",
      ("{% if a %}A{% endif %}\n{% if a %}A{% elif b %}B{% else %}C{% endif %}", true,
       "Template(IfStatement(Tag(\"{%\",if,VariableName,\"%}\"),Text,EndTag(\"{%\",endif,\"%}\")),Text,IfStatement(Tag(\"{%\",if,VariableName,\"%}\"),Text,Tag(\"{%\",elif,VariableName,\"%}\"),Text,Tag(\"{%\",else,\"%}\"),Text,EndTag(\"{%\",endif,\"%}\")))",
       "0:69 0:22 0:10 0:2 3:5 6:7 8:10 10:11 11:22 11:13 14:19 20:22 22:23 23:69 23:33 23:25 26:28 29:30 31:33 33:34 34:46 34:36 37:41 42:43 44:46 46:47 47:57 47:49 50:54 55:57 57:58 58:69 58:60 61:66 67:69") );
    ( "examples For",
      ("{% for user in users %}<li>{{ user.name }}</li>{% endfor %}\n{% for key, value in my_dict | dictsort %}{{ loop.index }}{% endfor %}\n{% for x in y recursive %}...{% endfor %}", true,
       "Template(ForStatement(Tag(\"{%\",for,Definition,in,VariableName,\"%}\"),Text,Interpolation(\"{{\",MemberExpression(VariableName,\".\",PropertyName),\"}}\"),Text,EndTag(\"{%\",endfor,\"%}\")),Text,ForStatement(Tag(\"{%\",for,Definition,\",\",Definition,in,FilterExpression(VariableName,FilterOp,FilterName),\"%}\"),Interpolation(\"{{\",MemberExpression(loop,\".\",PropertyName),\"}}\"),EndTag(\"{%\",endfor,\"%}\")),Text,ForStatement(Tag(\"{%\",for,Definition,in,VariableName,recursive,\"%}\"),Text,EndTag(\"{%\",endfor,\"%}\")))",
       "0:172 0:59 0:23 0:2 3:6 7:11 12:14 15:20 21:23 23:27 27:42 27:29 30:39 30:34 34:35 35:39 40:42 42:47 47:59 47:49 50:56 57:59 59:60 60:130 60:102 60:62 63:66 67:70 70:71 72:77 78:80 81:99 81:88 89:90 91:99 100:102 102:118 102:104 105:115 105:109 109:110 110:115 116:118 118:130 118:120 121:127 128:130 130:131 131:172 131:157 131:133 134:137 138:139 140:142 143:144 145:154 155:157 157:160 160:172 160:162 163:169 170:172") );
    ( "examples Raw",
      ("{% raw %} {% for not really %} {{ ? }} {% endraw %}\nDone", true,
       "Template(RawStatement(Tag(\"{%\",raw,\"%}\"),RawText,EndTag(\"{%\",endraw,\"%}\")),Text)",
       "0:56 0:51 0:9 0:2 3:6 7:9 9:39 39:51 39:41 42:48 49:51 51:56") );
    ( "examples Dashes on tags",
      ("{%- if y -%} ... {%- endif -%}", true,
       "Template(IfStatement(Tag(\"{%\",if,VariableName,\"%}\"),Text,EndTag(\"{%\",endif,\"%}\")))",
       "0:30 0:30 0:12 0:3 4:6 7:8 9:12 12:17 17:30 17:20 21:26 27:30") );
    ( "examples Block",
      ("{% block head %}{{ self.title}}{% endblock %}\n{% block body scoped required %}...{% endblock body %}", true,
       "Template(BlockStatement(Tag(\"{%\",block,Definition,\"%}\"),Interpolation(\"{{\",MemberExpression(self,\".\",PropertyName),\"}}\"),EndTag(\"{%\",endblock,\"%}\")),Text,BlockStatement(Tag(\"{%\",block,Definition,scoped,required,\"%}\"),Text,EndTag(\"{%\",endblock,Definition,\"%}\")))",
       "0:100 0:45 0:16 0:2 3:8 9:13 14:16 16:31 16:18 19:29 19:23 23:24 24:29 29:31 31:45 31:33 34:42 43:45 45:46 46:100 46:78 46:48 49:54 55:59 60:66 67:75 76:78 78:81 81:100 81:83 84:92 93:97 98:100") );
    ( "examples Extends",
      ("{% extends \"/a/file\" %}", true,
       "Template(Tag(\"{%\",TagName,StringLiteral,\"%}\"))",
       "0:23 0:23 0:2 3:10 11:20 21:23") );
    ( "examples Macro",
      ("{% macro input(name, type='text', size=20) -%}...{%- endmacro %}", true,
       "Template(MacroStatement(Tag(\"{%\",macro,Definition,ParamList(\"(\",Definition,\",\",OptionalParameter(Definition,AssignOp,StringLiteral),\",\",OptionalParameter(Definition,AssignOp,NumberLiteral),\")\"),\"%}\"),Text,EndTag(\"{%\",endmacro,\"%}\")))",
       "0:64 0:64 0:46 0:2 3:8 9:14 14:42 14:15 15:19 19:20 21:32 21:25 25:26 26:32 32:33 34:41 34:38 38:39 39:41 41:42 43:46 46:49 49:64 49:52 53:61 62:64") );
    ( "examples Call",
      ("{% call render_dialog('Hello World') %}...{% endcall %}\n{% call(user) dump_users(list_of_user) %}...{% endcall %}", true,
       "Template(CallStatement(Tag(\"{%\",call,VariableName,ArgumentList(\"(\",StringLiteral,\")\"),\"%}\"),Text,EndTag(\"{%\",endcall,\"%}\")),Text,CallStatement(Tag(\"{%\",call,ParamList(\"(\",Definition,\")\"),VariableName,ArgumentList(\"(\",VariableName,\")\"),\"%}\"),Text,EndTag(\"{%\",endcall,\"%}\")))",
       "0:113 0:55 0:39 0:2 3:7 8:21 21:36 21:22 22:35 35:36 37:39 39:42 42:55 42:44 45:52 53:55 55:56 56:113 56:97 56:58 59:63 63:69 63:64 64:68 68:69 70:80 80:94 80:81 81:93 93:94 95:97 97:100 100:113 100:102 103:110 111:113") );
    ( "examples Filter",
      ("{% filter upper %}aaah{% endfilter %}\n{% filter join(\",\") %}...{% endfilter %}", true,
       "Template(FilterStatement(Tag(\"{%\",filter,FilterName,\"%}\"),Text,EndTag(\"{%\",endfilter,\"%}\")),Text,FilterStatement(Tag(\"{%\",filter,FilterCall(FilterName,ArgumentList(\"(\",StringLiteral,\")\")),\"%}\"),Text,EndTag(\"{%\",endfilter,\"%}\")))",
       "0:78 0:37 0:18 0:2 3:9 10:15 16:18 18:22 22:37 22:24 25:34 35:37 37:38 38:78 38:60 38:40 41:47 48:57 48:52 52:57 52:53 53:56 56:57 58:60 60:63 63:78 63:65 66:75 76:78") );
    ( "examples Assignment",
      ("{% set a = b %}\n{% set key, value = c() %}\n{% set d %}...{% endset %}", true,
       "Template(Tag(\"{%\",set,Definition,AssignOp,VariableName,\"%}\"),Text,Tag(\"{%\",set,Definition,\",\",Definition,AssignOp,CallExpression(VariableName,ArgumentList(\"(\",\")\")),\"%}\"),Text,SetStatement(Tag(\"{%\",set,Definition,\"%}\"),Text,EndTag(\"{%\",endset,\"%}\")))",
       "0:69 0:15 0:2 3:6 7:8 9:10 11:12 13:15 15:16 16:42 16:18 19:22 23:26 26:27 28:33 34:35 36:39 36:37 37:39 37:38 38:39 40:42 42:43 43:69 43:54 43:45 46:49 50:51 52:54 54:57 57:69 57:59 60:66 67:69") );
    ( "examples Include",
      ("{% include \"foo.html\" %}\n{% include \"bar.html\" without context %}\n{% include \"quux.html\" ignore missing with context %}", true,
       "Template(Tag(\"{%\",include,StringLiteral,\"%}\"),Text,Tag(\"{%\",include,StringLiteral,without,context,\"%}\"),Text,Tag(\"{%\",include,StringLiteral,ignore,missing,with,context,\"%}\"))",
       "0:119 0:24 0:2 3:10 11:21 22:24 24:25 25:65 25:27 28:35 36:46 47:54 55:62 63:65 65:66 66:119 66:68 69:76 77:88 89:95 96:103 104:108 109:116 117:119") );
    ( "examples Import",
      ("{% import 'forms.html' as forms %}\n{% from 'forms.html' import input as input_field, textarea %}", true,
       "Template(Tag(\"{%\",import,StringLiteral,as,Definition,\"%}\"),Text,Tag(\"{%\",from,StringLiteral,import,ImportItem(VariableName,as,Definition),\",\",ImportItem(Definition),\"%}\"))",
       "0:96 0:34 0:2 3:9 10:22 23:25 26:31 32:34 34:35 35:96 35:37 38:42 43:55 56:62 63:83 63:68 69:71 72:83 83:84 85:93 85:93 94:96") );
    ( "examples Translation",
      ("{% trans %}Hello, {{ user }}!{% endtrans %}\n{% trans user=user.username %}...{% pluralize user %}...{% endtrans %}", true,
       "Template(TransStatement(Tag(\"{%\",trans,\"%}\"),Text,Interpolation(\"{{\",VariableName,\"}}\"),Text,EndTag(\"{%\",endtrans,\"%}\")),Text,TransStatement(Tag(\"{%\",trans,Definition,AssignOp,MemberExpression(VariableName,\".\",PropertyName),\"%}\"),Text,Tag(\"{%\",pluralize,VariableName,\"%}\"),Text,EndTag(\"{%\",endtrans,\"%}\")))",
       "0:114 0:43 0:11 0:2 3:8 9:11 11:18 18:28 18:20 21:25 26:28 28:29 29:43 29:31 32:40 41:43 43:44 44:114 44:74 44:46 47:52 53:57 57:58 58:71 58:62 62:63 63:71 72:74 74:77 77:97 77:79 80:89 90:94 95:97 97:100 100:114 100:102 103:111 112:114") );
    ( "examples With",
      ("{% with %}...{% endwith %}\n{% with a={}, b=[] %}...{% endwith %}", true,
       "Template(WithStatement(Tag(\"{%\",with,\"%}\"),Text,EndTag(\"{%\",endwith,\"%}\")),Text,WithStatement(Tag(\"{%\",with,Definition,AssignOp,DictExpression,\",\",Definition,AssignOp,ArrayExpression,\"%}\"),Text,EndTag(\"{%\",endwith,\"%}\")))",
       "0:64 0:26 0:10 0:2 3:7 8:10 10:13 13:26 13:15 16:23 24:26 26:27 27:64 27:48 27:29 30:34 35:36 36:37 37:39 39:40 41:42 42:43 43:45 46:48 48:51 51:64 51:53 54:61 62:64") );
    ( "examples Autoescape",
      ("{% autoescape true %}\n    Autoescaping is active within this block\n{% endautoescape %}", true,
       "Template(AutoescapeStatement(Tag(\"{%\",autoescape,BooleanLiteral,\"%}\"),Text,EndTag(\"{%\",endautoescape,\"%}\")))",
       "0:86 0:86 0:21 0:2 3:13 14:18 19:21 21:67 67:86 67:69 70:83 84:86") );
    ( "examples Literals",
      ("{% set x = 1 + -1.5 + +5e-3 %}\n{% set y = \"hello\\nworld\" %}", true,
       "Template(Tag(\"{%\",set,Definition,AssignOp,BinaryExpression(BinaryExpression(NumberLiteral,ArithOp,NumberLiteral),ArithOp,NumberLiteral),\"%}\"),Text,Tag(\"{%\",set,Definition,AssignOp,StringLiteral,\"%}\"))",
       "0:59 0:30 0:2 3:6 7:8 9:10 11:27 11:19 11:12 13:14 15:19 20:21 22:27 28:30 30:31 31:59 31:33 34:37 38:39 40:41 42:56 57:59") );
    ( "examples Booleans",
      ("{% if true %}{% elif false %}{% endif %}", true,
       "Template(IfStatement(Tag(\"{%\",if,BooleanLiteral,\"%}\"),Tag(\"{%\",elif,BooleanLiteral,\"%}\"),EndTag(\"{%\",endif,\"%}\")))",
       "0:40 0:40 0:13 0:2 3:5 6:10 11:13 13:29 13:15 16:20 21:26 27:29 29:40 29:31 32:37 38:40") );
    ( "examples Data Structures",
      ("{% set x = [(1, 2), {\"a\": 1, \"b\": 22}, (), []] %}", true,
       "Template(Tag(\"{%\",set,Definition,AssignOp,ArrayExpression(TupleExpression(\"(\",NumberLiteral,\",\",NumberLiteral,\")\"),\",\",DictExpression(Entry(StringLiteral,\":\",NumberLiteral),\",\",Entry(StringLiteral,\":\",NumberLiteral)),\",\",TupleExpression(\"(\",\")\"),\",\",ArrayExpression),\"%}\"))",
       "0:49 0:49 0:2 3:6 7:8 9:10 11:46 12:18 12:13 13:14 14:15 16:17 17:18 18:19 20:37 21:27 21:24 24:25 26:27 27:28 29:36 29:32 32:33 34:36 37:38 39:41 39:40 40:41 41:42 43:45 47:49") );
    ( "examples Operators",
      ("{% if not 1 - 1 ** 3 == 0 or a * b < 5 and c % 2 >= 1 %}\n  wow\n{% elif a in b() %}\n  ok {{ u ~ v }}\n{% endif %}", true,
       "Template(IfStatement(Tag(\"{%\",if,BinaryExpression(NotExpression(not,BinaryExpression(BinaryExpression(NumberLiteral,ArithOp,BinaryExpression(NumberLiteral,ArithOp,NumberLiteral)),CompareOp,NumberLiteral)),or,BinaryExpression(BinaryExpression(BinaryExpression(VariableName,ArithOp,VariableName),CompareOp,NumberLiteral),and,BinaryExpression(BinaryExpression(VariableName,ArithOp,NumberLiteral),CompareOp,NumberLiteral))),\"%}\"),Text,Tag(\"{%\",elif,BinaryExpression(VariableName,in,CallExpression(VariableName,ArgumentList(\"(\",\")\"))),\"%}\"),Text,Interpolation(\"{{\",BinaryExpression(VariableName,ConcatOp,VariableName),\"}}\"),Text,EndTag(\"{%\",endif,\"%}\")))",
       "0:111 0:111 0:56 0:2 3:5 6:53 6:25 6:9 10:25 10:20 10:11 12:13 14:20 14:15 16:18 19:20 21:23 24:25 26:28 29:53 29:38 29:34 29:30 31:32 33:34 35:36 37:38 39:42 43:53 43:48 43:44 45:46 47:48 49:51 52:53 54:56 56:63 63:82 63:65 66:70 71:79 71:72 73:75 76:79 76:77 77:79 77:78 78:79 80:82 82:88 88:99 88:90 91:96 91:92 93:94 95:96 97:99 99:100 100:111 100:102 103:108 109:111") );
    ( "examples Is Operator",
      ("{% set x = a is something %}\n{% set x = a is divisibleby 3 %}", true,
       "Template(Tag(\"{%\",set,Definition,AssignOp,BinaryExpression(VariableName,is,VariableName),\"%}\"),Text,Tag(\"{%\",set,Definition,AssignOp,BinaryExpression(VariableName,is,VariableName,NumberLiteral),\"%}\"))",
       "0:61 0:28 0:2 3:6 7:8 9:10 11:25 11:12 13:15 16:25 26:28 28:29 29:61 29:31 32:35 36:37 38:39 40:58 40:41 42:44 45:56 57:58 59:61") );
    ( "examples Properties",
      ("{% set u = a.b.c ~ c[\"d\"] %}", true,
       "Template(Tag(\"{%\",set,Definition,AssignOp,BinaryExpression(MemberExpression(MemberExpression(VariableName,\".\",PropertyName),\".\",PropertyName),ConcatOp,SubscriptExpression(VariableName,StringLiteral)),\"%}\"))",
       "0:28 0:28 0:2 3:6 7:8 9:10 11:25 11:16 11:14 11:12 12:13 13:14 14:15 15:16 17:18 19:25 19:20 21:24 26:28") );
    ( "examples Call expression",
      ("{% set a = foo(1, b=bar(4)) %}", true,
       "Template(Tag(\"{%\",set,Definition,AssignOp,CallExpression(VariableName,ArgumentList(\"(\",NumberLiteral,\",\",NamedArgument(VariableName,AssignOp,CallExpression(VariableName,ArgumentList(\"(\",NumberLiteral,\")\"))),\")\")),\"%}\"))",
       "0:30 0:30 0:2 3:6 7:8 9:10 11:27 11:14 14:27 14:15 15:16 16:17 18:26 18:19 19:20 20:26 20:23 23:26 23:24 24:25 25:26 26:27 28:30") );
    ( "examples If expression",
      ("{% set i = a if b + 3 else not d %}", true,
       "Template(Tag(\"{%\",set,Definition,AssignOp,ConditionalExpression(VariableName,if,BinaryExpression(VariableName,ArithOp,NumberLiteral),else,NotExpression(not,VariableName)),\"%}\"))",
       "0:35 0:35 0:2 3:6 7:8 9:10 11:32 11:12 13:15 16:21 16:17 18:19 20:21 22:26 27:32 27:30 31:32 33:35") );
  ]
