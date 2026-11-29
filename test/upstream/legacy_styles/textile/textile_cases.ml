open Codemirror_ml_legacy_modes

let parser = Textile.textile
let text = Mode.text

let units values =
  match Mode.Text.of_code_units values with
  | Ok value -> value
  | Error _ -> failwith "Invalid UTF-16 fixture"

(* Traces from the pinned Textile and StringStream callbacks. Each entry
   records the consumed UTF-16 length and style, using "-" for null. *)
let scenarios =
  [
    ( "inline HTML backreferences",
      [
        (text "x <em>x</em>", "2:-|1:-|4:-|1:-|4:-");
        (text "x <em>x</e>", "2:-|9:comment");
        (text "x <em >x</em>", "2:-|11:comment");
        (text "x <em ></em>", "2:-|1:-|4:-|1:-|4:-");
        (text "x <a<a<a", "2:-|1:-|1:-|1:-|1:-|1:-|1:-");
        (text "x <a<a<a>x</a>", "2:-|12:comment");
        (text "x <em >x</EM>", "2:-|1:-|5:-|1:-|4:-");
        (text "x <x >x\nx</x>", "2:-|11:comment");
        (text "x <x >x>xx</x>", "2:-|12:comment");
      ] );
    ( "plain",
      [
        (text "hello world 😀", "14:-");
        ( text "raw _plain leftover-- and \"quote",
          "4:-|1:-|14:-|2:-|5:-|1:-|5:-" );
        (text "x\r\ny\u{2028}z", "6:-");
        ( units [| 0xd800; 0x5f; 0x2a; 0x78; 0x2a; 0x5f; 0xdc00 |],
          "1:-|1:emphasis|0:emphasis|0:emphasis|1:emphasis|1:emphasis|1:emphasis|1:emphasis|1:-"
        );
        (text "p\t.", "3:-");
        (text "", "");
      ] );
    ( "blocks",
      [
        ( text "h1. Main",
          "2:heading heading-1|0:heading heading-1|1:heading \
           heading-1|5:heading heading-1" );
        (text "still h1", "8:heading heading-1");
        ( text "h2.. Across",
          "2:heading heading-2|0:heading heading-2|2:heading \
           heading-2|7:heading heading-2" );
        (text "", "");
        (text "level cleared", "13:heading heading-undefined");
        ( text "h3(foo){color:red}[en]<>(. Third",
          "2:heading heading-3|23:propertyName|1:heading heading-3|6:heading \
           heading-3" );
        ( text "h4. Four",
          "2:heading heading-4|0:heading heading-4|1:heading \
           heading-4|5:heading heading-4" );
        ( text "h5. Five",
          "2:heading heading-5|0:heading heading-5|1:heading \
           heading-5|5:heading heading-5" );
        ( text "h6. Six",
          "2:heading heading-6|0:heading heading-6|1:heading \
           heading-6|4:heading heading-6" );
        (text "h7. Invalid", "11:heading heading-6");
        (text "H2. Upper", "9:heading heading-6");
        (text "p. Body", "1:-|0:-|1:-|5:-");
        ( text "div(right). Box",
          "3:punctuation|7:propertyName|1:punctuation|4:punctuation" );
        (text "bq.. Quote", "2:bracket|0:bracket|2:bracket|6:bracket");
        ( text "inside *bold*",
          "7:bracket|1:bracket strong|0:bracket strong|0:bracket \
           strong|4:bracket strong|1:bracket strong" );
        (text "", "");
        (text "remains quote", "13:bracket");
        ( text "fn123. Foot [12] after",
          "5:variable|0:variable|1:variable|6:variable|4:variable \
           qualifier|6:variable qualifier" );
        (text "fn. Invalid", "11:variable qualifier");
        ( text "bc. *not styled*",
          "2:monospace|0:monospace|1:monospace|1:monospace|1:monospace|0:monospace|0:monospace|10:monospace|1:monospace"
        );
        ( text "pre. @no@",
          "3:operator|0:operator|1:operator|1:operator|1:operator|0:operator|0:operator|2:operator|1:operator"
        );
        ( text "notextile. +no+",
          "9:string.special|0:string.special|1:string.special|1:string.special|1:string.special|0:string.special|0:string.special|2:string.special|1:string.special"
        );
        ( text "table. label",
          "5:variableName.special qualifier|0:variableName.special \
           qualifier|1:variableName.special qualifier|6:variableName.special \
           qualifier" );
        ( text "p.. paragraph",
          "1:qualifier|0:qualifier|2:qualifier|10:qualifier" );
        (text "", "");
        (text "remains plain", "13:-");
        ( text "h1.",
          "2:heading heading-1|0:heading heading-1|1:heading heading-1" );
        ( text "h2..",
          "2:heading heading-2|0:heading heading-2|2:heading heading-2" );
      ] );
    ( "disabled",
      [
        (text "bc.. sample", "2:monospace|0:monospace|2:monospace|7:monospace");
        (text "## class", "8:monospace");
        (text "|_. no table |", "1:monospace|1:monospace|12:monospace");
        (text "[ref]https://x", "1:monospace|13:monospace");
        (text "- one:=", "1:monospace|5:monospace|1:monospace");
        (text "<b>yes</b>", "1:monospace|5:monospace|1:monospace|3:monospace");
        (text "", "");
        ( text "*no* \"yes\":url (tm) <em x>y</em>",
          "1:monospace|0:monospace|0:monospace|2:monospace|1:monospace|1:monospace|9:link|1:monospace|4:character|1:monospace|12:comment"
        );
        (text "p. Reset", "1:-|0:-|1:-|6:-");
        (text "text", "4:-");
        (text "pre..", "3:operator|0:operator|2:operator");
        (text "", "");
        (text "code", "4:operator");
        ( text "notextile..",
          "9:string.special|0:string.special|2:string.special" );
        (text "", "");
        (text "still disabled", "14:string.special");
        ( text "div. Reset",
          "3:punctuation|0:punctuation|1:punctuation|6:punctuation" );
      ] );
    ( "lists",
      [
        (text "# Thing", "1:list|0:list|0:list|6:list");
        ( text "##(id){x}[en]=)) Item",
          "2:list.special|14:propertyName|0:list.special|5:list.special" );
        (text "### Third", "3:list|0:list|0:list|6:list");
        (text "#### fourth", "4:list|0:list|0:list|7:list");
        (text "* first", "1:list|0:list|0:list|6:list");
        ( text "** second",
          "2:list.special|0:list.special|0:list.special|7:list.special" );
        (text "*** third", "3:list|0:list|0:list|6:list");
        (text "**** fourth", "4:list|0:list|0:list|7:list");
        (text "*# mixed", "1:list|7:list");
        (text "#* mixed", "1:list|1:list|6:list");
        (text "####", "4:list");
        ( text "##\u{a0}space",
          "2:list.special|0:list.special|0:list.special|6:list.special" );
        (text "", "");
        (text "#\tTab", "1:list|0:list|0:list|4:list");
      ] );
    ( "definition",
      [
        (text "- term:= meaning", "8:list|0:list|0:list|8:list");
        (text "continues", "9:list");
        (text "", "");
        (text "cleared", "7:-");
        (text "- term:=", "8:list");
        ( text "next *strong*",
          "5:list|1:list strong|0:list strong|0:list strong|6:list \
           strong|1:list strong" );
        (text "", "");
        (text "continues", "9:list");
        (text "tail=:  ", "4:list|1:list|3:list");
        (text "same type so far", "16:list");
        (text "", "");
        (text "plain", "5:-");
        ( text "- first:= - second:=",
          "9:list|0:list|0:list|1:list|1:list|8:list|1:list" );
        (text "- first:=- second:=value", "19:list|0:list|0:list|5:list");
        (text "- \t:= \t", "7:list");
        (text "", "");
        (text "spanning", "8:list");
        (text "- :==", "5:list");
        (text "- xyz:invalid", "1:list|12:list");
      ] );
    ( "tables",
      [
        ( text "| left | right |",
          "1:variableName.special|0:variableName.special|6:variableName.special|0:variableName.special|1:variableName.special|0:variableName.special|7:variableName.special|0:variableName.special|1:variableName.special"
        );
        ( text "|_.\\2/3(css).Title|Cell|_.=./(bad)|last|",
          "3:variableName.special \
           operator|10:propertyName|5:variableName.special \
           operator|0:variableName.special operator|1:variableName.special \
           operator|0:variableName.special operator|4:variableName.special \
           operator|0:variableName.special operator|3:variableName.special \
           operator|2:propertyName|1:variableName.special \
           operator|1:variableName.special operator|4:variableName.special \
           operator|0:variableName.special operator|1:variableName.special \
           operator|0:variableName.special operator|4:variableName.special \
           operator|0:variableName.special operator|1:variableName.special \
           operator" );
        ( text "|/3[en]{yes}<>.body|",
          "1:variableName.special|14:propertyName|4:variableName.special|0:variableName.special|1:variableName.special"
        );
        ( text "||",
          "1:variableName.special|0:variableName.special|0:variableName.special|1:variableName.special"
        );
        (text "|", "1:variableName.special");
        (text "| x| ", "5:variableName.special");
        (text "  | x|", "6:variableName.special");
        ( text "| plain |",
          "1:variableName.special|0:variableName.special|7:variableName.special|0:variableName.special|1:variableName.special"
        );
        ( text "| one| \"link\":x !image! =things <b> |",
          "1:variableName.special|0:variableName.special|4:variableName.special|0:variableName.special|1:variableName.special|0:variableName.special|1:variableName.special|1:variableName.special|4:variableName.special|1:variableName.special|23:variableName.special|0:variableName.special|1:variableName.special"
        );
        ( text "|_. *strong* |_.*no*|",
          "3:variableName.special operator|0:variableName.special \
           operator|1:variableName.special operator|1:variableName.special \
           strong operator|0:variableName.special strong \
           operator|0:variableName.special strong \
           operator|6:variableName.special strong \
           operator|1:variableName.special strong \
           operator|2:variableName.special operator|1:variableName.special \
           operator|1:variableName.special operator|1:variableName.special \
           strong operator|0:variableName.special strong \
           operator|0:variableName.special strong \
           operator|2:variableName.special strong \
           operator|1:variableName.special strong \
           operator|1:variableName.special operator" );
        (text "next", "4:variableName.special");
        (text "", "");
        ( text "|a|b|",
          "1:variableName.special|0:variableName.special|1:variableName.special|0:variableName.special|1:variableName.special|0:variableName.special|1:variableName.special|0:variableName.special|1:variableName.special"
        );
        ( text "|a|=.x|\\2x|-.|",
          "1:variableName.special|0:variableName.special|1:variableName.special|0:variableName.special|1:variableName.special|2:propertyName|1:variableName.special|0:variableName.special|1:variableName.special|0:variableName.special|3:variableName.special|0:variableName.special|1:variableName.special|0:variableName.special|1:variableName.special|1:variableName.special|0:variableName.special|1:variableName.special"
        );
        (text "|a\u{2028}b|", "5:variableName.special");
        ( text "|/١.x|",
          "1:variableName.special|0:variableName.special|4:variableName.special|0:variableName.special|1:variableName.special"
        );
      ] );
    ( "phrases",
      [
        ( text
            "+add+ **bold** ??cite?? @code@ -delete- _em_ [12] !image! \
             __italic__ %span% *strong* ~sub~ ^sup^",
          "1:inserted|0:inserted|0:inserted|3:inserted|1:inserted|1:-|2:strong|0:strong|0:strong|4:strong|2:strong|1:-|2:keyword|0:keyword|0:keyword|4:keyword|2:keyword|1:-|1:monospace|0:monospace|0:monospace|4:monospace|1:monospace|1:-|1:deleted|0:deleted|0:deleted|6:deleted|1:deleted|1:-|1:emphasis|0:emphasis|0:emphasis|2:emphasis|1:emphasis|1:-|4:qualifier|1:qualifier|1:qualifier \
           atom|0:qualifier atom|0:qualifier atom|5:qualifier atom|1:qualifier \
           atom|1:qualifier|2:qualifier emphasis|0:qualifier \
           emphasis|0:qualifier emphasis|6:qualifier emphasis|2:qualifier \
           emphasis|1:qualifier|1:qualifier quote|0:qualifier \
           quote|0:qualifier quote|4:qualifier quote|1:qualifier \
           quote|1:qualifier|1:qualifier strong|0:qualifier strong|0:qualifier \
           strong|6:qualifier strong|1:qualifier \
           strong|1:qualifier|1:qualifier content.special|0:qualifier \
           content.special|0:qualifier content.special|3:qualifier \
           content.special|1:qualifier content.special|1:qualifier|1:qualifier \
           content.special|0:qualifier content.special|0:qualifier \
           content.special|3:qualifier content.special|1:qualifier \
           content.special" );
        ( text "+**??@-_[1]!__%*~^word^~*%__!_-@??**+",
          "1:inserted qualifier|0:inserted qualifier|0:inserted \
           qualifier|2:inserted strong qualifier|0:inserted strong \
           qualifier|0:inserted strong qualifier|2:inserted strong keyword \
           qualifier|0:inserted strong keyword qualifier|0:inserted strong \
           keyword qualifier|1:inserted strong keyword monospace \
           qualifier|0:inserted strong keyword monospace qualifier|0:inserted \
           strong keyword monospace qualifier|1:inserted strong keyword \
           monospace deleted qualifier|0:inserted strong keyword monospace \
           deleted qualifier|0:inserted strong keyword monospace deleted \
           qualifier|1:inserted strong keyword monospace deleted emphasis \
           qualifier|3:propertyName|0:inserted strong keyword monospace \
           deleted emphasis qualifier|1:inserted strong keyword monospace \
           deleted emphasis qualifier|2:inserted strong keyword monospace \
           deleted emphasis qualifier emphasis|0:inserted strong keyword \
           monospace deleted emphasis qualifier emphasis|0:inserted strong \
           keyword monospace deleted emphasis qualifier emphasis|1:inserted \
           strong keyword monospace deleted emphasis qualifier \
           emphasis|1:inserted strong keyword monospace deleted emphasis \
           qualifier emphasis strong|0:inserted strong keyword monospace \
           deleted emphasis qualifier emphasis strong|0:inserted strong \
           keyword monospace deleted emphasis qualifier emphasis \
           strong|1:inserted strong keyword monospace deleted emphasis \
           qualifier emphasis strong content.special|0:inserted strong keyword \
           monospace deleted emphasis qualifier emphasis strong \
           content.special|0:inserted strong keyword monospace deleted \
           emphasis qualifier emphasis strong content.special|1:inserted \
           strong keyword monospace deleted emphasis qualifier emphasis strong \
           content.special content.special|0:inserted strong keyword monospace \
           deleted emphasis qualifier emphasis strong content.special \
           content.special|0:inserted strong keyword monospace deleted \
           emphasis qualifier emphasis strong content.special \
           content.special|4:inserted strong keyword monospace deleted \
           emphasis qualifier emphasis strong content.special \
           content.special|1:inserted strong keyword monospace deleted \
           emphasis qualifier emphasis strong content.special \
           content.special|1:inserted strong keyword monospace deleted \
           emphasis qualifier emphasis strong content.special|1:inserted \
           strong keyword monospace deleted emphasis qualifier emphasis \
           strong|1:inserted strong keyword monospace deleted emphasis \
           qualifier emphasis|2:inserted strong keyword monospace deleted \
           emphasis qualifier emphasis|1:inserted strong keyword monospace \
           deleted emphasis qualifier|1:inserted strong keyword monospace \
           deleted emphasis qualifier|1:inserted strong keyword monospace \
           deleted qualifier|1:inserted strong keyword monospace \
           qualifier|2:inserted strong keyword qualifier|2:inserted strong \
           qualifier|1:inserted qualifier" );
        ( text "bq. ==*it*== text",
          "2:bracket qualifier|0:bracket qualifier|1:bracket \
           qualifier|1:bracket qualifier|2:string.special \
           bracket|0:string.special bracket|0:string.special \
           bracket|1:string.special bracket|0:string.special \
           bracket|0:string.special bracket|2:string.special \
           bracket|1:string.special bracket|2:string.special bracket|5:bracket \
           qualifier" );
        ( text "h3. _**both**_",
          "2:heading qualifier heading-3|0:heading qualifier \
           heading-3|1:heading qualifier heading-3|1:heading qualifier \
           heading-3|1:heading emphasis qualifier heading-3|0:heading emphasis \
           qualifier heading-3|0:heading emphasis qualifier \
           heading-3|2:heading emphasis qualifier heading-3|4:heading emphasis \
           qualifier heading-3|2:heading emphasis qualifier \
           heading-3|1:heading emphasis qualifier heading-3" );
        ( text "_one *two* three_",
          "1:heading emphasis qualifier heading-3|0:heading emphasis qualifier \
           heading-3|0:heading emphasis qualifier heading-3|4:heading emphasis \
           qualifier heading-3|1:heading emphasis qualifier strong \
           heading-3|0:heading emphasis qualifier strong heading-3|0:heading \
           emphasis qualifier strong heading-3|3:heading emphasis qualifier \
           strong heading-3|1:heading emphasis qualifier strong \
           heading-3|6:heading emphasis qualifier heading-3|1:heading emphasis \
           qualifier heading-3" );
        ( text "**x *y* z**",
          "2:heading strong qualifier heading-3|0:heading strong qualifier \
           heading-3|0:heading strong qualifier heading-3|2:heading strong \
           qualifier heading-3|1:heading strong qualifier strong \
           heading-3|0:heading strong qualifier strong heading-3|0:heading \
           strong qualifier strong heading-3|1:heading strong qualifier strong \
           heading-3|1:heading strong qualifier strong heading-3|2:heading \
           strong qualifier heading-3|2:heading strong qualifier heading-3" );
        ( text "_(___?)_ *(*a*)*",
          "1:heading emphasis qualifier heading-3|6:propertyName|0:heading \
           emphasis qualifier heading-3|1:heading emphasis qualifier \
           heading-3|1:heading qualifier heading-3|1:heading qualifier strong \
           heading-3|5:propertyName|0:heading qualifier strong \
           heading-3|1:heading qualifier strong heading-3" );
        ( text "*foo*bar *foo*bar* x*no* * foo* *foo *",
          "1:heading qualifier strong heading-3|0:heading qualifier strong \
           heading-3|0:heading qualifier strong heading-3|3:heading qualifier \
           strong heading-3|1:heading qualifier strong heading-3|4:heading \
           qualifier strong heading-3|1:heading qualifier strong \
           heading-3|3:heading qualifier strong heading-3|1:heading qualifier \
           strong heading-3|3:heading qualifier strong heading-3|1:heading \
           qualifier strong heading-3|2:heading qualifier heading-3|1:heading \
           qualifier heading-3|2:heading qualifier heading-3|1:heading \
           qualifier heading-3|1:heading qualifier heading-3|1:heading \
           qualifier heading-3|4:heading qualifier heading-3|1:heading \
           qualifier heading-3|1:heading qualifier heading-3|1:heading \
           qualifier heading-3|4:heading qualifier heading-3|1:heading \
           qualifier heading-3" );
        ( text "a_foo_ (!_ok_)? é_ok_ 汉*ok*",
          "1:heading qualifier heading-3|1:heading qualifier \
           heading-3|3:heading qualifier heading-3|1:heading qualifier \
           heading-3|1:heading qualifier heading-3|1:heading qualifier \
           heading-3|1:heading qualifier heading-3|1:heading emphasis \
           qualifier heading-3|0:heading emphasis qualifier \
           heading-3|0:heading emphasis qualifier heading-3|2:heading emphasis \
           qualifier heading-3|1:heading emphasis qualifier \
           heading-3|1:heading qualifier heading-3|1:heading qualifier \
           heading-3|2:heading qualifier heading-3|1:heading emphasis \
           qualifier heading-3|0:heading emphasis qualifier \
           heading-3|0:heading emphasis qualifier heading-3|2:heading emphasis \
           qualifier heading-3|1:heading emphasis qualifier \
           heading-3|2:heading qualifier heading-3|1:heading qualifier strong \
           heading-3|0:heading qualifier strong heading-3|0:heading qualifier \
           strong heading-3|2:heading qualifier strong heading-3|1:heading \
           qualifier strong heading-3" );
        ( text "*a*\u{a0}* *a * *\u{a0}a* *a*\u{85}",
          "1:heading qualifier strong heading-3|0:heading qualifier strong \
           heading-3|0:heading qualifier strong heading-3|1:heading qualifier \
           strong heading-3|1:heading qualifier strong heading-3|1:heading \
           qualifier heading-3|1:heading qualifier heading-3|1:heading \
           qualifier heading-3|1:heading qualifier strong heading-3|0:heading \
           qualifier strong heading-3|0:heading qualifier strong \
           heading-3|2:heading qualifier strong heading-3|1:heading qualifier \
           strong heading-3|1:heading qualifier strong heading-3|1:heading \
           qualifier strong heading-3|2:heading qualifier strong \
           heading-3|1:heading qualifier strong heading-3|1:heading qualifier \
           heading-3|1:heading qualifier strong heading-3|0:heading qualifier \
           strong heading-3|0:heading qualifier strong heading-3|1:heading \
           qualifier strong heading-3|1:heading qualifier strong \
           heading-3|1:heading qualifier heading-3" );
        ( text "*a\u{2028}x* *b*",
          "1:heading qualifier heading-3|3:heading qualifier \
           heading-3|1:heading qualifier heading-3|1:heading qualifier \
           heading-3|1:heading qualifier strong heading-3|0:heading qualifier \
           strong heading-3|0:heading qualifier strong heading-3|1:heading \
           qualifier strong heading-3|1:heading qualifier strong heading-3" );
        ( text "*a\u{2029}* *b*",
          "1:heading qualifier heading-3|2:heading qualifier \
           heading-3|1:heading qualifier heading-3|1:heading qualifier \
           heading-3|1:heading qualifier strong heading-3|0:heading qualifier \
           strong heading-3|0:heading qualifier strong heading-3|1:heading \
           qualifier strong heading-3|1:heading qualifier strong heading-3" );
        ( text "\u{2028}*x*",
          "1:heading qualifier heading-3|1:heading qualifier strong \
           heading-3|0:heading qualifier strong heading-3|0:heading qualifier \
           strong heading-3|1:heading qualifier strong heading-3|1:heading \
           qualifier strong heading-3" );
        ( text "[123] [x] ] [666] *a*",
          "5:heading qualifier heading-3|1:heading qualifier \
           heading-3|1:heading qualifier heading-3|5:heading qualifier \
           heading-3|5:heading qualifier heading-3|1:heading qualifier \
           heading-3|1:heading qualifier strong heading-3|0:heading qualifier \
           strong heading-3|0:heading qualifier strong heading-3|1:heading \
           qualifier strong heading-3|1:heading qualifier strong heading-3" );
        (text "", "");
        (text "foot cite resets", "16:-");
        ( text "==no *strong* [1]== yes",
          "2:string.special|0:string.special|0:string.special|3:string.special|1:string.special|0:string.special|0:string.special|6:string.special|1:string.special|1:string.special|3:string.special|2:string.special|4:qualifier"
        );
        ( text "text _[en]em_ %(c#id){x}span% --not-- -yes-",
          "5:qualifier|1:emphasis qualifier|4:propertyName|0:emphasis \
           qualifier|2:emphasis qualifier|1:emphasis \
           qualifier|1:qualifier|1:qualifier quote|9:propertyName|0:qualifier \
           quote|4:qualifier quote|1:qualifier \
           quote|1:qualifier|2:qualifier|3:qualifier|2:qualifier|1:qualifier|1:deleted \
           qualifier|0:deleted qualifier|0:deleted qualifier|3:deleted \
           qualifier|1:deleted qualifier" );
        ( text "*a**  ***b*** **c*",
          "1:qualifier strong|0:qualifier strong|0:qualifier \
           strong|1:qualifier strong|2:qualifier strong|2:qualifier \
           strong|2:strong qualifier strong|0:strong qualifier strong|0:strong \
           qualifier strong|1:strong qualifier strong|1:strong qualifier \
           strong|2:strong qualifier strong|1:qualifier \
           strong|1:qualifier|2:qualifier|1:qualifier|1:qualifier" );
        ( text "*a*.. *a*.*b*",
          "1:qualifier strong|0:qualifier strong|0:qualifier \
           strong|1:qualifier strong|1:qualifier \
           strong|3:qualifier|1:qualifier strong|0:qualifier \
           strong|0:qualifier strong|1:qualifier strong|1:qualifier \
           strong|1:qualifier|1:qualifier strong|0:qualifier \
           strong|0:qualifier strong|1:qualifier strong|1:qualifier strong" );
        ( text "*a..b*",
          "1:qualifier strong|0:qualifier strong|0:qualifier \
           strong|4:qualifier strong|1:qualifier strong" );
        (text "", "");
        (text "after a phrase spans a block", "28:-");
        ( text "??double?? ?single? =single= ==pair== || ^up^ ~down~",
          "2:keyword|0:keyword|0:keyword|6:keyword|2:keyword|1:-|1:-|6:-|1:-|1:-|1:-|6:-|1:-|1:-|2:string.special|0:string.special|0:string.special|4:string.special|2:string.special|4:-|1:content.special|0:content.special|0:content.special|2:content.special|1:content.special|1:-|1:content.special|0:content.special|0:content.special|4:content.special|1:content.special"
        );
      ] );
    ( "links",
      [
        (text "\"Label\":https://x.test/a rest", "24:link|5:-");
        ( text "\"L\"[en]:url \"unknown\" \"\":x \"x\": spaced",
          "1:-|1:-|1:-|1:-|8:-|1:-|7:-|1:-|1:-|1:-|1:-|3:-|1:-|1:-|1:-|8:-" );
        (text "\"label\":a😀\u{a0}rest", "11:link|5:-");
        (text "[ref]https://x", "14:link");
        (text "[some id]https://x", "1:-|17:-");
        (text "[x]local trailing", "1:-|16:-");
        (text "[12]a", "5:link");
        (text "p. [ref]some", "1:-|0:-|1:-|1:-|1:-|8:-");
        ( text "!picture.png(title)!:https://site more",
          "1:atom|0:atom|0:atom|11:atom|1:atom|6:atom|14:atom|5:-" );
        ( text "!picture!:url !p!. ![en]alt! !p!:\turl",
          "1:atom|0:atom|0:atom|7:atom|5:atom|1:-|1:atom|0:atom|0:atom|1:atom|1:atom|2:-|1:atom|4:propertyName|0:atom|3:atom|1:atom|1:-|1:atom|0:atom|0:atom|1:atom|1:atom|5:-"
        );
        ( text "!x(\u{2028}a)!:y !j()! !t(a)!",
          "1:atom|0:atom|0:atom|1:atom|1:atom|3:atom|3:atom|1:-|1:atom|0:atom|0:atom|1:atom|1:atom|1:atom|1:atom|1:-|1:atom|0:atom|0:atom|1:atom|1:atom|2:atom|1:atom"
        );
        (text "!:unexpected notextile", "12:-|10:-");
        ( text "!(a! !b)c! !z((ok)!",
          "1:atom|7:propertyName|0:atom|1:atom|1:atom|1:-|1:atom|0:atom|0:atom|1:atom|1:atom|1:atom|3:atom|1:atom"
        );
        ( text "!p(foo bar)!:url [C]",
          "1:atom|0:atom|0:atom|1:atom|1:atom|8:atom|5:atom|1:-|1:-|2:-" );
      ] );
    ( "html",
      [
        (text "<b>hello</b>", "12:comment");
        (text " <b a>hello</b><b>x</b>", "23:comment");
        (text "<b>a</b><i>b</i>", "1:-|3:-|1:-|3:-|1:-|3:-|1:-|3:-");
        (text "<b>a</b><i>b</b>", "16:comment");
        (text " <b>a</b><i>b</i> tail", "1:-|1:-|3:-|1:-|3:-|1:-|3:-|1:-|8:-");
        (text "x <em attr=x>hello</em> tail", "2:-|21:comment|5:-");
        (text "x <b>hello</b> tail", "2:-|1:-|7:-|1:-|8:-");
        (text "x <b a>hello</i> tail", "2:-|1:-|9:-|1:-|8:-");
        (text "x <bb>hello</b> tail", "2:-|13:comment|5:-");
        ( text "x <em attr>hi</em> x <a>Hi</a>",
          "2:-|16:comment|3:-|1:-|4:-|1:-|3:-" );
        (text "</b> <i>", "8:comment");
        (text "<b></b>", "7:comment");
        (text "<b>", "3:comment");
        ( text "x (r) (tm) (c) (R) (tmx) ((c)",
          "2:-|3:character|1:-|4:character|1:-|3:character|1:-|1:-|3:-|1:-|5:-|1:-|3:character"
        );
        (text "x <é x>foo</é>", "2:-|1:-|7:-|1:-|3:-");
        (text " <b>ok</b>\u{2028}", "1:-|1:-|4:-|1:-|4:-");
        (text " x <b bar>😀</b>", "3:-|13:comment");
        ( units
            [|
              0x78;
              0x20;
              0x3c;
              0x62;
              0x20;
              0x61;
              0x74;
              0x74;
              0x72;
              0x3e;
              0xd800;
              0x3c;
              0x2f;
              0x62;
              0x3e;
            |],
          "2:-|13:comment" );
      ] );
    ( "continuation",
      [
        ( text "h2. *one* _oops *two*",
          "2:heading heading-2|0:heading heading-2|1:heading \
           heading-2|1:heading heading-2|1:heading strong heading-2|0:heading \
           strong heading-2|0:heading strong heading-2|3:heading strong \
           heading-2|1:heading strong heading-2|1:heading heading-2|1:heading \
           heading-2|5:heading heading-2|1:heading strong heading-2|0:heading \
           strong heading-2|0:heading strong heading-2|3:heading strong \
           heading-2|1:heading strong heading-2" );
        (text "next", "4:heading heading-2");
        ( text "h3.. *aa*",
          "2:heading heading-3|0:heading heading-3|2:heading \
           heading-3|1:heading heading-3|1:heading strong heading-3|0:heading \
           strong heading-3|0:heading strong heading-3|2:heading strong \
           heading-3|1:heading strong heading-3" );
        (text "", "");
        ( text "next *with*",
          "5:heading heading-undefined|1:heading strong \
           heading-undefined|0:heading strong heading-undefined|0:heading \
           strong heading-undefined|4:heading strong \
           heading-undefined|1:heading strong heading-undefined" );
        ( text "bq. *one* text",
          "2:bracket|0:bracket|1:bracket|1:bracket|1:bracket strong|0:bracket \
           strong|0:bracket strong|3:bracket strong|1:bracket strong|5:bracket"
        );
        (text "next", "4:bracket");
        (text "", "");
        (text "cleared", "7:-");
        ( text "|_.heading|",
          "3:variableName.special operator|0:variableName.special \
           operator|7:variableName.special operator|0:variableName.special \
           operator|1:variableName.special operator" );
        (text "normal text", "11:variableName.special");
        (text "", "");
        (text "reset", "5:-");
        (text "- span:=", "8:list");
        (text "", "");
        (text "done=:", "4:list|1:list|1:list");
        (text "", "");
        (text "plain", "5:-");
        ( text "h4. *a..a*",
          "2:heading heading-4|0:heading heading-4|1:heading \
           heading-4|1:heading heading-4|1:heading strong heading-4|0:heading \
           strong heading-4|0:heading strong heading-4|4:heading strong \
           heading-4|1:heading strong heading-4" );
        (text "", "");
        (text "still heading with missing level", "32:-");
      ] );
  ]

