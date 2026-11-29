(* Data from @lezer/markdown 1.8.2, test/test-markdown.ts and
   test/test-extension.ts, at 8d0600bd5aaf3b16c54399c0c19aa833079a9534.
   Copyright (C) 2020 by Marijn Haverbeke <marijn@haverbeke.berlin> and others.
   MIT licensed. See LICENSE. *)

(* CommonMark 0.29 cases use upstream's annotated source notation. The OCaml
   literals preserve the evaluated JavaScript template strings byte for byte. *)

let commonmark =
  [
    ("Tabs (example 1)", "\n\t{CB:{cT:foo\tbaz\t\tbim}}\n");
    ("Tabs (example 2)", "\n  \t{CB:{cT:foo\tbaz\t\tbim}}\n");
    ("Tabs (example 3)", "\n    {CB:{cT:a\ta\n}    {cT:\225\189\144\ta}}\n");
    ("Tabs (example 4)", "\n{BL:{LI:  {l:-} {P:foo}\n\n\t{P:bar}}}\n");
    ("Tabs (example 5)", "\n{BL:{LI:{l:-} {P:foo}\n\n\t\t{CB:{cT:bar}}}}\n");
    ("Tabs (example 6)", "\n{Q:{q:>}\t\t{CB:{cT:foo}}}\n");
    ("Tabs (example 7)", "\n{BL:{LI:{l:-}\t\t{CB:{cT:foo}}}}\n");
    ("Tabs (example 8)", "\n    {CB:{cT:foo\n}\t{cT:bar}}\n");
    ( "Tabs (example 9)",
      "\n\
       {BL:{LI: {l:-} {P:foo}\n\
      \   {BL:{LI:{l:-} {P:bar}\n\
       \t {BL:{LI:{l:-} {P:baz}}}}}}}\n" );
    ("Tabs (example 10)", "\n{H1:{h:#}\tFoo}\n");
    ("Tabs (example 11)", "\n{HR:*\t*\t*\t}\n");
    ( "Precedence (example 12)",
      "\n{BL:{LI:{l:-} {P:`one}}\n{LI:{l:-} {P:two`}}}\n" );
    ("Thematic breaks (example 13)", "\n{HR:***}\n{HR:---}\n{HR:___}\n");
    ("Thematic breaks (example 14)", "\n{P:+++}\n");
    ("Thematic breaks (example 15)", "\n{P:===}\n");
    ("Thematic breaks (example 16)", "\n{P:--\n**\n__}\n");
    ("Thematic breaks (example 17)", "\n {HR:***}\n  {HR:***}\n   {HR:***}\n");
    ("Thematic breaks (example 18)", "\n    {CB:{cT:***}}\n");
    ("Thematic breaks (example 19)", "\n{P:Foo\n    ***}\n");
    ( "Thematic breaks (example 20)",
      "\n{HR:_____________________________________}\n" );
    ("Thematic breaks (example 21)", "\n {HR:- - -}\n");
    ("Thematic breaks (example 22)", "\n {HR:**  * ** * ** * **}\n");
    ("Thematic breaks (example 23)", "\n{HR:-     -      -      -}\n");
    ("Thematic breaks (example 24)", "\n{HR:- - - -    }\n");
    ( "Thematic breaks (example 25)",
      "\n{P:_ _ _ _ a}\n\n{P:a------}\n\n{P:---a---}\n" );
    ("Thematic breaks (example 26)", "\n {P:{Em:{e:*}-{e:*}}}\n");
    ( "Thematic breaks (example 27)",
      "\n{BL:{LI:{l:-} {P:foo}}}\n{HR:***}\n{BL:{LI:{l:-} {P:bar}}}\n" );
    ("Thematic breaks (example 28)", "\n{P:Foo}\n{HR:***}\n{P:bar}\n");
    ("Thematic breaks (example 29)", "\n{SH2:Foo\n{h:---}}\n{P:bar}\n");
    ( "Thematic breaks (example 30)",
      "\n{BL:{LI:{l:*} {P:Foo}}}\n{HR:* * *}\n{BL:{LI:{l:*} {P:Bar}}}\n" );
    ( "Thematic breaks (example 31)",
      "\n{BL:{LI:{l:-} {P:Foo}}\n{LI:{l:-} {HR:* * *}}}\n" );
    ( "ATX headings (example 32)",
      "\n\
       {H1:{h:#} foo}\n\
       {H2:{h:##} foo}\n\
       {H3:{h:###} foo}\n\
       {H4:{h:####} foo}\n\
       {H5:{h:#####} foo}\n\
       {H6:{h:######} foo}\n" );
    ("ATX headings (example 33)", "\n{P:####### foo}\n");
    ("ATX headings (example 34)", "\n{P:#5 bolt}\n\n{P:#hashtag}\n");
    ("ATX headings (example 35)", "\n{P:{Esc:\\#}# foo}\n");
    ( "ATX headings (example 36)",
      "\n{H1:{h:#} foo {Em:{e:*}bar{e:*}} {Esc:\\*}baz{Esc:\\*}}\n" );
    ( "ATX headings (example 37)",
      "\n{H1:{h:#}                  foo                     }\n" );
    ( "ATX headings (example 38)",
      "\n {H3:{h:###} foo}\n  {H2:{h:##} foo}\n   {H1:{h:#} foo}\n" );
    ("ATX headings (example 39)", "\n    {CB:{cT:# foo}}\n");
    ("ATX headings (example 40)", "\n{P:foo\n    # bar}\n");
    ( "ATX headings (example 41)",
      "\n{H2:{h:##} foo {h:##}}\n  {H3:{h:###}   bar    {h:###}}\n" );
    ( "ATX headings (example 42)",
      "\n\
       {H1:{h:#} foo {h:##################################}}\n\
       {H5:{h:#####} foo {h:##}}\n" );
    ("ATX headings (example 43)", "\n{H3:{h:###} foo {h:###}     }\n");
    ("ATX headings (example 44)", "\n{H3:{h:###} foo ### b}\n");
    ("ATX headings (example 45)", "\n{H1:{h:#} foo#}\n");
    ( "ATX headings (example 46)",
      "\n\
       {H3:{h:###} foo {Esc:\\#}##}\n\
       {H2:{h:##} foo #{Esc:\\#}#}\n\
       {H1:{h:#} foo {Esc:\\#}}\n" );
    ("ATX headings (example 47)", "\n{HR:****}\n{H2:{h:##} foo}\n{HR:****}\n");
    ("ATX headings (example 48)", "\n{P:Foo bar}\n{H1:{h:#} baz}\n{P:Bar foo}\n");
    ( "ATX headings (example 49)",
      "\n{H2:{h:##} }\n{H1:{h:#}}\n{H3:{h:###} {h:###}}\n" );
    ( "Setext headings (example 50)",
      "\n\
       {SH1:Foo {Em:{e:*}bar{e:*}}\n\
       {h:=========}}\n\n\
       {SH2:Foo {Em:{e:*}bar{e:*}}\n\
       {h:---------}}\n" );
    ( "Setext headings (example 51)",
      "\n{SH1:Foo {Em:{e:*}bar\nbaz{e:*}}\n{h:====}}\n" );
    ( "Setext headings (example 52)",
      "\n  {SH1:Foo {Em:{e:*}bar\nbaz{e:*}}\t\n{h:====}}\n" );
    ( "Setext headings (example 53)",
      "\n{SH2:Foo\n{h:-------------------------}}\n\n{SH1:Foo\n{h:=}}\n" );
    ( "Setext headings (example 54)",
      "\n\
      \   {SH2:Foo\n\
       {h:---}}\n\n\
      \  {SH2:Foo\n\
       {h:-----}}\n\n\
      \  {SH1:Foo\n\
      \  {h:===}}\n" );
    ( "Setext headings (example 55)",
      "\n    {CB:{cT:Foo\n}    {cT:---\n\n}    {cT:Foo}}\n{HR:---}\n" );
    ("Setext headings (example 56)", "\n{SH2:Foo\n   {h:----}      }\n");
    ("Setext headings (example 57)", "\n{P:Foo\n    ---}\n");
    ("Setext headings (example 58)", "\n{P:Foo\n= =}\n\n{P:Foo}\n{HR:--- -}\n");
    ("Setext headings (example 59)", "\n{SH2:Foo  \n{h:-----}}\n");
    ("Setext headings (example 60)", "\n{SH2:Foo\\\n{h:----}}\n");
    ( "Setext headings (example 61)",
      "\n\
       {SH2:`Foo\n\
       {h:----}}\n\
       {P:`}\n\n\
       {SH2:<a title=\"a lot\n\
       {h:---}}\n\
       {P:of dashes\"/>}\n" );
    ("Setext headings (example 62)", "\n{Q:{q:>} {P:Foo}}\n{HR:---}\n");
    ("Setext headings (example 63)", "\n{Q:{q:>} {P:foo\nbar\n===}}\n");
    ("Setext headings (example 64)", "\n{BL:{LI:{l:-} {P:Foo}}}\n{HR:---}\n");
    ("Setext headings (example 65)", "\n{SH2:Foo\nBar\n{h:---}}\n");
    ( "Setext headings (example 66)",
      "\n{HR:---}\n{SH2:Foo\n{h:---}}\n{SH2:Bar\n{h:---}}\n{P:Baz}\n" );
    ("Setext headings (example 67)", "\n\n{P:====}\n");
    ("Setext headings (example 68)", "\n{HR:---}\n{HR:---}\n");
    ("Setext headings (example 69)", "\n{BL:{LI:{l:-} {P:foo}}}\n{HR:-----}\n");
    ("Setext headings (example 70)", "\n    {CB:{cT:foo}}\n{HR:---}\n");
    ("Setext headings (example 71)", "\n{Q:{q:>} {P:foo}}\n{HR:-----}\n");
    ("Setext headings (example 72)", "\n{SH2:{Esc:\\>} foo\n{h:------}}\n");
    ( "Setext headings (example 73)",
      "\n{P:Foo}\n\n{SH2:bar\n{h:---}}\n{P:baz}\n" );
    ("Setext headings (example 74)", "\n{P:Foo\nbar}\n\n{HR:---}\n\n{P:baz}\n");
    ("Setext headings (example 75)", "\n{P:Foo\nbar}\n{HR:* * *}\n{P:baz}\n");
    ("Setext headings (example 76)", "\n{P:Foo\nbar\n{Esc:\\-}--\nbaz}\n");
    ( "Indented code blocks (example 77)",
      "\n    {CB:{cT:a simple\n}    {cT:  indented code block}}\n" );
    ( "Indented code blocks (example 78)",
      "\n{BL:{LI:  {l:-} {P:foo}\n\n    {P:bar}}}\n" );
    ( "Indented code blocks (example 79)",
      "\n{OL:{LI:{l:1.}  {P:foo}\n\n    {BL:{LI:{l:-} {P:bar}}}}}\n" );
    ( "Indented code blocks (example 80)",
      "\n    {CB:{cT:<a/>\n}    {cT:*hi*\n\n}    {cT:- one}}\n" );
    ( "Indented code blocks (example 81)",
      "\n\
      \    {CB:{cT:chunk1\n\n\
       }    {cT:chunk2\n\
       }  {cT:\n\
       } {cT:\n\
       } {cT:\n\
       }    {cT:chunk3}}\n" );
    ( "Indented code blocks (example 82)",
      "\n    {CB:{cT:chunk1\n}      {cT:\n}    {cT:  chunk2}}\n" );
    ("Indented code blocks (example 83)", "\n{P:Foo\n    bar}\n\n");
    ("Indented code blocks (example 84)", "\n    {CB:{cT:foo}}\n{P:bar}\n");
    ( "Indented code blocks (example 85)",
      "\n\
       {H1:{h:#} Heading}\n\
      \    {CB:{cT:foo}}\n\
       {SH2:Heading\n\
       {h:------}}\n\
      \    {CB:{cT:foo}}\n\
       {HR:----}\n" );
    ( "Indented code blocks (example 86)",
      "\n    {CB:{cT:    foo\n}    {cT:bar}}\n" );
    ("Indented code blocks (example 87)", "\n    \n    {CB:{cT:foo}}\n    \n");
    ("Indented code blocks (example 88)", "\n    {CB:{cT:foo  }}\n");
    ("Fenced code blocks (example 89)", "\n{FC:{c:```}\n{cT:<\n >}\n{c:```}}\n");
    ("Fenced code blocks (example 90)", "\n{FC:{c:~~~}\n{cT:<\n >}\n{c:~~~}}\n");
    ("Fenced code blocks (example 91)", "\n{P:{C:{c:``}\nfoo\n{c:``}}}\n");
    ( "Fenced code blocks (example 92)",
      "\n{FC:{c:```}\n{cT:aaa\n~~~}\n{c:```}}\n" );
    ( "Fenced code blocks (example 93)",
      "\n{FC:{c:~~~}\n{cT:aaa\n```}\n{c:~~~}}\n" );
    ( "Fenced code blocks (example 94)",
      "\n{FC:{c:````}\n{cT:aaa\n```}\n{c:``````}}\n" );
    ( "Fenced code blocks (example 95)",
      "\n{FC:{c:~~~~}\n{cT:aaa\n~~~}\n{c:~~~~}}\n" );
    ("Fenced code blocks (example 96)", "\n{FC:{c:```}\n}");
    ("Fenced code blocks (example 97)", "\n{FC:{c:`````}\n{cT:\n```\naaa\n}}");
    ( "Fenced code blocks (example 98)",
      "\n{Q:{q:>} {FC:{c:```}\n{q:>} {cT:aaa}}}\n\n{P:bbb}\n" );
    ("Fenced code blocks (example 99)", "\n{FC:{c:```}\n{cT:\n  }\n{c:```}}\n");
    ("Fenced code blocks (example 100)", "\n{FC:{c:```}\n{c:```}}\n");
    ( "Fenced code blocks (example 101)",
      "\n {FC:{c:```}\n{cT: aaa\naaa}\n{c:```}}\n" );
    ( "Fenced code blocks (example 102)",
      "\n  {FC:{c:```}\n{cT:aaa\n  aaa\naaa}\n  {c:```}}\n" );
    ( "Fenced code blocks (example 103)",
      "\n   {FC:{c:```}\n{cT:   aaa\n    aaa\n  aaa}\n   {c:```}}\n" );
    ( "Fenced code blocks (example 104)",
      "\n    {CB:{cT:```\n}    {cT:aaa\n}    {cT:```}}\n" );
    ("Fenced code blocks (example 105)", "\n{FC:{c:```}\n{cT:aaa}\n  {c:```}}\n");
    ( "Fenced code blocks (example 106)",
      "\n   {FC:{c:```}\n{cT:aaa}\n  {c:```}}\n" );
    ("Fenced code blocks (example 107)", "\n{FC:{c:```}\n{cT:aaa\n    ```\n}}");
    ("Fenced code blocks (example 108)", "\n{P:{C:{c:```} {c:```}}\naaa}\n");
    ("Fenced code blocks (example 109)", "\n{FC:{c:~~~~~~}\n{cT:aaa\n~~~ ~~\n}}");
    ( "Fenced code blocks (example 110)",
      "\n{P:foo}\n{FC:{c:```}\n{cT:bar}\n{c:```}}\n{P:baz}\n" );
    ( "Fenced code blocks (example 111)",
      "\n{SH2:foo\n{h:---}}\n{FC:{c:~~~}\n{cT:bar}\n{c:~~~}}\n{H1:{h:#} baz}\n"
    );
    ( "Fenced code blocks (example 112)",
      "\n{FC:{c:```}{cI:ruby}\n{cT:def foo(x)\n  return 3\nend}\n{c:```}}\n" );
    ( "Fenced code blocks (example 113)",
      "\n\
       {FC:{c:~~~~}    {cI:ruby startline=3 $%@#$}\n\
       {cT:def foo(x)\n\
      \  return 3\n\
       end}\n\
       {c:~~~~~~~}}\n" );
    ("Fenced code blocks (example 114)", "\n{FC:{c:````}{cI:;}\n{c:````}}\n");
    ("Fenced code blocks (example 115)", "\n{P:{C:{c:```} aa {c:```}}\nfoo}\n");
    ( "Fenced code blocks (example 116)",
      "\n{FC:{c:~~~} {cI:aa ``` ~~~}\n{cT:foo}\n{c:~~~}}\n" );
    ( "Fenced code blocks (example 117)",
      "\n{FC:{c:```}\n{cT:``` aaa}\n{c:```}}\n" );
    ( "HTML blocks (example 118)",
      "\n\
       {HB:<table><tr><td>\n\
       <pre>\n\
       **Hello**,}\n\n\
       {P:{Em:{e:_}world{e:_}}.\n\
       {HT:</pre>}}\n\
       {HB:</td></tr></table>}\n" );
    ( "HTML blocks (example 119)",
      "\n\
       {HB:<table>\n\
      \  <tr>\n\
      \    <td>\n\
      \           hi\n\
      \    </td>\n\
      \  </tr>\n\
       </table>}\n\n\
       {P:okay.}\n" );
    ( "HTML blocks (example 120)",
      "\n {HB:<div>\n  *hello*\n         <foo><a>}\n" );
    ("HTML blocks (example 121)", "\n{HB:</div>\n*foo*}\n");
    ( "HTML blocks (example 122)",
      "\n\
       {HB:<DIV CLASS=\"foo\">}\n\n\
       {P:{Em:{e:*}Markdown{e:*}}}\n\n\
       {HB:</DIV>}\n" );
    ( "HTML blocks (example 123)",
      "\n{HB:<div id=\"foo\"\n  class=\"bar\">\n</div>}\n" );
    ( "HTML blocks (example 124)",
      "\n{HB:<div id=\"foo\" class=\"bar\n  baz\">\n</div>}\n" );
    ( "HTML blocks (example 125)",
      "\n{HB:<div>\n*foo*}\n\n{P:{Em:{e:*}bar{e:*}}}\n" );
    ("HTML blocks (example 126)", "\n{HB:<div id=\"foo\"\n*hi*}\n");
    ("HTML blocks (example 127)", "\n{HB:<div class\nfoo}\n");
    ("HTML blocks (example 128)", "\n{HB:<div *???-&&&-<---\n*foo*}\n");
    ( "HTML blocks (example 129)",
      "\n{HB:<div><a href=\"bar\">*foo*</a></div>}\n" );
    ( "HTML blocks (example 130)",
      "\n{HB:<table><tr><td>\nfoo\n</td></tr></table>}\n" );
    ( "HTML blocks (example 131)",
      "\n{HB:<div></div>\n``` c\nint x = 33;\nx```}\n" );
    ("HTML blocks (example 132)", "\n{HB:<a href=\"foo\">\n*bar*\n</a>}\n");
    ("HTML blocks (example 133)", "\n{HB:<Warning>\n*bar*\n</Warning>}\n");
    ("HTML blocks (example 134)", "\n{HB:<i class=\"foo\">\n*bar*\n</i>}\n");
    ("HTML blocks (example 135)", "\n{HB:</ins>\n*bar*}\n");
    ("HTML blocks (example 136)", "\n{HB:<del>\n*foo*\n</del>}\n");
    ( "HTML blocks (example 137)",
      "\n{HB:<del>}\n\n{P:{Em:{e:*}foo{e:*}}}\n\n{HB:</del>}\n" );
    ( "HTML blocks (example 138)",
      "\n{P:{HT:<del>}{Em:{e:*}foo{e:*}}{HT:</del>}}\n" );
    ( "HTML blocks (example 139)",
      "\n\
       {HB:<pre language=\"haskell\"><code>\n\
       import Text.HTML.TagSoup\n\n\
       main :: IO ()\n\
       main = print $ parseTags tags\n\
       </code></pre>}\n\
       {P:okay}\n" );
    ( "HTML blocks (example 140)",
      "\n\
       {HB:<script type=\"text/javascript\">\n\
       // JavaScript example\n\n\
       document.getElementById(\"demo\").innerHTML = \"Hello JavaScript!\";\n\
       </script>}\n\
       {P:okay}\n" );
    ( "HTML blocks (example 141)",
      "\n\
       {HB:<style\n\
      \  type=\"text/css\">\n\
       h1 [color:red;]\n\n\
       p [color:blue;]\n\
       </style>}\n\
       {P:okay}\n" );
    ("HTML blocks (example 142)", "\n{HB:<style\n  type=\"text/css\">\n\nfoo\n}");
    ( "HTML blocks (example 143)",
      "\n{Q:{q:>} {HB:<div>\n{q:>} foo}}\n\n{P:bar}\n" );
    ( "HTML blocks (example 144)",
      "\n{BL:{LI:{l:-} {HB:<div>}}\n{LI:{l:-} {P:foo}}}\n" );
    ( "HTML blocks (example 145)",
      "\n{HB:<style>p[color:red;]</style>}\n{P:{Em:{e:*}foo{e:*}}}\n" );
    ( "HTML blocks (example 146)",
      "\n{CMB:<!-- foo -->*bar*}\n{P:{Em:{e:*}baz{e:*}}}\n" );
    ("HTML blocks (example 147)", "\n{HB:<script>\nfoo\n</script>1. *bar*}\n");
    ( "HTML blocks (example 148)",
      "\n{CMB:<!-- Foo\n\nbar\n   baz -->}\n{P:okay}\n" );
    ( "HTML blocks (example 149)",
      "\n{PI:<?php\n\n  echo '>';\n\n?>}\n{P:okay}\n" );
    ("HTML blocks (example 150)", "\n{HB:<!DOCTYPE html>}\n");
    ( "HTML blocks (example 151)",
      "\n\
       {HB:<![CDATA[\n\
       function matchwo(a,b)\n\
       [\n\
      \  if (a < b && a < 0) then [\n\
      \    return 1;\n\n\
      \  ] else [\n\n\
      \    return 0;\n\
      \  ]\n\
       ]\n\
       ]]>}\n\
       {P:okay}\n" );
    ( "HTML blocks (example 152)",
      "\n  {CMB:<!-- foo -->}\n\n    {CB:{cT:<!-- foo -->}}\n" );
    ("HTML blocks (example 153)", "\n  {HB:<div>}\n\n    {CB:{cT:<div>}}\n");
    ("HTML blocks (example 154)", "\n{P:Foo}\n{HB:<div>\nbar\n</div>}\n");
    ("HTML blocks (example 155)", "\n{HB:<div>\nbar\n</div>\n*foo*}\n");
    ("HTML blocks (example 156)", "\n{P:Foo\n{HT:<a href=\"bar\">}\nbaz}\n");
    ( "HTML blocks (example 157)",
      "\n{HB:<div>}\n\n{P:{Em:{e:*}Emphasized{e:*}} text.}\n\n{HB:</div>}\n" );
    ("HTML blocks (example 158)", "\n{HB:<div>\n*Emphasized* text.\n</div>}\n");
    ( "HTML blocks (example 159)",
      "\n\
       {HB:<table>}\n\n\
       {HB:<tr>}\n\n\
       {HB:<td>\n\
       Hi\n\
       </td>}\n\n\
       {HB:</tr>}\n\n\
       {HB:</table>}\n" );
    ( "HTML blocks (example 160)",
      "\n\
       {HB:<table>}\n\n\
      \  {HB:<tr>}\n\n\
      \    {CB:{cT:<td>\n\
       }    {cT:  Hi\n\
       }    {cT:</td>}}\n\n\
      \  {HB:</tr>}\n\n\
       {HB:</table>}\n" );
    ( "Link reference definitions (example 161)",
      "\n\
       {LR:{LL:[foo]}{L::} {URL:/url} {LT:\"title\"}}\n\n\
       {P:{Ln:{L:[}foo{L:]}}}\n" );
    ( "Link reference definitions (example 162)",
      "\n\
      \   {LR:{LL:[foo]}{L::} \n\
      \      {URL:/url}  \n\
      \           {LT:'the title'}  }\n\n\
       {P:{Ln:{L:[}foo{L:]}}}\n" );
    ( "Link reference definitions (example 163)",
      "\n\
       {LR:{LL:[Foo*bar\\]]}{L::}{URL:my_(url)} {LT:'title (with parens)'}}\n\n\
       {P:{Ln:{L:[}Foo*bar{Esc:\\]}{L:]}}}\n" );
    ( "Link reference definitions (example 164)",
      "\n\
       {LR:{LL:[Foo bar]}{L::}\n\
       {URL:<my url>}\n\
       {LT:'title'}}\n\n\
       {P:{Ln:{L:[}Foo bar{L:]}}}\n" );
    ( "Link reference definitions (example 165)",
      "\n\
       {LR:{LL:[foo]}{L::} {URL:/url} {LT:'\n\
       title\n\
       line1\n\
       line2\n\
       '}}\n\n\
       {P:{Ln:{L:[}foo{L:]}}}\n" );
    ( "Link reference definitions (example 166)",
      "\n\
       {P:{Ln:{L:[}foo{L:]}}: /url 'title}\n\n\
       {P:with blank line'}\n\n\
       {P:{Ln:{L:[}foo{L:]}}}\n" );
    ( "Link reference definitions (example 167)",
      "\n{LR:{LL:[foo]}{L::}\n{URL:/url}}\n\n{P:{Ln:{L:[}foo{L:]}}}\n" );
    ( "Link reference definitions (example 168)",
      "\n{P:{Ln:{L:[}foo{L:]}}:}\n\n{P:{Ln:{L:[}foo{L:]}}}\n" );
    ( "Link reference definitions (example 169)",
      "\n{LR:{LL:[foo]}{L::} {URL:<>}}\n\n{P:{Ln:{L:[}foo{L:]}}}\n" );
    ( "Link reference definitions (example 170)",
      "\n{P:{Ln:{L:[}foo{L:]}}: {HT:<bar>}(baz)}\n\n{P:{Ln:{L:[}foo{L:]}}}\n" );
    ( "Link reference definitions (example 171)",
      "\n\
       {LR:{LL:[foo]}{L::} {URL:/url`bar`*baz} {LT:\"foo\\\"bar\\baz\"}}\n\n\
       {P:{Ln:{L:[}foo{L:]}}}\n" );
    ( "Link reference definitions (example 172)",
      "\n{P:{Ln:{L:[}foo{L:]}}}\n\n{LR:{LL:[foo]}{L::} {URL:url}}\n" );
    ( "Link reference definitions (example 173)",
      "\n\
       {P:{Ln:{L:[}foo{L:]}}}\n\n\
       {LR:{LL:[foo]}{L::} {URL:first}}\n\
       {LR:{LL:[foo]}{L::} {URL:second}}\n" );
    ( "Link reference definitions (example 174)",
      "\n{LR:{LL:[FOO]}{L::} {URL:/url}}\n\n{P:{Ln:{L:[}Foo{L:]}}}\n" );
    ( "Link reference definitions (example 175)",
      "\n\
       {LR:{LL:[\206\145\206\147\206\169]}{L::} \
       {URL:/\207\134\206\191\207\133}}\n\n\
       {P:{Ln:{L:[}\206\177\206\179\207\137{L:]}}}\n" );
    ( "Link reference definitions (example 176)",
      "\n{LR:{LL:[foo]}{L::} {URL:/url}}\n" );
    ( "Link reference definitions (example 177)",
      "\n{LR:{LL:[\nfoo\n]}{L::} {URL:/url}}\n{P:bar}\n" );
    ( "Link reference definitions (example 178)",
      "\n{P:{Ln:{L:[}foo{L:]}}: /url \"title\" ok}\n" );
    ( "Link reference definitions (example 179)",
      "\n{LR:{LL:[foo]}{L::} {URL:/url}}\n{P:\"title\" ok}\n" );
    ( "Link reference definitions (example 180)",
      "\n    {CB:{cT:[foo]: /url \"title\"}}\n\n{P:{Ln:{L:[}foo{L:]}}}\n" );
    ( "Link reference definitions (example 181)",
      "\n{FC:{c:```}\n{cT:[foo]: /url}\n{c:```}}\n\n{P:{Ln:{L:[}foo{L:]}}}\n" );
    ( "Link reference definitions (example 182)",
      "\n{P:Foo\n{Ln:{L:[}bar{L:]}}: /baz}\n\n{P:{Ln:{L:[}bar{L:]}}}\n" );
    ( "Link reference definitions (example 183)",
      "\n\
       {H1:{h:#} {Ln:{L:[}Foo{L:]}}}\n\
       {LR:{LL:[foo]}{L::} {URL:/url}}\n\
       {Q:{q:>} {P:bar}}\n" );
    ( "Link reference definitions (example 184)",
      "\n\
       {LR:{LL:[foo]}{L::} {URL:/url}}\n\
       {SH1:bar\n\
       {h:===}}\n\
       {P:{Ln:{L:[}foo{L:]}}}\n" );
    ( "Link reference definitions (example 185)",
      "\n{LR:{LL:[foo]}{L::} {URL:/url}}\n{P:===\n{Ln:{L:[}foo{L:]}}}\n" );
    ( "Link reference definitions (example 186)",
      "\n\
       {LR:{LL:[foo]}{L::} {URL:/foo-url} {LT:\"foo\"}}\n\
       {LR:{LL:[bar]}{L::} {URL:/bar-url}\n\
      \  {LT:\"bar\"}}\n\
       {LR:{LL:[baz]}{L::} {URL:/baz-url}}\n\n\
       {P:{Ln:{L:[}foo{L:]}},\n\
       {Ln:{L:[}bar{L:]}},\n\
       {Ln:{L:[}baz{L:]}}}\n" );
    ( "Link reference definitions (example 187)",
      "\n{P:{Ln:{L:[}foo{L:]}}}\n\n{Q:{q:>} {LR:{LL:[foo]}{L::} {URL:/url}}}\n"
    );
    ( "Link reference definitions (example 188)",
      "\n{LR:{LL:[foo]}{L::} {URL:/url}}\n" );
    ("Paragraphs (example 189)", "\n{P:aaa}\n\n{P:bbb}\n");
    ("Paragraphs (example 190)", "\n{P:aaa\nbbb}\n\n{P:ccc\nddd}\n");
    ("Paragraphs (example 191)", "\n{P:aaa}\n\n\n{P:bbb}\n");
    ("Paragraphs (example 192)", "\n  {P:aaa\n bbb}\n");
    ( "Paragraphs (example 193)",
      "\n\
       {P:aaa\n\
      \             bbb\n\
      \                                       ccc}\n" );
    ("Paragraphs (example 194)", "\n   {P:aaa\nbbb}\n");
    ("Paragraphs (example 195)", "\n    {CB:{cT:aaa}}\n{P:bbb}\n");
    ("Paragraphs (example 196)", "\n{P:aaa{BR:     \n}bbb     }\n");
    ( "Blank lines (example 197)",
      "\n  \n\n{P:aaa}\n  \n\n{H1:{h:#} aaa}\n\n  \n" );
    ( "Block quotes (example 198)",
      "\n{Q:{q:>} {H1:{h:#} Foo}\n{q:>} {P:bar\n{q:>} baz}}\n" );
    ( "Block quotes (example 199)",
      "\n{Q:{q:>}{H1:{h:#} Foo}\n{q:>}{P:bar\n{q:>} baz}}\n" );
    ( "Block quotes (example 200)",
      "\n   {Q:{q:>} {H1:{h:#} Foo}\n   {q:>} {P:bar\n {q:>} baz}}\n" );
    ( "Block quotes (example 201)",
      "\n    {CB:{cT:> # Foo\n}    {cT:> bar\n}    {cT:> baz}}\n" );
    ( "Block quotes (example 202)",
      "\n{Q:{q:>} {H1:{h:#} Foo}\n{q:>} {P:bar\nbaz}}\n" );
    ("Block quotes (example 203)", "\n{Q:{q:>} {P:bar\nbaz\n{q:>} foo}}\n");
    ("Block quotes (example 204)", "\n{Q:{q:>} {P:foo}}\n{HR:---}\n");
    ( "Block quotes (example 205)",
      "\n{Q:{q:>} {BL:{LI:{l:-} {P:foo}}}}\n{BL:{LI:{l:-} {P:bar}}}\n" );
    ( "Block quotes (example 206)",
      "\n{Q:{q:>}     {CB:{cT:foo}}}\n    {CB:{cT:bar}}\n" );
    ( "Block quotes (example 207)",
      "\n{Q:{q:>} {FC:{c:```}}}\n{P:foo}\n{FC:{c:```}\n}" );
    ("Block quotes (example 208)", "\n{Q:{q:>} {P:foo\n    - bar}}\n");
    ("Block quotes (example 209)", "\n{Q:{q:>}}\n");
    ("Block quotes (example 210)", "\n{Q:{q:>}\n{q:>}  \n{q:>} }\n");
    ("Block quotes (example 211)", "\n{Q:{q:>}\n{q:>} {P:foo}\n{q:>}  }\n");
    ("Block quotes (example 212)", "\n{Q:{q:>} {P:foo}}\n\n{Q:{q:>} {P:bar}}\n");
    ("Block quotes (example 213)", "\n{Q:{q:>} {P:foo\n{q:>} bar}}\n");
    ("Block quotes (example 214)", "\n{Q:{q:>} {P:foo}\n{q:>}\n{q:>} {P:bar}}\n");
    ("Block quotes (example 215)", "\n{P:foo}\n{Q:{q:>} {P:bar}}\n");
    ( "Block quotes (example 216)",
      "\n{Q:{q:>} {P:aaa}}\n{HR:***}\n{Q:{q:>} {P:bbb}}\n" );
    ("Block quotes (example 217)", "\n{Q:{q:>} {P:bar\nbaz}}\n");
    ("Block quotes (example 218)", "\n{Q:{q:>} {P:bar}}\n\n{P:baz}\n");
    ("Block quotes (example 219)", "\n{Q:{q:>} {P:bar}\n{q:>}}\n{P:baz}\n");
    ( "Block quotes (example 220)",
      "\n{Q:{q:>} {Q:{q:>} {Q:{q:>} {P:foo\nbar}}}}\n" );
    ( "Block quotes (example 221)",
      "\n{Q:{q:>}{Q:{q:>}{Q:{q:>} {P:foo\n{q:>} bar\n{q:>}{q:>}baz}}}}\n" );
    ( "Block quotes (example 222)",
      "\n{Q:{q:>}     {CB:{cT:code}}}\n\n{Q:{q:>}    {P:not code}}\n" );
    ( "List items (example 223)",
      "\n\
       {P:A paragraph\n\
       with two lines.}\n\n\
      \    {CB:{cT:indented code}}\n\n\
       {Q:{q:>} {P:A block quote.}}\n" );
    ( "List items (example 224)",
      "\n\
       {OL:{LI:{l:1.}  {P:A paragraph\n\
      \    with two lines.}\n\n\
      \        {CB:{cT:indented code}}\n\n\
      \    {Q:{q:>} {P:A block quote.}}}}\n" );
    ("List items (example 225)", "\n{BL:{LI:{l:-} {P:one}}}\n\n {P:two}\n");
    ("List items (example 226)", "\n{BL:{LI:{l:-} {P:one}\n\n  {P:two}}}\n");
    ( "List items (example 227)",
      "\n{BL:{LI: {l:-}    {P:one}}}\n\n    {CB:{cT: two}}\n" );
    ( "List items (example 228)",
      "\n{BL:{LI: {l:-}    {P:one}\n\n      {P:two}}}\n" );
    ( "List items (example 229)",
      "\n\
      \   {Q:{q:>} {Q:{q:>} {OL:{LI:{l:1.}  {P:one}\n\
       {q:>}{q:>}\n\
       {q:>}{q:>}     {P:two}}}}}\n" );
    ( "List items (example 230)",
      "\n\
       {Q:{q:>}{Q:{q:>}{BL:{LI:{l:-} {P:one}\n\
       {q:>}{q:>}}}\n\
      \  {q:>}  {q:>} {P:two}}}\n" );
    ("List items (example 231)", "\n{P:-one}\n\n{P:2.two}\n");
    ("List items (example 232)", "\n{BL:{LI:{l:-} {P:foo}\n\n\n  {P:bar}}}\n");
    ( "List items (example 233)",
      "\n\
       {OL:{LI:{l:1.}  {P:foo}\n\n\
      \    {FC:{c:```}\n\
      \    {cT:bar}\n\
      \    {c:```}}\n\n\
      \    {P:baz}\n\n\
      \    {Q:{q:>} {P:bam}}}}\n" );
    ( "List items (example 234)",
      "\n{BL:{LI:{l:-} {P:Foo}\n\n      {CB:{cT:bar\n\n\n}      {cT:baz}}}}\n"
    );
    ("List items (example 235)", "\n{OL:{LI:{l:123456789.} {P:ok}}}\n");
    ("List items (example 236)", "\n{P:1234567890. not ok}\n");
    ("List items (example 237)", "\n{OL:{LI:{l:0.} {P:ok}}}\n");
    ("List items (example 238)", "\n{OL:{LI:{l:003.} {P:ok}}}\n");
    ("List items (example 239)", "\n{P:-1. not ok}\n");
    ( "List items (example 240)",
      "\n{BL:{LI:{l:-} {P:foo}\n\n      {CB:{cT:bar}}}}\n" );
    ( "List items (example 241)",
      "\n{OL:{LI:  {l:10.}  {P:foo}\n\n           {CB:{cT:bar}}}}\n" );
    ( "List items (example 242)",
      "\n\
      \    {CB:{cT:indented code}}\n\n\
       {P:paragraph}\n\n\
      \    {CB:{cT:more code}}\n" );
    ( "List items (example 243)",
      "\n\
       {OL:{LI:{l:1.}     {CB:{cT:indented code}}\n\n\
      \   {P:paragraph}\n\n\
      \       {CB:{cT:more code}}}}\n" );
    ( "List items (example 244)",
      "\n\
       {OL:{LI:{l:1.}     {CB:{cT: indented code}}\n\n\
      \   {P:paragraph}\n\n\
      \       {CB:{cT:more code}}}}\n" );
    ("List items (example 245)", "\n   {P:foo}\n\n{P:bar}\n");
    ("List items (example 246)", "\n{BL:{LI:{l:-}    {P:foo}}}\n\n  {P:bar}\n");
    ("List items (example 247)", "\n{BL:{LI:{l:-}  {P:foo}\n\n   {P:bar}}}\n");
    ( "List items (example 248)",
      "\n\
       {BL:{LI:{l:-}\n\
      \  {P:foo}}\n\
       {LI:{l:-}\n\
      \  {FC:{c:```}\n\
      \  {cT:bar}\n\
      \  {c:```}}}\n\
       {LI:{l:-}\n\
      \      {CB:{cT:baz}}}}\n" );
    ("List items (example 249)", "\n{BL:{LI:{l:-}   \n  {P:foo}}}\n");
    ("List items (example 250)", "\n{BL:{LI:{l:-}}}\n\n  {P:foo}\n");
    ( "List items (example 251)",
      "\n{BL:{LI:{l:-} {P:foo}}\n{LI:{l:-}}\n{LI:{l:-} {P:bar}}}\n" );
    ( "List items (example 252)",
      "\n{BL:{LI:{l:-} {P:foo}}\n{LI:{l:-}   }\n{LI:{l:-} {P:bar}}}\n" );
    ( "List items (example 253)",
      "\n{OL:{LI:{l:1.} {P:foo}}\n{LI:{l:2.}}\n{LI:{l:3.} {P:bar}}}\n" );
    ("List items (example 254)", "\n{BL:{LI:{l:*}}}\n");
    ("List items (example 255)", "\n{P:foo\n*}\n\n{P:foo\n1.}\n");
    ( "List items (example 256)",
      "\n\
       {OL:{LI: {l:1.}  {P:A paragraph\n\
      \     with two lines.}\n\n\
      \         {CB:{cT:indented code}}\n\n\
      \     {Q:{q:>} {P:A block quote.}}}}\n" );
    ( "List items (example 257)",
      "\n\
       {OL:{LI:  {l:1.}  {P:A paragraph\n\
      \      with two lines.}\n\n\
      \          {CB:{cT:indented code}}\n\n\
      \      {Q:{q:>} {P:A block quote.}}}}\n" );
    ( "List items (example 258)",
      "\n\
       {OL:{LI:   {l:1.}  {P:A paragraph\n\
      \       with two lines.}\n\n\
      \           {CB:{cT:indented code}}\n\n\
      \       {Q:{q:>} {P:A block quote.}}}}\n" );
    ( "List items (example 259)",
      "\n\
      \    {CB:{cT:1.  A paragraph\n\
       }    {cT:    with two lines.\n\n\
       }    {cT:        indented code\n\n\
       }    {cT:    > A block quote.}}\n" );
    ( "List items (example 260)",
      "\n\
       {OL:{LI:  {l:1.}  {P:A paragraph\n\
       with two lines.}\n\n\
      \          {CB:{cT:indented code}}\n\n\
      \      {Q:{q:>} {P:A block quote.}}}}\n" );
    ( "List items (example 261)",
      "\n{OL:{LI:  {l:1.}  {P:A paragraph\n    with two lines.}}}\n" );
    ( "List items (example 262)",
      "\n{Q:{q:>} {OL:{LI:{l:1.} {Q:{q:>} {P:Blockquote\ncontinued here.}}}}}\n"
    );
    ( "List items (example 263)",
      "\n\
       {Q:{q:>} {OL:{LI:{l:1.} {Q:{q:>} {P:Blockquote\n\
       {q:>} continued here.}}}}}\n" );
    ( "List items (example 264)",
      "\n\
       {BL:{LI:{l:-} {P:foo}\n\
      \  {BL:{LI:{l:-} {P:bar}\n\
      \    {BL:{LI:{l:-} {P:baz}\n\
      \      {BL:{LI:{l:-} {P:boo}}}}}}}}}\n" );
    ( "List items (example 265)",
      "\n\
       {BL:{LI:{l:-} {P:foo}}\n\
       {LI: {l:-} {P:bar}}\n\
       {LI:  {l:-} {P:baz}}\n\
       {LI:   {l:-} {P:boo}}}\n" );
    ( "List items (example 266)",
      "\n{OL:{LI:{l:10)} {P:foo}\n    {BL:{LI:{l:-} {P:bar}}}}}\n" );
    ( "List items (example 267)",
      "\n{OL:{LI:{l:10)} {P:foo}}}\n{BL:{LI:   {l:-} {P:bar}}}\n" );
    ("List items (example 268)", "\n{BL:{LI:{l:-} {BL:{LI:{l:-} {P:foo}}}}}\n");
    ( "List items (example 269)",
      "\n{OL:{LI:{l:1.} {BL:{LI:{l:-} {OL:{LI:{l:2.} {P:foo}}}}}}}\n" );
    ( "List items (example 270)",
      "\n\
       {BL:{LI:{l:-} {H1:{h:#} Foo}}\n\
       {LI:{l:-} {SH2:Bar\n\
      \  {h:---}}\n\
      \  {P:baz}}}\n" );
    ( "Lists (example 271)",
      "\n{BL:{LI:{l:-} {P:foo}}\n{LI:{l:-} {P:bar}}}\n{BL:{LI:{l:+} {P:baz}}}\n"
    );
    ( "Lists (example 272)",
      "\n\
       {OL:{LI:{l:1.} {P:foo}}\n\
       {LI:{l:2.} {P:bar}}}\n\
       {OL:{LI:{l:3)} {P:baz}}}\n" );
    ( "Lists (example 273)",
      "\n{P:Foo}\n{BL:{LI:{l:-} {P:bar}}\n{LI:{l:-} {P:baz}}}\n" );
    ( "Lists (example 274)",
      "\n\
       {P:The number of windows in my house is\n\
       14.  The number of doors is 6.}\n" );
    ( "Lists (example 275)",
      "\n\
       {P:The number of windows in my house is}\n\
       {OL:{LI:{l:1.}  {P:The number of doors is 6.}}}\n" );
    ( "Lists (example 276)",
      "\n\
       {BL:{LI:{l:-} {P:foo}}\n\n\
       {LI:{l:-} {P:bar}}\n\n\n\
       {LI:{l:-} {P:baz}}}\n" );
    ( "Lists (example 277)",
      "\n\
       {BL:{LI:{l:-} {P:foo}\n\
      \  {BL:{LI:{l:-} {P:bar}\n\
      \    {BL:{LI:{l:-} {P:baz}\n\n\n\
      \      {P:bim}}}}}}}\n" );
    ( "Lists (example 278)",
      "\n\
       {BL:{LI:{l:-} {P:foo}}\n\
       {LI:{l:-} {P:bar}}}\n\n\
       {CMB:<!-- -->}\n\n\
       {BL:{LI:{l:-} {P:baz}}\n\
       {LI:{l:-} {P:bim}}}\n" );
    ( "Lists (example 279)",
      "\n\
       {BL:{LI:{l:-}   {P:foo}\n\n\
      \    {P:notcode}}\n\n\
       {LI:{l:-}   {P:foo}}}\n\n\
       {CMB:<!-- -->}\n\n\
      \    {CB:{cT:code}}\n" );
    ( "Lists (example 280)",
      "\n\
       {BL:{LI:{l:-} {P:a}}\n\
       {LI: {l:-} {P:b}}\n\
       {LI:  {l:-} {P:c}}\n\
       {LI:   {l:-} {P:d}}\n\
       {LI:  {l:-} {P:e}}\n\
       {LI: {l:-} {P:f}}\n\
       {LI:{l:-} {P:g}}}\n" );
    ( "Lists (example 281)",
      "\n\
       {OL:{LI:{l:1.} {P:a}}\n\n\
       {LI:  {l:2.} {P:b}}\n\n\
       {LI:   {l:3.} {P:c}}}\n" );
    ( "Lists (example 282)",
      "\n\
       {BL:{LI:{l:-} {P:a}}\n\
       {LI: {l:-} {P:b}}\n\
       {LI:  {l:-} {P:c}}\n\
       {LI:   {l:-} {P:d\n\
      \    - e}}}\n" );
    ( "Lists (example 283)",
      "\n{OL:{LI:{l:1.} {P:a}}\n\n{LI:  {l:2.} {P:b}}}\n\n    {CB:{cT:3. c}}\n"
    );
    ( "Lists (example 284)",
      "\n{BL:{LI:{l:-} {P:a}}\n{LI:{l:-} {P:b}}\n\n{LI:{l:-} {P:c}}}\n" );
    ( "Lists (example 285)",
      "\n{BL:{LI:{l:*} {P:a}}\n{LI:{l:*}}\n\n{LI:{l:*} {P:c}}}\n" );
    ( "Lists (example 286)",
      "\n{BL:{LI:{l:-} {P:a}}\n{LI:{l:-} {P:b}\n\n  {P:c}}\n{LI:{l:-} {P:d}}}\n"
    );
    ( "Lists (example 287)",
      "\n\
       {BL:{LI:{l:-} {P:a}}\n\
       {LI:{l:-} {P:b}\n\n\
      \  {LR:{LL:[ref]}{L::} {URL:/url}}}\n\
       {LI:{l:-} {P:d}}}\n" );
    ( "Lists (example 288)",
      "\n\
       {BL:{LI:{l:-} {P:a}}\n\
       {LI:{l:-} {FC:{c:```}\n\
      \  {cT:b\n\n\
       }\n\
      \  {c:```}}}\n\
       {LI:{l:-} {P:c}}}\n" );
    ( "Lists (example 289)",
      "\n\
       {BL:{LI:{l:-} {P:a}\n\
      \  {BL:{LI:{l:-} {P:b}\n\n\
      \    {P:c}}}}\n\
       {LI:{l:-} {P:d}}}\n" );
    ( "Lists (example 290)",
      "\n{BL:{LI:{l:*} {P:a}\n  {Q:{q:>} {P:b}\n  {q:>}}}\n{LI:{l:*} {P:c}}}\n"
    );
    ( "Lists (example 291)",
      "\n\
       {BL:{LI:{l:-} {P:a}\n\
      \  {Q:{q:>} {P:b}}\n\
      \  {FC:{c:```}\n\
      \  {cT:c}\n\
      \  {c:```}}}\n\
       {LI:{l:-} {P:d}}}\n" );
    ("Lists (example 292)", "\n{BL:{LI:{l:-} {P:a}}}\n");
    ("Lists (example 293)", "\n{BL:{LI:{l:-} {P:a}\n  {BL:{LI:{l:-} {P:b}}}}}\n");
    ( "Lists (example 294)",
      "\n{OL:{LI:{l:1.} {FC:{c:```}\n   {cT:foo}\n   {c:```}}\n\n   {P:bar}}}\n"
    );
    ( "Lists (example 295)",
      "\n{BL:{LI:{l:*} {P:foo}\n  {BL:{LI:{l:*} {P:bar}}}\n\n  {P:baz}}}\n" );
    ( "Lists (example 296)",
      "\n\
       {BL:{LI:{l:-} {P:a}\n\
      \  {BL:{LI:{l:-} {P:b}}\n\
      \  {LI:{l:-} {P:c}}}}\n\n\
       {LI:{l:-} {P:d}\n\
      \  {BL:{LI:{l:-} {P:e}}\n\
      \  {LI:{l:-} {P:f}}}}}\n" );
    ( "Backslash escapes (example 297)",
      "\n\
       {P:{Esc:\\!}{Esc:\\\"}{Esc:\\#}{Esc:\\$}{Esc:\\%}{Esc:\\&}{Esc:\\'}{Esc:\\(}{Esc:\\)}{Esc:\\*}{Esc:\\+}{Esc:\\,}{Esc:\\-}{Esc:\\.}{Esc:\\/}{Esc:\\:}{Esc:\\;}{Esc:\\<}{Esc:\\=}{Esc:\\>}{Esc:\\?}{Esc:\\@}{Esc:\\[}{Esc:\\\\}{Esc:\\]}{Esc:\\^}{Esc:\\_}{Esc:\\`}{Esc:\\|}{Esc:\\~}}\n"
    );
    ( "Backslash escapes (example 299)",
      "\n{P:\\   \\A\\a\\ \\3\\\207\134\\\194\171}\n" );
    ( "Backslash escapes (example 300)",
      "\n\
       {P:{Esc:\\*}not emphasized*\n\
       {Esc:\\<}br/> not a tag\n\
       {Esc:\\[}not a link](/foo)\n\
       {Esc:\\`}not code`\n\
       1{Esc:\\.} not a list\n\
       {Esc:\\*} not a list\n\
       {Esc:\\#} not a heading\n\
       {Esc:\\[}foo]: /url \"not a reference\"\n\
       {Esc:\\&}ouml; not a character entity}\n" );
    ( "Backslash escapes (example 301)",
      "\n{P:{Esc:\\\\}{Em:{e:*}emphasis{e:*}}}\n" );
    ("Backslash escapes (example 302)", "\n{P:foo{BR:\\\n}bar}\n");
    ("Backslash escapes (example 303)", "\n{P:{C:{c:``} \\[\\` {c:``}}}\n");
    ("Backslash escapes (example 304)", "\n    {CB:{cT:\\[\\]}}\n");
    ("Backslash escapes (example 305)", "\n{FC:{c:~~~}\n{cT:\\[\\]}\n{c:~~~}}\n");
    ( "Backslash escapes (example 306)",
      "\n{P:{Al:{L:<}{URL:http://example.com?find=\\*}{L:>}}}\n" );
    ("Backslash escapes (example 307)", "\n{HB:<a href=\"/bar\\/)\">}\n");
    ( "Backslash escapes (example 308)",
      "\n{P:{Ln:{L:[}foo{L:]}{L:(}{URL:/bar\\*} {LT:\"ti\\*tle\"}{L:)}}}\n" );
    ( "Backslash escapes (example 309)",
      "\n\
       {P:{Ln:{L:[}foo{L:]}}}\n\n\
       {LR:{LL:[foo]}{L::} {URL:/bar\\*} {LT:\"ti\\*tle\"}}\n" );
    ( "Backslash escapes (example 310)",
      "\n{FC:{c:```} {cI:foo\\+bar}\n{cT:foo}\n{c:```}}\n" );
    ("Inlines (example 298)", "\n{P:{C:{c:`}hi{c:`}}lo`}\n");
    ( "Entity and numeric character references (example 311)",
      "\n\
       {P:{Ent:&nbsp;} {Ent:&amp;} {Ent:&copy;} {Ent:&AElig;} {Ent:&Dcaron;}\n\
       {Ent:&frac34;} {Ent:&HilbertSpace;} {Ent:&DifferentialD;}\n\
       {Ent:&ClockwiseContourIntegral;} {Ent:&ngE;}}\n" );
    ( "Entity and numeric character references (example 312)",
      "\n{P:{Ent:&#35;} {Ent:&#1234;} {Ent:&#992;} {Ent:&#0;}}\n" );
    ( "Entity and numeric character references (example 313)",
      "\n{P:{Ent:&#X22;} {Ent:&#XD06;} {Ent:&#xcab;}}\n" );
    ( "Entity and numeric character references (example 314)",
      "\n\
       {P:&nbsp {Ent:&x;} &#; &#x;\n\
       {Ent:&#987654321;}\n\
       &#abcdef0;\n\
       {Ent:&ThisIsNotDefined;} &hi?;}\n" );
    ("Entity and numeric character references (example 315)", "\n{P:&copy}\n");
    ( "Entity and numeric character references (example 316)",
      "\n{P:{Ent:&MadeUpEntity;}}\n" );
    ( "Entity and numeric character references (example 317)",
      "\n{HB:<a href=\"&ouml;&ouml;.html\">}\n" );
    ( "Entity and numeric character references (example 318)",
      "\n\
       {P:{Ln:{L:[}foo{L:]}{L:(}{URL:/f&ouml;&ouml;} \
       {LT:\"f&ouml;&ouml;\"}{L:)}}}\n" );
    ( "Entity and numeric character references (example 319)",
      "\n\
       {P:{Ln:{L:[}foo{L:]}}}\n\n\
       {LR:{LL:[foo]}{L::} {URL:/f&ouml;&ouml;} {LT:\"f&ouml;&ouml;\"}}\n" );
    ( "Entity and numeric character references (example 320)",
      "\n{FC:{c:```} {cI:f&ouml;&ouml;}\n{cT:foo}\n{c:```}}\n" );
    ( "Entity and numeric character references (example 321)",
      "\n{P:{C:{c:`}f&ouml;&ouml;{c:`}}}\n" );
    ( "Entity and numeric character references (example 322)",
      "\n    {CB:{cT:f&ouml;f&ouml;}}\n" );
    ( "Entity and numeric character references (example 323)",
      "\n{P:{Ent:&#42;}foo{Ent:&#42;}\n{Em:{e:*}foo{e:*}}}\n" );
    ( "Entity and numeric character references (example 324)",
      "\n{P:{Ent:&#42;} foo}\n\n{BL:{LI:{l:*} {P:foo}}}\n" );
    ( "Entity and numeric character references (example 325)",
      "\n{P:foo{Ent:&#10;}{Ent:&#10;}bar}\n" );
    ( "Entity and numeric character references (example 326)",
      "\n{P:{Ent:&#9;}foo}\n" );
    ( "Entity and numeric character references (example 327)",
      "\n{P:{Ln:{L:[}a{L:]}}(url {Ent:&quot;}tit{Ent:&quot;})}\n" );
    ("Code spans (example 328)", "\n{P:{C:{c:`}foo{c:`}}}\n");
    ("Code spans (example 329)", "\n{P:{C:{c:``} foo ` bar {c:``}}}\n");
    ("Code spans (example 330)", "\n{P:{C:{c:`} `` {c:`}}}\n");
    ("Code spans (example 331)", "\n{P:{C:{c:`}  ``  {c:`}}}\n");
    ("Code spans (example 332)", "\n{P:{C:{c:`} a{c:`}}}\n");
    ("Code spans (example 333)", "\n{P:{C:{c:`}\194\160b\194\160{c:`}}}\n");
    ( "Code spans (example 334)",
      "\n{P:{C:{c:`}\194\160{c:`}}\n{C:{c:`}  {c:`}}}\n" );
    ("Code spans (example 335)", "\n{P:{C:{c:``}\nfoo\nbar  \nbaz\n{c:``}}}\n");
    ("Code spans (example 336)", "\n{P:{C:{c:``}\nfoo \n{c:``}}}\n");
    ("Code spans (example 337)", "\n{P:{C:{c:`}foo   bar \nbaz{c:`}}}\n");
    ("Code spans (example 338)", "\n{P:{C:{c:`}foo\\{c:`}}bar`}\n");
    ("Code spans (example 339)", "\n{P:{C:{c:``}foo`bar{c:``}}}\n");
    ("Code spans (example 340)", "\n{P:{C:{c:`} foo `` bar {c:`}}}\n");
    ("Code spans (example 341)", "\n{P:*foo{C:{c:`}*{c:`}}}\n");
    ("Code spans (example 342)", "\n{P:[not a {C:{c:`}link](/foo{c:`}})}\n");
    ("Code spans (example 343)", "\n{P:{C:{c:`}<a href=\"{c:`}}\">`}\n");
    ("Code spans (example 344)", "\n{P:{HT:<a href=\"`\">}`}\n");
    ("Code spans (example 345)", "\n{P:{C:{c:`}<http://foo.bar.{c:`}}baz>`}\n");
    ( "Code spans (example 346)",
      "\n{P:{Al:{L:<}{URL:http://foo.bar.`baz}{L:>}}`}\n" );
    ("Code spans (example 347)", "\n{P:```foo``}\n");
    ("Code spans (example 348)", "\n{P:`foo}\n");
    ("Code spans (example 349)", "\n{P:`foo{C:{c:``}bar{c:``}}}\n");
    ( "Emphasis and strong emphasis (example 350)",
      "\n{P:{Em:{e:*}foo bar{e:*}}}\n" );
    ("Emphasis and strong emphasis (example 351)", "\n{P:a * foo bar*}\n");
    ("Emphasis and strong emphasis (example 352)", "\n{P:a*\"foo\"*}\n");
    ("Emphasis and strong emphasis (example 353)", "\n{P:*\194\160a\194\160*}\n");
    ( "Emphasis and strong emphasis (example 354)",
      "\n{P:foo{Em:{e:*}bar{e:*}}}\n" );
    ("Emphasis and strong emphasis (example 355)", "\n{P:5{Em:{e:*}6{e:*}}78}\n");
    ( "Emphasis and strong emphasis (example 356)",
      "\n{P:{Em:{e:_}foo bar{e:_}}}\n" );
    ("Emphasis and strong emphasis (example 357)", "\n{P:_ foo bar_}\n");
    ("Emphasis and strong emphasis (example 358)", "\n{P:a_\"foo\"_}\n");
    ("Emphasis and strong emphasis (example 359)", "\n{P:foo_bar_}\n");
    ("Emphasis and strong emphasis (example 360)", "\n{P:5_6_78}\n");
    ( "Emphasis and strong emphasis (example 361)",
      "\n\
       {P:\208\191\209\128\208\184\209\129\209\130\208\176\208\189\209\143\208\188_\209\129\209\130\209\128\208\181\208\188\209\143\209\130\209\129\209\143_}\n"
    );
    ("Emphasis and strong emphasis (example 362)", "\n{P:aa_\"bb\"_cc}\n");
    ( "Emphasis and strong emphasis (example 363)",
      "\n{P:foo-{Em:{e:_}(bar){e:_}}}\n" );
    ("Emphasis and strong emphasis (example 364)", "\n{P:_foo*}\n");
    ("Emphasis and strong emphasis (example 365)", "\n{P:*foo bar *}\n");
    ("Emphasis and strong emphasis (example 366)", "\n{P:*foo bar\n*}\n");
    ("Emphasis and strong emphasis (example 367)", "\n{P:*(*foo)}\n");
    ( "Emphasis and strong emphasis (example 368)",
      "\n{P:{Em:{e:*}({Em:{e:*}foo{e:*}}){e:*}}}\n" );
    ( "Emphasis and strong emphasis (example 369)",
      "\n{P:{Em:{e:*}foo{e:*}}bar}\n" );
    ("Emphasis and strong emphasis (example 370)", "\n{P:_foo bar _}\n");
    ("Emphasis and strong emphasis (example 371)", "\n{P:_(_foo)}\n");
    ( "Emphasis and strong emphasis (example 372)",
      "\n{P:{Em:{e:_}({Em:{e:_}foo{e:_}}){e:_}}}\n" );
    ("Emphasis and strong emphasis (example 373)", "\n{P:_foo_bar}\n");
    ( "Emphasis and strong emphasis (example 374)",
      "\n\
       {P:_\208\191\209\128\208\184\209\129\209\130\208\176\208\189\209\143\208\188_\209\129\209\130\209\128\208\181\208\188\209\143\209\130\209\129\209\143}\n"
    );
    ( "Emphasis and strong emphasis (example 375)",
      "\n{P:{Em:{e:_}foo_bar_baz{e:_}}}\n" );
    ( "Emphasis and strong emphasis (example 376)",
      "\n{P:{Em:{e:_}(bar){e:_}}.}\n" );
    ( "Emphasis and strong emphasis (example 377)",
      "\n{P:{St:{e:**}foo bar{e:**}}}\n" );
    ("Emphasis and strong emphasis (example 378)", "\n{P:** foo bar**}\n");
    ("Emphasis and strong emphasis (example 379)", "\n{P:a**\"foo\"**}\n");
    ( "Emphasis and strong emphasis (example 380)",
      "\n{P:foo{St:{e:**}bar{e:**}}}\n" );
    ( "Emphasis and strong emphasis (example 381)",
      "\n{P:{St:{e:__}foo bar{e:__}}}\n" );
    ("Emphasis and strong emphasis (example 382)", "\n{P:__ foo bar__}\n");
    ("Emphasis and strong emphasis (example 383)", "\n{P:__\nfoo bar__}\n");
    ("Emphasis and strong emphasis (example 384)", "\n{P:a__\"foo\"__}\n");
    ("Emphasis and strong emphasis (example 385)", "\n{P:foo__bar__}\n");
    ("Emphasis and strong emphasis (example 386)", "\n{P:5__6__78}\n");
    ( "Emphasis and strong emphasis (example 387)",
      "\n\
       {P:\208\191\209\128\208\184\209\129\209\130\208\176\208\189\209\143\208\188__\209\129\209\130\209\128\208\181\208\188\209\143\209\130\209\129\209\143__}\n"
    );
    ( "Emphasis and strong emphasis (example 388)",
      "\n{P:{St:{e:__}foo, {St:{e:__}bar{e:__}}, baz{e:__}}}\n" );
    ( "Emphasis and strong emphasis (example 389)",
      "\n{P:foo-{St:{e:__}(bar){e:__}}}\n" );
    ("Emphasis and strong emphasis (example 390)", "\n{P:**foo bar **}\n");
    ("Emphasis and strong emphasis (example 391)", "\n{P:**(**foo)}\n");
    ( "Emphasis and strong emphasis (example 392)",
      "\n{P:{Em:{e:*}({St:{e:**}foo{e:**}}){e:*}}}\n" );
    ( "Emphasis and strong emphasis (example 393)",
      "\n\
       {P:{St:{e:**}Gomphocarpus ({Em:{e:*}Gomphocarpus physocarpus{e:*}}, syn.\n\
       {Em:{e:*}Asclepias physocarpa{e:*}}){e:**}}}\n" );
    ( "Emphasis and strong emphasis (example 394)",
      "\n{P:{St:{e:**}foo \"{Em:{e:*}bar{e:*}}\" foo{e:**}}}\n" );
    ( "Emphasis and strong emphasis (example 395)",
      "\n{P:{St:{e:**}foo{e:**}}bar}\n" );
    ("Emphasis and strong emphasis (example 396)", "\n{P:__foo bar __}\n");
    ("Emphasis and strong emphasis (example 397)", "\n{P:__(__foo)}\n");
    ( "Emphasis and strong emphasis (example 398)",
      "\n{P:{Em:{e:_}({St:{e:__}foo{e:__}}){e:_}}}\n" );
    ("Emphasis and strong emphasis (example 399)", "\n{P:__foo__bar}\n");
    ( "Emphasis and strong emphasis (example 400)",
      "\n\
       {P:__\208\191\209\128\208\184\209\129\209\130\208\176\208\189\209\143\208\188__\209\129\209\130\209\128\208\181\208\188\209\143\209\130\209\129\209\143}\n"
    );
    ( "Emphasis and strong emphasis (example 401)",
      "\n{P:{St:{e:__}foo__bar__baz{e:__}}}\n" );
    ( "Emphasis and strong emphasis (example 402)",
      "\n{P:{St:{e:__}(bar){e:__}}.}\n" );
    ( "Emphasis and strong emphasis (example 403)",
      "\n{P:{Em:{e:*}foo {Ln:{L:[}bar{L:]}{L:(}{URL:/url}{L:)}}{e:*}}}\n" );
    ( "Emphasis and strong emphasis (example 404)",
      "\n{P:{Em:{e:*}foo\nbar{e:*}}}\n" );
    ( "Emphasis and strong emphasis (example 405)",
      "\n{P:{Em:{e:_}foo {St:{e:__}bar{e:__}} baz{e:_}}}\n" );
    ( "Emphasis and strong emphasis (example 406)",
      "\n{P:{Em:{e:_}foo {Em:{e:_}bar{e:_}} baz{e:_}}}\n" );
    ( "Emphasis and strong emphasis (example 407)",
      "\n{P:{Em:{e:_}{Em:{e:_}foo{e:_}} bar{e:_}}}\n" );
    ( "Emphasis and strong emphasis (example 408)",
      "\n{P:{Em:{e:*}foo {Em:{e:*}bar{e:*}}{e:*}}}\n" );
    ( "Emphasis and strong emphasis (example 409)",
      "\n{P:{Em:{e:*}foo {St:{e:**}bar{e:**}} baz{e:*}}}\n" );
    ( "Emphasis and strong emphasis (example 410)",
      "\n{P:{Em:{e:*}foo{St:{e:**}bar{e:**}}baz{e:*}}}\n" );
    ( "Emphasis and strong emphasis (example 411)",
      "\n{P:{Em:{e:*}foo**bar{e:*}}}\n" );
    ( "Emphasis and strong emphasis (example 412)",
      "\n{P:{Em:{e:*}{St:{e:**}foo{e:**}} bar{e:*}}}\n" );
    ( "Emphasis and strong emphasis (example 413)",
      "\n{P:{Em:{e:*}foo {St:{e:**}bar{e:**}}{e:*}}}\n" );
    ( "Emphasis and strong emphasis (example 414)",
      "\n{P:{Em:{e:*}foo{St:{e:**}bar{e:**}}{e:*}}}\n" );
    ( "Emphasis and strong emphasis (example 415)",
      "\n{P:foo{Em:{e:*}{St:{e:**}bar{e:**}}{e:*}}baz}\n" );
    ( "Emphasis and strong emphasis (example 416)",
      "\n{P:foo{St:{e:**}{St:{e:**}{St:{e:**}bar{e:**}}{e:**}}{e:**}}***baz}\n"
    );
    ( "Emphasis and strong emphasis (example 417)",
      "\n\
       {P:{Em:{e:*}foo {St:{e:**}bar {Em:{e:*}baz{e:*}} bim{e:**}} bop{e:*}}}\n"
    );
    ( "Emphasis and strong emphasis (example 418)",
      "\n\
       {P:{Em:{e:*}foo \
       {Ln:{L:[}{Em:{e:*}bar{e:*}}{L:]}{L:(}{URL:/url}{L:)}}{e:*}}}\n" );
    ( "Emphasis and strong emphasis (example 419)",
      "\n{P:** is not an empty emphasis}\n" );
    ( "Emphasis and strong emphasis (example 420)",
      "\n{P:**** is not an empty strong emphasis}\n" );
    ( "Emphasis and strong emphasis (example 421)",
      "\n{P:{St:{e:**}foo {Ln:{L:[}bar{L:]}{L:(}{URL:/url}{L:)}}{e:**}}}\n" );
    ( "Emphasis and strong emphasis (example 422)",
      "\n{P:{St:{e:**}foo\nbar{e:**}}}\n" );
    ( "Emphasis and strong emphasis (example 423)",
      "\n{P:{St:{e:__}foo {Em:{e:_}bar{e:_}} baz{e:__}}}\n" );
    ( "Emphasis and strong emphasis (example 424)",
      "\n{P:{St:{e:__}foo {St:{e:__}bar{e:__}} baz{e:__}}}\n" );
    ( "Emphasis and strong emphasis (example 425)",
      "\n{P:{St:{e:__}{St:{e:__}foo{e:__}} bar{e:__}}}\n" );
    ( "Emphasis and strong emphasis (example 426)",
      "\n{P:{St:{e:**}foo {St:{e:**}bar{e:**}}{e:**}}}\n" );
    ( "Emphasis and strong emphasis (example 427)",
      "\n{P:{St:{e:**}foo {Em:{e:*}bar{e:*}} baz{e:**}}}\n" );
    ( "Emphasis and strong emphasis (example 428)",
      "\n{P:{St:{e:**}foo{Em:{e:*}bar{e:*}}baz{e:**}}}\n" );
    ( "Emphasis and strong emphasis (example 429)",
      "\n{P:{St:{e:**}{Em:{e:*}foo{e:*}} bar{e:**}}}\n" );
    ( "Emphasis and strong emphasis (example 430)",
      "\n{P:{St:{e:**}foo {Em:{e:*}bar{e:*}}{e:**}}}\n" );
    ( "Emphasis and strong emphasis (example 431)",
      "\n\
       {P:{St:{e:**}foo {Em:{e:*}bar {St:{e:**}baz{e:**}}\n\
       bim{e:*}} bop{e:**}}}\n" );
    ( "Emphasis and strong emphasis (example 432)",
      "\n\
       {P:{St:{e:**}foo \
       {Ln:{L:[}{Em:{e:*}bar{e:*}}{L:]}{L:(}{URL:/url}{L:)}}{e:**}}}\n" );
    ( "Emphasis and strong emphasis (example 433)",
      "\n{P:__ is not an empty emphasis}\n" );
    ( "Emphasis and strong emphasis (example 434)",
      "\n{P:____ is not an empty strong emphasis}\n" );
    ("Emphasis and strong emphasis (example 435)", "\n{P:foo ***}\n");
    ( "Emphasis and strong emphasis (example 436)",
      "\n{P:foo {Em:{e:*}{Esc:\\*}{e:*}}}\n" );
    ( "Emphasis and strong emphasis (example 437)",
      "\n{P:foo {Em:{e:*}_{e:*}}}\n" );
    ("Emphasis and strong emphasis (example 438)", "\n{P:foo *****}\n");
    ( "Emphasis and strong emphasis (example 439)",
      "\n{P:foo {St:{e:**}{Esc:\\*}{e:**}}}\n" );
    ( "Emphasis and strong emphasis (example 440)",
      "\n{P:foo {St:{e:**}_{e:**}}}\n" );
    ("Emphasis and strong emphasis (example 441)", "\n{P:*{Em:{e:*}foo{e:*}}}\n");
    ("Emphasis and strong emphasis (example 442)", "\n{P:{Em:{e:*}foo{e:*}}*}\n");
    ( "Emphasis and strong emphasis (example 443)",
      "\n{P:*{St:{e:**}foo{e:**}}}\n" );
    ( "Emphasis and strong emphasis (example 444)",
      "\n{P:***{Em:{e:*}foo{e:*}}}\n" );
    ( "Emphasis and strong emphasis (example 445)",
      "\n{P:{St:{e:**}foo{e:**}}*}\n" );
    ( "Emphasis and strong emphasis (example 446)",
      "\n{P:{Em:{e:*}foo{e:*}}***}\n" );
    ("Emphasis and strong emphasis (example 447)", "\n{P:foo ___}\n");
    ( "Emphasis and strong emphasis (example 448)",
      "\n{P:foo {Em:{e:_}{Esc:\\_}{e:_}}}\n" );
    ( "Emphasis and strong emphasis (example 449)",
      "\n{P:foo {Em:{e:_}*{e:_}}}\n" );
    ("Emphasis and strong emphasis (example 450)", "\n{P:foo _____}\n");
    ( "Emphasis and strong emphasis (example 451)",
      "\n{P:foo {St:{e:__}{Esc:\\_}{e:__}}}\n" );
    ( "Emphasis and strong emphasis (example 452)",
      "\n{P:foo {St:{e:__}*{e:__}}}\n" );
    ("Emphasis and strong emphasis (example 453)", "\n{P:_{Em:{e:_}foo{e:_}}}\n");
    ("Emphasis and strong emphasis (example 454)", "\n{P:{Em:{e:_}foo{e:_}}_}\n");
    ( "Emphasis and strong emphasis (example 455)",
      "\n{P:_{St:{e:__}foo{e:__}}}\n" );
    ( "Emphasis and strong emphasis (example 456)",
      "\n{P:___{Em:{e:_}foo{e:_}}}\n" );
    ( "Emphasis and strong emphasis (example 457)",
      "\n{P:{St:{e:__}foo{e:__}}_}\n" );
    ( "Emphasis and strong emphasis (example 458)",
      "\n{P:{Em:{e:_}foo{e:_}}___}\n" );
    ( "Emphasis and strong emphasis (example 459)",
      "\n{P:{St:{e:**}foo{e:**}}}\n" );
    ( "Emphasis and strong emphasis (example 460)",
      "\n{P:{Em:{e:*}{Em:{e:_}foo{e:_}}{e:*}}}\n" );
    ( "Emphasis and strong emphasis (example 461)",
      "\n{P:{St:{e:__}foo{e:__}}}\n" );
    ( "Emphasis and strong emphasis (example 462)",
      "\n{P:{Em:{e:_}{Em:{e:*}foo{e:*}}{e:_}}}\n" );
    ( "Emphasis and strong emphasis (example 463)",
      "\n{P:{St:{e:**}{St:{e:**}foo{e:**}}{e:**}}}\n" );
    ( "Emphasis and strong emphasis (example 464)",
      "\n{P:{St:{e:__}{St:{e:__}foo{e:__}}{e:__}}}\n" );
    ( "Emphasis and strong emphasis (example 465)",
      "\n{P:{St:{e:**}{St:{e:**}{St:{e:**}foo{e:**}}{e:**}}{e:**}}}\n" );
    ( "Emphasis and strong emphasis (example 466)",
      "\n{P:{Em:{e:*}{St:{e:**}foo{e:**}}{e:*}}}\n" );
    ( "Emphasis and strong emphasis (example 467)",
      "\n{P:{Em:{e:_}{St:{e:__}{St:{e:__}foo{e:__}}{e:__}}{e:_}}}\n" );
    ( "Emphasis and strong emphasis (example 468)",
      "\n{P:{Em:{e:*}foo _bar{e:*}} baz_}\n" );
    ( "Emphasis and strong emphasis (example 469)",
      "\n{P:{Em:{e:*}foo {St:{e:__}bar *baz bim{e:__}} bam{e:*}}}\n" );
    ( "Emphasis and strong emphasis (example 470)",
      "\n{P:**foo {St:{e:**}bar baz{e:**}}}\n" );
    ( "Emphasis and strong emphasis (example 471)",
      "\n{P:*foo {Em:{e:*}bar baz{e:*}}}\n" );
    ( "Emphasis and strong emphasis (example 472)",
      "\n{P:*{Ln:{L:[}bar*{L:]}{L:(}{URL:/url}{L:)}}}\n" );
    ( "Emphasis and strong emphasis (example 473)",
      "\n{P:_foo {Ln:{L:[}bar_{L:]}{L:(}{URL:/url}{L:)}}}\n" );
    ( "Emphasis and strong emphasis (example 474)",
      "\n{P:*{HT:<img src=\"foo\" title=\"*\"/>}}\n" );
    ( "Emphasis and strong emphasis (example 475)",
      "\n{P:**{HT:<a href=\"**\">}}\n" );
    ( "Emphasis and strong emphasis (example 476)",
      "\n{P:__{HT:<a href=\"__\">}}\n" );
    ( "Emphasis and strong emphasis (example 477)",
      "\n{P:{Em:{e:*}a {C:{c:`}*{c:`}}{e:*}}}\n" );
    ( "Emphasis and strong emphasis (example 478)",
      "\n{P:{Em:{e:_}a {C:{c:`}_{c:`}}{e:_}}}\n" );
    ( "Emphasis and strong emphasis (example 479)",
      "\n{P:**a{Al:{L:<}{URL:http://foo.bar/?q=**}{L:>}}}\n" );
    ( "Emphasis and strong emphasis (example 480)",
      "\n{P:__a{Al:{L:<}{URL:http://foo.bar/?q=__}{L:>}}}\n" );
    ( "Links (example 481)",
      "\n{P:{Ln:{L:[}link{L:]}{L:(}{URL:/uri} {LT:\"title\"}{L:)}}}\n" );
    ("Links (example 482)", "\n{P:{Ln:{L:[}link{L:]}{L:(}{URL:/uri}{L:)}}}\n");
    ("Links (example 483)", "\n{P:{Ln:{L:[}link{L:]}{L:(}{L:)}}}\n");
    ("Links (example 484)", "\n{P:{Ln:{L:[}link{L:]}{L:(}{URL:<>}{L:)}}}\n");
    ("Links (example 485)", "\n{P:{Ln:{L:[}link{L:]}}(/my uri)}\n");
    ( "Links (example 486)",
      "\n{P:{Ln:{L:[}link{L:]}{L:(}{URL:</my uri>}{L:)}}}\n" );
    ("Links (example 487)", "\n{P:{Ln:{L:[}link{L:]}}(foo\nbar)}\n");
    ("Links (example 488)", "\n{P:{Ln:{L:[}link{L:]}}({HT:<foo\nbar>})}\n");
    ("Links (example 489)", "\n{P:{Ln:{L:[}a{L:]}{L:(}{URL:<b)c>}{L:)}}}\n");
    ("Links (example 490)", "\n{P:{Ln:{L:[}link{L:]}}(<foo{Esc:\\>})}\n");
    ( "Links (example 491)",
      "\n\
       {P:{Ln:{L:[}a{L:]}}(<b)c\n\
       {Ln:{L:[}a{L:]}}(<b)c>\n\
       {Ln:{L:[}a{L:]}}({HT:<b>}c)}\n" );
    ( "Links (example 492)",
      "\n{P:{Ln:{L:[}link{L:]}{L:(}{URL:\\(foo\\)}{L:)}}}\n" );
    ( "Links (example 493)",
      "\n{P:{Ln:{L:[}link{L:]}{L:(}{URL:foo(and(bar))}{L:)}}}\n" );
    ( "Links (example 494)",
      "\n{P:{Ln:{L:[}link{L:]}{L:(}{URL:foo\\(and\\(bar\\)}{L:)}}}\n" );
    ( "Links (example 495)",
      "\n{P:{Ln:{L:[}link{L:]}{L:(}{URL:<foo(and(bar)>}{L:)}}}\n" );
    ( "Links (example 496)",
      "\n{P:{Ln:{L:[}link{L:]}{L:(}{URL:foo\\)\\:}{L:)}}}\n" );
    ( "Links (example 497)",
      "\n\
       {P:{Ln:{L:[}link{L:]}{L:(}{URL:#fragment}{L:)}}}\n\n\
       {P:{Ln:{L:[}link{L:]}{L:(}{URL:http://example.com#fragment}{L:)}}}\n\n\
       {P:{Ln:{L:[}link{L:]}{L:(}{URL:http://example.com?foo=3#frag}{L:)}}}\n"
    );
    ( "Links (example 498)",
      "\n{P:{Ln:{L:[}link{L:]}{L:(}{URL:foo\\bar}{L:)}}}\n" );
    ( "Links (example 499)",
      "\n{P:{Ln:{L:[}link{L:]}{L:(}{URL:foo%20b&auml;}{L:)}}}\n" );
    ( "Links (example 500)",
      "\n{P:{Ln:{L:[}link{L:]}{L:(}{URL:\"title\"}{L:)}}}\n" );
    ( "Links (example 501)",
      "\n\
       {P:{Ln:{L:[}link{L:]}{L:(}{URL:/url} {LT:\"title\"}{L:)}}\n\
       {Ln:{L:[}link{L:]}{L:(}{URL:/url} {LT:'title'}{L:)}}\n\
       {Ln:{L:[}link{L:]}{L:(}{URL:/url} {LT:(title)}{L:)}}}\n" );
    ( "Links (example 502)",
      "\n\
       {P:{Ln:{L:[}link{L:]}{L:(}{URL:/url} {LT:\"title \\\"&quot;\"}{L:)}}}\n"
    );
    ( "Links (example 503)",
      "\n{P:{Ln:{L:[}link{L:]}{L:(}{URL:/url\194\160\"title\"}{L:)}}}\n" );
    ( "Links (example 504)",
      "\n{P:{Ln:{L:[}link{L:]}}(/url \"title \"and\" title\")}\n" );
    ( "Links (example 505)",
      "\n\
       {P:{Ln:{L:[}link{L:]}{L:(}{URL:/url} {LT:'title \"and\" title'}{L:)}}}\n"
    );
    ( "Links (example 506)",
      "\n{P:{Ln:{L:[}link{L:]}{L:(}   {URL:/uri}\n  {LT:\"title\"}  {L:)}}}\n"
    );
    ("Links (example 507)", "\n{P:{Ln:{L:[}link{L:]}} (/uri)}\n");
    ("Links (example 508)", "\n{P:[link [foo {Ln:{L:[}bar{L:]}}]](/uri)}\n");
    ("Links (example 509)", "\n{P:{Ln:{L:[}link{L:]}} bar](/uri)}\n");
    ( "Links (example 510)",
      "\n{P:[link {Ln:{L:[}bar{L:]}{L:(}{URL:/uri}{L:)}}}\n" );
    ( "Links (example 511)",
      "\n{P:{Ln:{L:[}link {Esc:\\[}bar{L:]}{L:(}{URL:/uri}{L:)}}}\n" );
    ( "Links (example 512)",
      "\n\
       {P:{Ln:{L:[}link {Em:{e:*}foo {St:{e:**}bar{e:**}} \
       {C:{c:`}#{c:`}}{e:*}}{L:]}{L:(}{URL:/uri}{L:)}}}\n" );
    ( "Links (example 513)",
      "\n\
       {P:{Ln:{L:[}{Im:{L:![}moon{L:]}{L:(}{URL:moon.jpg}{L:)}}{L:]}{L:(}{URL:/uri}{L:)}}}\n"
    );
    ( "Links (example 514)",
      "\n{P:[foo {Ln:{L:[}bar{L:]}{L:(}{URL:/uri}{L:)}}](/uri)}\n" );
    ( "Links (example 515)",
      "\n\
       {P:[foo {Em:{e:*}[bar \
       {Ln:{L:[}baz{L:]}{L:(}{URL:/uri}{L:)}}](/uri){e:*}}](/uri)}\n" );
    ( "Links (example 516)",
      "\n\
       {P:{Im:{L:![}[{Ln:{L:[}foo{L:]}{L:(}{URL:uri1}{L:)}}](uri2){L:]}{L:(}{URL:uri3}{L:)}}}\n"
    );
    ("Links (example 517)", "\n{P:*{Ln:{L:[}foo*{L:]}{L:(}{URL:/uri}{L:)}}}\n");
    ( "Links (example 518)",
      "\n{P:{Ln:{L:[}foo *bar{L:]}{L:(}{URL:baz*}{L:)}}}\n" );
    ("Links (example 519)", "\n{P:*foo {Ln:{L:[}bar* baz{L:]}}}\n");
    ("Links (example 520)", "\n{P:[foo {HT:<bar attr=\"](baz)\">}}\n");
    ("Links (example 521)", "\n{P:[foo{C:{c:`}](/uri){c:`}}}\n");
    ( "Links (example 522)",
      "\n{P:[foo{Al:{L:<}{URL:http://example.com/?search=](uri)}{L:>}}}\n" );
    ( "Links (example 523)",
      "\n\
       {P:{Ln:{L:[}foo{L:]}{LL:[bar]}}}\n\n\
       {LR:{LL:[bar]}{L::} {URL:/url} {LT:\"title\"}}\n" );
    ( "Links (example 524)",
      "\n\
       {P:[link [foo {Ln:{L:[}bar{L:]}}]]{Ln:{L:[}ref{L:]}}}\n\n\
       {LR:{LL:[ref]}{L::} {URL:/uri}}\n" );
    ( "Links (example 525)",
      "\n\
       {P:{Ln:{L:[}link {Esc:\\[}bar{L:]}{LL:[ref]}}}\n\n\
       {LR:{LL:[ref]}{L::} {URL:/uri}}\n" );
    ( "Links (example 526)",
      "\n\
       {P:{Ln:{L:[}link {Em:{e:*}foo {St:{e:**}bar{e:**}} \
       {C:{c:`}#{c:`}}{e:*}}{L:]}{LL:[ref]}}}\n\n\
       {LR:{LL:[ref]}{L::} {URL:/uri}}\n" );
    ( "Links (example 527)",
      "\n\
       {P:{Ln:{L:[}{Im:{L:![}moon{L:]}{L:(}{URL:moon.jpg}{L:)}}{L:]}{LL:[ref]}}}\n\n\
       {LR:{LL:[ref]}{L::} {URL:/uri}}\n" );
    ( "Links (example 528)",
      "\n\
       {P:[foo {Ln:{L:[}bar{L:]}{L:(}{URL:/uri}{L:)}}]{Ln:{L:[}ref{L:]}}}\n\n\
       {LR:{LL:[ref]}{L::} {URL:/uri}}\n" );
    ( "Links (example 529)",
      "\n\
       {P:[foo {Em:{e:*}bar \
       {Ln:{L:[}baz{L:]}{LL:[ref]}}{e:*}}]{Ln:{L:[}ref{L:]}}}\n\n\
       {LR:{LL:[ref]}{L::} {URL:/uri}}\n" );
    ( "Links (example 530)",
      "\n\
       {P:*{Ln:{L:[}foo*{L:]}{LL:[ref]}}}\n\n\
       {LR:{LL:[ref]}{L::} {URL:/uri}}\n" );
    ( "Links (example 531)",
      "\n\
       {P:{Ln:{L:[}foo *bar{L:]}{LL:[ref]}}}\n\n\
       {LR:{LL:[ref]}{L::} {URL:/uri}}\n" );
    ( "Links (example 532)",
      "\n\
       {P:[foo {HT:<bar attr=\"][ref]\">}}\n\n\
       {LR:{LL:[ref]}{L::} {URL:/uri}}\n" );
    ( "Links (example 533)",
      "\n{P:[foo{C:{c:`}][ref]{c:`}}}\n\n{LR:{LL:[ref]}{L::} {URL:/uri}}\n" );
    ( "Links (example 534)",
      "\n\
       {P:[foo{Al:{L:<}{URL:http://example.com/?search=][ref]}{L:>}}}\n\n\
       {LR:{LL:[ref]}{L::} {URL:/uri}}\n" );
    ( "Links (example 535)",
      "\n\
       {P:{Ln:{L:[}foo{L:]}{LL:[BaR]}}}\n\n\
       {LR:{LL:[bar]}{L::} {URL:/url} {LT:\"title\"}}\n" );
    ( "Links (example 536)",
      "\n\
       {P:{Ln:{L:[}\208\162\208\190\208\187\208\191\208\190\208\185{L:]}{LL:[\208\162\208\190\208\187\208\191\208\190\208\185]}} \
       is a Russian word.}\n\n\
       {LR:{LL:[\208\162\208\158\208\155\208\159\208\158\208\153]}{L::} \
       {URL:/url}}\n" );
    ( "Links (example 537)",
      "\n\
       {LR:{LL:[Foo\n\
      \  bar]}{L::} {URL:/url}}\n\n\
       {P:{Ln:{L:[}Baz{L:]}{LL:[Foo bar]}}}\n" );
    ( "Links (example 538)",
      "\n\
       {P:{Ln:{L:[}foo{L:]}} {Ln:{L:[}bar{L:]}}}\n\n\
       {LR:{LL:[bar]}{L::} {URL:/url} {LT:\"title\"}}\n" );
    ( "Links (example 539)",
      "\n\
       {P:{Ln:{L:[}foo{L:]}}\n\
       {Ln:{L:[}bar{L:]}}}\n\n\
       {LR:{LL:[bar]}{L::} {URL:/url} {LT:\"title\"}}\n" );
    ( "Links (example 540)",
      "\n\
       {LR:{LL:[foo]}{L::} {URL:/url1}}\n\n\
       {LR:{LL:[foo]}{L::} {URL:/url2}}\n\n\
       {P:{Ln:{L:[}bar{L:]}{LL:[foo]}}}\n" );
    ( "Links (example 541)",
      "\n\
       {P:{Ln:{L:[}bar{L:]}{LL:[foo\\!]}}}\n\n\
       {LR:{LL:[foo!]}{L::} {URL:/url}}\n" );
    ( "Links (example 542)",
      "\n{P:{Ln:{L:[}foo{L:]}}[ref[]}\n\n{P:[ref[]: /uri}\n" );
    ( "Links (example 543)",
      "\n\
       {P:{Ln:{L:[}foo{L:]}}[ref{Ln:{L:[}bar{L:]}}]}\n\n\
       {P:[ref{Ln:{L:[}bar{L:]}}]: /uri}\n" );
    ( "Links (example 544)",
      "\n{P:[[{Ln:{L:[}foo{L:]}}]]}\n\n{P:[[{Ln:{L:[}foo{L:]}}]]: /url}\n" );
    ( "Links (example 545)",
      "\n\
       {P:{Ln:{L:[}foo{L:]}{LL:[ref\\[]}}}\n\n\
       {LR:{LL:[ref\\[]}{L::} {URL:/uri}}\n" );
    ( "Links (example 546)",
      "\n\
       {LR:{LL:[bar\\\\]}{L::} {URL:/uri}}\n\n\
       {P:{Ln:{L:[}bar{Esc:\\\\}{L:]}}}\n" );
    ("Links (example 547)", "\n{P:[]}\n\n{P:[]: /uri}\n");
    ("Links (example 548)", "\n{P:[\n ]}\n\n{P:[\n ]: /uri}\n");
    ( "Links (example 549)",
      "\n\
       {P:{Ln:{L:[}foo{L:]}{LL:[]}}}\n\n\
       {LR:{LL:[foo]}{L::} {URL:/url} {LT:\"title\"}}\n" );
    ( "Links (example 550)",
      "\n\
       {P:{Ln:{L:[}{Em:{e:*}foo{e:*}} bar{L:]}{LL:[]}}}\n\n\
       {LR:{LL:[*foo* bar]}{L::} {URL:/url} {LT:\"title\"}}\n" );
    ( "Links (example 551)",
      "\n\
       {P:{Ln:{L:[}Foo{L:]}{LL:[]}}}\n\n\
       {LR:{LL:[foo]}{L::} {URL:/url} {LT:\"title\"}}\n" );
    ( "Links (example 552)",
      "\n\
       {P:{Ln:{L:[}foo{L:]}} \n\
       []}\n\n\
       {LR:{LL:[foo]}{L::} {URL:/url} {LT:\"title\"}}\n" );
    ( "Links (example 553)",
      "\n\
       {P:{Ln:{L:[}foo{L:]}}}\n\n\
       {LR:{LL:[foo]}{L::} {URL:/url} {LT:\"title\"}}\n" );
    ( "Links (example 554)",
      "\n\
       {P:{Ln:{L:[}{Em:{e:*}foo{e:*}} bar{L:]}}}\n\n\
       {LR:{LL:[*foo* bar]}{L::} {URL:/url} {LT:\"title\"}}\n" );
    ( "Links (example 555)",
      "\n\
       {P:[{Ln:{L:[}{Em:{e:*}foo{e:*}} bar{L:]}}]}\n\n\
       {LR:{LL:[*foo* bar]}{L::} {URL:/url} {LT:\"title\"}}\n" );
    ( "Links (example 556)",
      "\n{P:[[bar {Ln:{L:[}foo{L:]}}}\n\n{LR:{LL:[foo]}{L::} {URL:/url}}\n" );
    ( "Links (example 557)",
      "\n\
       {P:{Ln:{L:[}Foo{L:]}}}\n\n\
       {LR:{LL:[foo]}{L::} {URL:/url} {LT:\"title\"}}\n" );
    ( "Links (example 558)",
      "\n{P:{Ln:{L:[}foo{L:]}} bar}\n\n{LR:{LL:[foo]}{L::} {URL:/url}}\n" );
    ( "Links (example 559)",
      "\n{P:{Esc:\\[}foo]}\n\n{LR:{LL:[foo]}{L::} {URL:/url} {LT:\"title\"}}\n"
    );
    ( "Links (example 560)",
      "\n{LR:{LL:[foo*]}{L::} {URL:/url}}\n\n{P:*{Ln:{L:[}foo*{L:]}}}\n" );
    ( "Links (example 561)",
      "\n\
       {P:{Ln:{L:[}foo{L:]}{LL:[bar]}}}\n\n\
       {LR:{LL:[foo]}{L::} {URL:/url1}}\n\
       {LR:{LL:[bar]}{L::} {URL:/url2}}\n" );
    ( "Links (example 562)",
      "\n{P:{Ln:{L:[}foo{L:]}{LL:[]}}}\n\n{LR:{LL:[foo]}{L::} {URL:/url1}}\n" );
    ( "Links (example 563)",
      "\n{P:{Ln:{L:[}foo{L:]}{L:(}{L:)}}}\n\n{LR:{LL:[foo]}{L::} {URL:/url1}}\n"
    );
    ( "Links (example 564)",
      "\n\
       {P:{Ln:{L:[}foo{L:]}}(not a link)}\n\n\
       {LR:{LL:[foo]}{L::} {URL:/url1}}\n" );
    ( "Links (example 565)",
      "\n\
       {P:{Ln:{L:[}foo{L:]}{LL:[bar]}}{Ln:{L:[}baz{L:]}}}\n\n\
       {LR:{LL:[baz]}{L::} {URL:/url}}\n" );
    ( "Links (example 566)",
      "\n\
       {P:{Ln:{L:[}foo{L:]}{LL:[bar]}}{Ln:{L:[}baz{L:]}}}\n\n\
       {LR:{LL:[baz]}{L::} {URL:/url1}}\n\
       {LR:{LL:[bar]}{L::} {URL:/url2}}\n" );
    ( "Links (example 567)",
      "\n\
       {P:{Ln:{L:[}foo{L:]}{LL:[bar]}}{Ln:{L:[}baz{L:]}}}\n\n\
       {LR:{LL:[baz]}{L::} {URL:/url1}}\n\
       {LR:{LL:[foo]}{L::} {URL:/url2}}\n" );
    ( "Images (example 568)",
      "\n{P:{Im:{L:![}foo{L:]}{L:(}{URL:/url} {LT:\"title\"}{L:)}}}\n" );
    ( "Images (example 569)",
      "\n\
       {P:{Im:{L:![}foo {Em:{e:*}bar{e:*}}{L:]}}}\n\n\
       {LR:{LL:[foo *bar*]}{L::} {URL:train.jpg} {LT:\"train & tracks\"}}\n" );
    ( "Images (example 570)",
      "\n\
       {P:{Im:{L:![}foo \
       {Im:{L:![}bar{L:]}{L:(}{URL:/url}{L:)}}{L:]}{L:(}{URL:/url2}{L:)}}}\n" );
    ( "Images (example 571)",
      "\n\
       {P:{Im:{L:![}foo \
       {Ln:{L:[}bar{L:]}{L:(}{URL:/url}{L:)}}{L:]}{L:(}{URL:/url2}{L:)}}}\n" );
    ( "Images (example 572)",
      "\n\
       {P:{Im:{L:![}foo {Em:{e:*}bar{e:*}}{L:]}{LL:[]}}}\n\n\
       {LR:{LL:[foo *bar*]}{L::} {URL:train.jpg} {LT:\"train & tracks\"}}\n" );
    ( "Images (example 573)",
      "\n\
       {P:{Im:{L:![}foo {Em:{e:*}bar{e:*}}{L:]}{LL:[foobar]}}}\n\n\
       {LR:{LL:[FOOBAR]}{L::} {URL:train.jpg} {LT:\"train & tracks\"}}\n" );
    ( "Images (example 574)",
      "\n{P:{Im:{L:![}foo{L:]}{L:(}{URL:train.jpg}{L:)}}}\n" );
    ( "Images (example 575)",
      "\n\
       {P:My {Im:{L:![}foo bar{L:]}{L:(}{URL:/path/to/train.jpg}  \
       {LT:\"title\"}   {L:)}}}\n" );
    ("Images (example 576)", "\n{P:{Im:{L:![}foo{L:]}{L:(}{URL:<url>}{L:)}}}\n");
    ("Images (example 577)", "\n{P:{Im:{L:![}{L:]}{L:(}{URL:/url}{L:)}}}\n");
    ( "Images (example 578)",
      "\n{P:{Im:{L:![}foo{L:]}{LL:[bar]}}}\n\n{LR:{LL:[bar]}{L::} {URL:/url}}\n"
    );
    ( "Images (example 579)",
      "\n{P:{Im:{L:![}foo{L:]}{LL:[bar]}}}\n\n{LR:{LL:[BAR]}{L::} {URL:/url}}\n"
    );
    ( "Images (example 580)",
      "\n\
       {P:{Im:{L:![}foo{L:]}{LL:[]}}}\n\n\
       {LR:{LL:[foo]}{L::} {URL:/url} {LT:\"title\"}}\n" );
    ( "Images (example 581)",
      "\n\
       {P:{Im:{L:![}{Em:{e:*}foo{e:*}} bar{L:]}{LL:[]}}}\n\n\
       {LR:{LL:[*foo* bar]}{L::} {URL:/url} {LT:\"title\"}}\n" );
    ( "Images (example 582)",
      "\n\
       {P:{Im:{L:![}Foo{L:]}{LL:[]}}}\n\n\
       {LR:{LL:[foo]}{L::} {URL:/url} {LT:\"title\"}}\n" );
    ( "Images (example 583)",
      "\n\
       {P:{Im:{L:![}foo{L:]}} \n\
       []}\n\n\
       {LR:{LL:[foo]}{L::} {URL:/url} {LT:\"title\"}}\n" );
    ( "Images (example 584)",
      "\n\
       {P:{Im:{L:![}foo{L:]}}}\n\n\
       {LR:{LL:[foo]}{L::} {URL:/url} {LT:\"title\"}}\n" );
    ( "Images (example 585)",
      "\n\
       {P:{Im:{L:![}{Em:{e:*}foo{e:*}} bar{L:]}}}\n\n\
       {LR:{LL:[*foo* bar]}{L::} {URL:/url} {LT:\"title\"}}\n" );
    ( "Images (example 586)",
      "\n\
       {P:{Im:{L:![}{Ln:{L:[}foo{L:]}}{L:]}}}\n\n\
       {P:[{Ln:{L:[}foo{L:]}}]: /url \"title\"}\n" );
    ( "Images (example 587)",
      "\n\
       {P:{Im:{L:![}Foo{L:]}}}\n\n\
       {LR:{LL:[foo]}{L::} {URL:/url} {LT:\"title\"}}\n" );
    ( "Images (example 588)",
      "\n{P:!{Esc:\\[}foo]}\n\n{LR:{LL:[foo]}{L::} {URL:/url} {LT:\"title\"}}\n"
    );
    ( "Images (example 589)",
      "\n\
       {P:{Esc:\\!}{Ln:{L:[}foo{L:]}}}\n\n\
       {LR:{LL:[foo]}{L::} {URL:/url} {LT:\"title\"}}\n" );
    ( "Autolinks (example 590)",
      "\n{P:{Al:{L:<}{URL:http://foo.bar.baz}{L:>}}}\n" );
    ( "Autolinks (example 591)",
      "\n\
       {P:{Al:{L:<}{URL:http://foo.bar.baz/test?q=hello&id=22&boolean}{L:>}}}\n"
    );
    ( "Autolinks (example 592)",
      "\n{P:{Al:{L:<}{URL:irc://foo.bar:2233/baz}{L:>}}}\n" );
    ( "Autolinks (example 593)",
      "\n{P:{Al:{L:<}{URL:MAILTO:FOO@BAR.BAZ}{L:>}}}\n" );
    ("Autolinks (example 594)", "\n{P:{Al:{L:<}{URL:a+b+c:d}{L:>}}}\n");
    ( "Autolinks (example 595)",
      "\n{P:{Al:{L:<}{URL:made-up-scheme://foo,bar}{L:>}}}\n" );
    ("Autolinks (example 596)", "\n{P:{Al:{L:<}{URL:http://../}{L:>}}}\n");
    ( "Autolinks (example 597)",
      "\n{P:{Al:{L:<}{URL:localhost:5001/foo}{L:>}}}\n" );
    ("Autolinks (example 598)", "\n{P:<http://foo.bar/baz bim>}\n");
    ( "Autolinks (example 599)",
      "\n{P:{Al:{L:<}{URL:http://example.com/\\[\\}{L:>}}}\n" );
    ( "Autolinks (example 600)",
      "\n{P:{Al:{L:<}{URL:foo@bar.example.com}{L:>}}}\n" );
    ( "Autolinks (example 601)",
      "\n{P:{Al:{L:<}{URL:foo+special@Bar.baz-bar0.com}{L:>}}}\n" );
    ("Autolinks (example 602)", "\n{P:<foo{Esc:\\+}@bar.example.com>}\n");
    ("Autolinks (example 603)", "\n{P:<>}\n");
    ("Autolinks (example 604)", "\n{P:< http://foo.bar >}\n");
    ("Autolinks (example 605)", "\n{P:<m:abc>}\n");
    ("Autolinks (example 606)", "\n{P:<foo.bar.baz>}\n");
    ("Autolinks (example 607)", "\n{P:http://example.com}\n");
    ("Autolinks (example 608)", "\n{P:foo@bar.example.com}\n");
    ("Raw HTML (example 609)", "\n{P:{HT:<a>}{HT:<bab>}{HT:<c2c>}}\n");
    ("Raw HTML (example 610)", "\n{P:{HT:<a/>}{HT:<b2/>}}\n");
    ("Raw HTML (example 611)", "\n{P:{HT:<a  />}{HT:<b2\ndata=\"foo\" >}}\n");
    ( "Raw HTML (example 612)",
      "\n\
       {P:{HT:<a foo=\"bar\" bam = 'baz <em>\"</em>'\n\
       _boolean zoop:33=zoop:33 />}}\n" );
    ( "Raw HTML (example 613)",
      "\n{P:Foo {HT:<responsive-image src=\"foo.jpg\" />}}\n" );
    ("Raw HTML (example 614)", "\n{P:<33> <__>}\n");
    ("Raw HTML (example 615)", "\n{P:<a h*#ref=\"hi\">}\n");
    ("Raw HTML (example 616)", "\n{P:<a href=\"hi'> <a href=hi'>}\n");
    ( "Raw HTML (example 617)",
      "\n{P:< a><\nfoo><bar/ >\n<foo bar=baz\nbim!bop />}\n" );
    ("Raw HTML (example 618)", "\n{P:<a href='bar'title=title>}\n");
    ("Raw HTML (example 619)", "\n{P:{HT:</a>}{HT:</foo >}}\n");
    ("Raw HTML (example 620)", "\n{P:</a href=\"foo\">}\n");
    ( "Raw HTML (example 621)",
      "\n{P:foo {CM:<!-- this is a\ncomment - with hyphen -->}}\n" );
    ( "Raw HTML (example 622)",
      "\n{P:foo {CM:<!-- not a comment -- two hyphens -->}}\n" );
    ( "Raw HTML (example 623)",
      "\n{P:foo {CM:<!-->} foo -->}\n\n{P:foo {CM:<!-- foo--->}}\n" );
    ("Raw HTML (example 624)", "\n{P:foo {Pi:<?php echo $a; ?>}}\n");
    ("Raw HTML (example 625)", "\n{P:foo {HT:<!ELEMENT br EMPTY>}}\n");
    ("Raw HTML (example 626)", "\n{P:foo {HT:<![CDATA[>&<]]>}}\n");
    ("Raw HTML (example 627)", "\n{P:foo {HT:<a href=\"&ouml;\">}}\n");
    ("Raw HTML (example 628)", "\n{P:foo {HT:<a href=\"\\*\">}}\n");
    ("Raw HTML (example 629)", "\n{P:<a href=\"{Esc:\\\"}\">}\n");
    ("Hard line breaks (example 630)", "\n{P:foo{BR:  \n}baz}\n");
    ("Hard line breaks (example 631)", "\n{P:foo{BR:\\\n}baz}\n");
    ("Hard line breaks (example 632)", "\n{P:foo{BR:       \n}baz}\n");
    ("Hard line breaks (example 633)", "\n{P:foo{BR:  \n}     bar}\n");
    ("Hard line breaks (example 634)", "\n{P:foo{BR:\\\n}     bar}\n");
    ("Hard line breaks (example 635)", "\n{P:{Em:{e:*}foo{BR:  \n}bar{e:*}}}\n");
    ("Hard line breaks (example 636)", "\n{P:{Em:{e:*}foo{BR:\\\n}bar{e:*}}}\n");
    ("Hard line breaks (example 637)", "\n{P:{C:{c:`}code \nspan{c:`}}}\n");
    ("Hard line breaks (example 638)", "\n{P:{C:{c:`}code\\\nspan{c:`}}}\n");
    ("Hard line breaks (example 639)", "\n{P:{HT:<a href=\"foo  \nbar\">}}\n");
    ("Hard line breaks (example 640)", "\n{P:{HT:<a href=\"foo\\\nbar\">}}\n");
    ("Hard line breaks (example 641)", "\n{P:foo\\}\n");
    ("Hard line breaks (example 642)", "\n{P:foo  }\n");
    ("Hard line breaks (example 643)", "\n{H3:{h:###} foo\\}\n");
    ("Hard line breaks (example 644)", "\n{H3:{h:###} foo  }\n");
    ("Soft line breaks (example 645)", "\n{P:foo\nbaz}\n");
    ("Soft line breaks (example 646)", "\n{P:foo \n baz}\n");
    ("Textual content (example 647)", "\n{P:hello $.;'there}\n");
    ( "Textual content (example 648)",
      "\n{P:Foo \207\135\207\129\225\191\134\206\189}\n" );
    ("Textual content (example 649)", "\n{P:Multiple     spaces}\n");
  ]