let trace state line =
  if Mode.Text.length line = 0 then (
    parser.blank_line state 4;
    "")
  else
    let stream = Mode.Stream.create ~tab_size:4 ~indent_unit:2 line in
    let rec run stalled acc =
      if Mode.Stream.eol stream then String.concat "|" (List.rev acc)
      else if stalled = 10 then failwith "Textile made no progress"
      else
        let start = Mode.Stream.pos stream in
        Mode.Stream.set_start stream start;
        let style = parser.token stream state in
        let width = Mode.Stream.pos stream - start in
        let item =
          Printf.sprintf "%d:%s" width (Option.value style ~default:"-")
        in
        run (if width = 0 then stalled + 1 else 0) (item :: acc)
    in
    run 0 []

let check label expected actual =
  if actual <> expected then
    failwith (Printf.sprintf "%s: expected %S, got %S" label expected actual)

let check_callbacks () =
  let state = parser.start_state 2 in
  if
    parser.name <> "textile" || (not parser.merge_tokens)
    || Option.is_some parser.language_data
    || Option.is_some (parser.indent state (text "h2. title") ~unit_width:4)
  then failwith "Unexpected Textile parser defaults";
  ignore (trace state (text "h2.. [12]"));
  let reset_copy = parser.copy_state state in
  parser.blank_line reset_copy 4;
  check "blank on the copy" "4:heading heading-undefined"
    (trace reset_copy (text "base"));
  check "original after copy's blank" "4:heading qualifier heading-2"
    (trace state (text "base"));
  check "independent start state" "4:-"
    (trace (parser.start_state 8) (text "base"));
  let state = parser.start_state 2 in
  let stream =
    Mode.Stream.create ~tab_size:4 ~indent_unit:2 (text "**start** after")
  in
  if parser.token stream state <> Some "strong" || Mode.Stream.pos stream <> 2
  then failwith "Expected an opening bold modifier";
  let copy = parser.copy_state state in
  for _ = 1 to 5 do
    Mode.Stream.set_start stream (Mode.Stream.pos stream);
    ignore (parser.token stream state)
  done;
  if not (Mode.Stream.eol stream) then failwith "Expected original line to end";
  check "original after closing bold"
    "6:-|1:strong|0:strong|0:strong|6:strong|1:strong"
    (trace state (text "still *strong*"));
  check "copy retains bold"
    "6:strong|1:strong strong|0:strong strong|0:strong strong|6:strong \
     strong|1:strong strong"
    (trace copy (text "still *strong*"));
  List.iter
    (fun (style, line) ->
      let stream = Mode.Stream.create ~tab_size:4 ~indent_unit:2 (text line) in
      let state = parser.start_state 2 in
      for _ = 1 to 2 do
        if
          parser.token stream state <> Some style
          || not (Mode.Stream.eol stream)
        then failwith ("Expected a whole-line " ^ style)
      done)
    [ ("link", "[ref]https://x"); ("comment", "<b>html</b>") ]

let () =
  List.iter
    (fun (label, lines) ->
      let state = parser.start_state 2 in
      List.iteri
        (fun i (line, expected) ->
          check
            (Printf.sprintf "%s line %d" label (i + 1))
            expected (trace state line))
        lines)
    scenarios;
  check_callbacks ()