let custom =
  [
    ( "Quote markers don't end up inside inner list items",
      "\n\
       {Q:{q:>} {BL:{LI:{l:-} {P:Hello}}\n\
       {q:>} {LI:{l:-} {P:Two}\n\
       {q:>}}\n\
       {q:>} {LI:{l:-} {P:Three}}}}\n" );
    ( "Nested bullet lists don't break ordered list parsing",
      "\n\
       {OL:{LI:{l:1.} {P:A}\n\
      \   {BL:{LI:{l:*} {P:A1}}\n\
      \   {LI:{l:*} {P:A2}}}}\n\
       {LI:{l:2.} {P:B}}}\n" );
    ( "Creates a code node for blank-line fenced blocks",
      "\n{FC:{c:```}\n{cT:\n}{c:```}}\n" );
    ("Can immediately end an opened blockquote", "\n{Q:{q:>}}\n{P:word}\n");
    ( "Matches emphasis/strong marks by their original size",
      "\n{P:a*{Em:{e:*}{St:{e:**}b{e:**}}{e:*}}c}\n" );
    ( "Treats textarea as a single HTML block",
      "{HB:<textarea>\n\n*foo*\n\n_bar_\n\n</textarea>}" );
    ( "Emits nodes for quote markers before a setext header underline",
      "\n{Q:{q:>} {SH2:Title\n{q:>} more\n{q:>} {h:---}}}" );
  ]

let extensions =
  [
    ( "Tables (example 198)",
      "\n\
       {TB:{TH:{tb:|} {TC:foo} {tb:|} {TC:bar} {tb:|}}\n\
       {tb:| --- | --- |}\n\
       {TR:{tb:|} {TC:baz} {tb:|} {TC:bim} {tb:|}}}",
      [] );
    ( "Tables (example 199)",
      "\n\
       {TB:{TH:{tb:|} {TC:abc} {tb:|} {TC:defghi} {tb:|}}\n\
       {tb::-: | -----------:}\n\
       {TR:{TC:bar} {tb:|} {TC:baz}}}",
      [] );
    ( "Tables (example 200)",
      "\n\
       {TB:{TH:{tb:|} {TC:f{Esc:\\|}oo}  {tb:|}}\n\
       {tb:| ------ |}\n\
       {TR:{tb:|} {TC:b {C:{c:`}\\|{c:`}} az} {tb:|}}\n\
       {TR:{tb:|} {TC:b {St:{e:**}{Esc:\\|}{e:**}} im} {tb:|}}}",
      [] );
    ( "Tables (example 201)",
      "\n\
       {TB:{TH:{tb:|} {TC:abc} {tb:|} {TC:def} {tb:|}}\n\
       {tb:| --- | --- |}\n\
       {TR:{tb:|} {TC:bar} {tb:|} {TC:baz} {tb:|}}}\n\
       {Q:{q:>} {P:bar}}",
      [] );
    ( "Tables (example 202)",
      "\n\
       {TB:{TH:{tb:|} {TC:abc} {tb:|} {TC:def} {tb:|}}\n\
       {tb:| --- | --- |}\n\
       {TR:{tb:|} {TC:bar} {tb:|} {TC:baz} {tb:|}}\n\
       {TR:{TC:bar}}}\n\n\
       {P:bar}",
      [] );
    ("Tables (example 203)", "\n{P:| abc | def |\n| --- |\n| bar |}", []);
    ( "Tables (example 204)",
      "\n\
       {TB:{TH:{tb:|} {TC:abc} {tb:|} {TC:def} {tb:|}}\n\
       {tb:| --- | --- |}\n\
       {TR:{tb:|} {TC:bar} {tb:|}}\n\
       {TR:{tb:|} {TC:bar} {tb:|} {TC:baz} {tb:|} {TC:boo} {tb:|}}}",
      [] );
    ( "Tables (example 205)",
      "\n{TB:{TH:{tb:|} {TC:abc} {tb:|} {TC:def} {tb:|}}\n{tb:| --- | --- |}}",
      [] );
    ( "Tables (in blockquote)",
      "\n\
       {Q:{q:>} {TB:{TH:{tb:|} {TC:one} {tb:|} {TC:two} {tb:|}}\n\
       {q:>} {tb:| --- | --- |}\n\
       {q:>} {TR:{tb:|} {TC:123} {tb:|} {TC:456} {tb:|}}}\n\
       {q:>}\n\
       {q:>} {P:Okay}}",
      [] );
    ( "Tables (empty header)",
      "\n\
       {TB:{TH:{tb:|} {tb:|} {tb:|}}\n\
       {tb:| :-: | :-: |}\n\
       {TR:{tb:|} {TC:One} {tb:|} {TC:Two} {tb:|}}}",
      [] );
    ( "Tables (nested list)",
      "\n\
       {BL:{LI:{l:-} {TB:{TH:{tb:|} {TC:Table} {tb:|}}\n\
      \  {tb:|:--|}}\n\
      \  {BL:{LI:{l:-} {TB:{TH:{tb:|} {TC:Table} {tb:|}}\n\
      \    {tb:|:--|}}\n\
      \    {BL:{LI:{l:-} {TB:{TH:{tb:|} {TC:Table} {tb:|}}\n\
      \      {tb:|:--|}}}}}}}}",
      [] );
    ( "Tables (end paragraph)",
      "\n\
       {P:Hello}\n\
       {TB:{TH:{tb:|} {TC:foo} {tb:|} {TC:bar} {tb:|}}\n\
       {tb:| --- | --- |}\n\
       {TR:{tb:|} {TC:baz} {tb:|} {TC:bim} {tb:|}}}",
      [] );
    ( "Tables (invalid tables don't end paragraph)",
      "\n{P:Hello\n| abc | def |\n| --- |\n| bar |}",
      [] );
    ( "Tables (end paragraph in list)",
      "\n\
       {BL:{LI: {l:-} {P:para}}}\n\
      \ {TB:{TH:{tb:|} {TC:abc} {tb:|} {TC:def} {tb:|}}\n\
      \ {tb:| --- | --- |}\n\
      \ {TR:{tb:|} {TC:bar} {tb:|} {TC:baz} {tb:|}}}",
      [] );
    ( "Task list (example 279)",
      "\n{BL:{LI:{l:-} {T:{t:[ ]} foo}}\n{LI:{l:-} {T:{t:[x]} bar}}}",
      [] );
    ( "Task list (example 280)",
      "\n\
       {BL:{LI:{l:-} {T:{t:[x]} foo}\n\
      \  {BL:{LI:{l:-} {T:{t:[ ]} bar}}\n\
      \  {LI:{l:-} {T:{t:[x]} baz}}}}\n\
       {LI:{l:-} {T:{t:[ ]} bim}}}",
      [] );
    ("Autolink (example 622)", "\n{P:{URL:www.commonmark.org}}", []);
    ( "Autolink (example 623)",
      "\n{P:Visit {URL:www.commonmark.org/help} for more information.}",
      [] );
    ( "Autolink (example 624)",
      "\n\
       {P:Visit {URL:www.commonmark.org}.}\n\n\
       {P:Visit {URL:www.commonmark.org/a.b}.}",
      [] );
    ( "Autolink (example 625)",
      "\n\
       {P:{URL:www.google.com/search?q=Markup+(business)}}\n\n\
       {P:{URL:www.google.com/search?q=Markup+(business)}))}\n\n\
       {P:({URL:www.google.com/search?q=Markup+(business)})}\n\n\
       {P:({URL:www.google.com/search?q=Markup+(business)}}",
      [] );
    ( "Autolink (example 626)",
      "\n{P:{URL:www.google.com/search?q=(business))+ok}}",
      [] );
    ( "Autolink (example 627)",
      "\n\
       {P:{URL:www.google.com/search?q=commonmark&hl=en}}\n\n\
       {P:{URL:www.google.com/search?q=commonmark}{Entity:&hl;}}",
      [] );
    ("Autolink (example 628)", "\n{P:{URL:www.commonmark.org/he}<lp}", []);
    ( "Autolink (example 629)",
      "\n\
       {P:{URL:http://commonmark.org}}\n\n\
       {P:(Visit \
       {URL:https://encrypted.google.com/search?q=Markup+(business)})}",
      [] );
    ("Autolink (example 630)", "\n{P:{URL:foo@bar.baz}}", []);
    ( "Autolink (example 631)",
      "\n\
       {P:hello@mail+xyz.example isn't valid, but {URL:hello+xyz@mail.example} \
       is.}",
      [] );
    ( "Autolink (example 632)",
      "\n\
       {P:{URL:a.b-c_d@a.b}}\n\n\
       {P:{URL:a.b-c_d@a.b}.}\n\n\
       {P:a.b-c_d@a.b-}\n\n\
       {P:a.b-c_d@a.b_}",
      [] );
    ( "Autolink (example 633)",
      "\n\
       {P:{URL:mailto:foo@bar.baz}}\n\n\
       {P:{URL:mailto:a.b-c_d@a.b}}\n\n\
       {P:{URL:mailto:a.b-c_d@a.b}.}\n\n\
       {P:{URL:mailto:a.b-c_d@a.b}/}\n\n\
       {P:mailto:a.b-c_d@a.b-}\n\n\
       {P:mailto:a.b-c_d@a.b_}\n\n\
       {P:{URL:xmpp:foo@bar.baz}}\n\n\
       {P:{URL:xmpp:foo@bar.baz}.}",
      [] );
    ( "Autolink (example 634)",
      "\n\
       {P:{URL:xmpp:foo@bar.baz/txt}}\n\n\
       {P:{URL:xmpp:foo@bar.baz/txt@bin}}\n\n\
       {P:{URL:xmpp:foo@bar.baz/txt@bin.com}}",
      [] );
    ("Autolink (example 635)", "\n{P:{URL:xmpp:foo@bar.baz/txt}/bin}", []);
    ("Task list (in ordered list)", "\n{OL:{LI:{l:1.} {T:{t:[X]} Okay}}}", []);
    ( "Task list (versus table)",
      "\n\
       {BL:{LI:{l:-} {TB:{TH:{TC:[ ] foo} {tb:|} {TC:bar}}\n\
      \  {tb:--- | ---}}}}",
      [] );
    ( "Task list (versus setext header)",
      "\n{OL:{LI:{l:1.} {SH1:{Ln:{L:[}X{L:]}} foo\n   {h:===}}}}",
      [] );
    ( "Strikethrough (example 491)",
      "\n{P:{Th:{tm:~~}Hi{tm:~~}} Hello, world!}",
      [] );
    ( "Strikethrough (example 492)",
      "\n{P:This ~~has a}\n\n{P:new paragraph~~.}",
      [] );
    ( "Strikethrough (nested)",
      "\n{P:Nesting {St:{e:**}with {Th:{tm:~~}emphasis{tm:~~}}{e:**}}.}",
      [] );
    ( "Strikethrough (overlapping)",
      "\n\
       {P:One {St:{e:**}two ~~three{e:**}} four~~}\n\n\
       {P:One {Th:{tm:~~}two **three{tm:~~}} four**}",
      [] );
    ("Strikethrough (escaped)", "\n{P:A {Esc:\\~}~b c~~}", []);
    ( "Strikethrough around spaces",
      "\n\
       {P:One ~~ two~~ three {Th:{tm:~~}.foo.{tm:~~}} a~~.foo.~~a \
       {Th:{tm:~~}blah{tm:~~}}.}",
      [] );
    ( "Subscript",
      "\n\
       {P:One {Sub:{sub:~}two{sub:~}} {Em:{e:*}one \
       {Sub:{sub:~}two{sub:~}}{e:*}}}",
      [] );
    ("Subscript (no spaces)", "\n{P:One ~two three~}", []);
    ( "Subscript (escapes)",
      "\n{P:One {Sub:{sub:~}two{Esc:\\ }th{Esc:\\~}ree{sub:~}}}",
      [] );
    ( "Superscript",
      "\n\
       {P:One {Sup:{sup:^}two{sup:^}} {Em:{e:*}one \
       {Sup:{sup:^}two{sup:^}}{e:*}}}",
      [] );
    ("Superscript (no spaces)", "\n{P:One ^two three^}", []);
    ( "Superscript (escapes)",
      "\n{P:One {Sup:{sup:^}two{Esc:\\ }th{Esc:\\^}ree{sup:^}}}",
      [] );
    ("Emoji", "\n{P:Hello {ji::smile:} {ji::100:}}", []);
    ("Emoji (format)", "\n{P:Hello :smi le: :1.00: ::}", []);
    ( "Disable syntax",
      "\n\
       {BL:{LI:{l:-} {P:List still {Em:{e:*}works{e:*}}}}}\n\n\
       {P:> No quote, no ^sup^}\n\n\
       {P:No setext either\n\
       ===}",
      [ "Superscript"; "Blockquote"; "SetextHeading" ] );
    ("Autolink (.co.uk)", "\n{P:{URL:www.blah.co.uk/path}}", []);
    ("Autolink (email .co.uk)", "\n{P:{URL:foo@bar.co.uk}}", []);
    ( "Autolink (http://www.foo-bar.com/)",
      "\n{P:{URL:http://www.foo-bar.com/}}",
      [] );
    ( "Autolink (exclude underscores)",
      "\n{P:http://www.foo_/ http://foo_.com}",
      [] );
    ( "Autolink (in image)",
      "\n{P:{Im:{L:![}Link: {URL:http://foo.com/}{L:]}{L:(}{URL:x.jpg}{L:)}}}",
      [] );
  ]
