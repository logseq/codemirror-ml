(* Ported from @codemirror/legacy-modes mode/gherkin at
   cee55a6909d5497a48960d19ed7d53ce8e5d59a7.
   Copyright (C) 2018-2021 by Marijn Haverbeke and others. See LICENSE. *)

module Stream = Mode.Stream
module Text = Mode.Text

module Keywords = struct
  (* Index the first code unit once. Test each candidate in upstream regexp
     alternative order, since a shorter prefix can win. *)
  let compile literals =
    let table = Hashtbl.create 32 in
    literals |> String.split_on_char '\n' |> String.concat ""
    |> String.split_on_char '|' |> List.rev
    |> List.iter (fun literal ->
        let word = Mode.text literal in
        let first = Text.get word 0 in
        let words = Option.value ~default:[] (Hashtbl.find_opt table first) in
        Hashtbl.replace table first (word :: words));
    table

  let rec prefix_matches line from word width index =
    index = width
    || Text.get word index = Text.get line (from + index)
       && prefix_matches line from word width (index + 1)

  let consume table stream line from length first =
    let rec choose = function
      | [] -> false
      | word :: remaining ->
          let width = Text.length word in
          if width <= length - from && prefix_matches line from word width 1
          then (
            Stream.set_pos stream (from + width);
            true)
          else choose remaining
    in
    match Hashtbl.find_opt table first with
    | None -> false
    | Some words -> choose words

  (* Localized alternatives from the pinned upstream source. *)
  let feature =
    compile
      {|
機能:|功能:|フィーチャ:|기능:|โครงหลัก:|ความสามารถ:|ความต้องการทางธุรกิจ:|ಹೆಚ್ಚಳ:|గుణము:|
ਮੁਹਾਂਦਰਾ:|ਨਕਸ਼ ਨੁਹਾਰ:|ਖਾਸੀਅਤ:|रूप लेख:|وِیژگی:|خاصية:|תכונה:|Функціонал:|
Функция:|Функционалност:|Функционал:|Үзенчәлеклелек:|Свойство:|Особина:|
Мөмкинлек:|Могућност:|Λειτουργία:|Δυνατότητα:|Właściwość:|Vlastnosť:|Trajto:|
Tính năng:|Savybė:|Pretty much:|Požiadavka:|Požadavek:|Potrzeba biznesowa:|
Özellik:|Osobina:|Ominaisuus:|Omadus:|OH HAI:|Mogućnost:|Mogucnost:|Jellemző:|
Hwæt:|Hwaet:|Funzionalità:|Funktionalitéit:|Funktionalität:|Funkcja:|
Funkcionalnost:|Funkcionalitāte:|Funkcia:|Fungsi:|Functionaliteit:|
Funcționalitate:|Funcţionalitate:|Functionalitate:|Funcionalitat:|
Funcionalidade:|Fonctionnalité:|Fitur:|Fīča:|Feature:|Eiginleiki:|Egenskap:|
Egenskab:|Característica:|Caracteristica:|Business Need:|Aspekt:|Arwedd:|
Ahoy matey!:|Ability:|}

  let background =
    compile
      {|
背景:|배경:|แนวคิด:|ಹಿನ್ನೆಲೆ:|నేపథ్యం:|ਪਿਛੋਕੜ:|पृष्ठभूमि:|زمینه:|الخلفية:|רקע:|
Тарих:|Предыстория:|Предистория:|Позадина:|Передумова:|Основа:|Контекст:|Кереш:|
Υπόβαθρο:|Założenia:|Yo-ho-ho:|Tausta:|Taust:|Situācija:|Rerefons:|Pozadina:|
Pozadie:|Pozadí:|Osnova:|Latar Belakang:|Kontext:|Konteksts:|Kontekstas:|
Kontekst:|Háttér:|Hannergrond:|Grundlage:|Geçmiş:|Fundo:|Fono:|First off:|
Dis is what went down:|Dasar:|Contexto:|Contexte:|Context:|Contesto:|
Cenário de Fundo:|Cenario de Fundo:|Cefndir:|Bối cảnh:|Bakgrunnur:|Bakgrunn:|
Bakgrund:|Baggrund:|Background:|B4:|Antecedents:|Antecedentes:|Ær:|Aer:|
Achtergrond:|}

  let outline =
    compile
      {|
場景大綱:|场景大纲:|劇本大綱:|剧本大纲:|テンプレ:|シナリオテンプレート:|シナリオテンプレ:|シナリオアウトライン:|시나리오 개요:|
สรุปเหตุการณ์:|โครงสร้างของเหตุการณ์:|ವಿವರಣೆ:|కథనం:|ਪਟਕਥਾ ਰੂਪ ਰੇਖਾ:|
ਪਟਕਥਾ ਢਾਂਚਾ:|परिदृश्य रूपरेखा:|سيناريو مخطط:|الگوی سناریو:|תבנית תרחיש:|
Сценарийның төзелеше:|Сценарий структураси:|Структура сценарію:|
Структура сценария:|Структура сценарија:|Скица:|Рамка на сценарий:|Концепт:|
Περιγραφή Σεναρίου:|Wharrimean is:|Template Situai:|Template Senario:|
Template Keadaan:|Tapausaihio:|Szenariogrundriss:|Szablon scenariusza:|
Swa hwær swa:|Swa hwaer swa:|Struktura scenarija:|Structură scenariu:|
Structura scenariu:|Skica:|Skenario konsep:|Shiver me timbers:|Senaryo taslağı:|
Schema dello scenario:|Scenariomall:|Scenariomal:|Scenario Template:|
Scenario Outline:|Scenario Amlinellol:|Scenārijs pēc parauga:|
Scenarijaus šablonas:|Reckon it's like:|Raamstsenaarium:|Plang vum Szenario:|
Plan du Scénario:|Plan du scénario:|Osnova scénáře:|Osnova Scenára:|
Náčrt Scenáru:|Náčrt Scénáře:|Náčrt Scenára:|MISHUN SRSLY:|
Menggariskan Senario:|Lýsing Dæma:|Lýsing Atburðarásar:|Konturo de la scenaro:|
Koncept:|Khung tình huống:|Khung kịch bản:|Forgatókönyv vázlat:|
Esquema do Cenário:|Esquema do Cenario:|Esquema del escenario:|
Esquema de l'escenari:|Esbozo do escenario:|Delineação do Cenário:|
Delineacao do Cenario:|All y'all:|Abstrakt Scenario:|Abstract Scenario:|}

  let examples =
    compile
      {|
例子:|例:|サンプル:|예:|ชุดของเหตุการณ์:|ชุดของตัวอย่าง:|ಉದಾಹರಣೆಗಳು:|ఉదాహరణలు:|
ਉਦਾਹਰਨਾਂ:|उदाहरण:|نمونه ها:|امثلة:|דוגמאות:|Үрнәкләр:|Сценарији:|Примеры:|
Примери:|Приклади:|Мисоллар:|Мисаллар:|Σενάρια:|Παραδείγματα:|You'll wanna:|
Voorbeelden:|Variantai:|Tapaukset:|Se þe:|Se the:|Se ðe:|Scenarios:|Scenariji:|
Scenarijai:|Przykłady:|Primjeri:|Primeri:|Příklady:|Príklady:|Piemēri:|Példák:|
Pavyzdžiai:|Paraugs:|Örnekler:|Juhtumid:|Exemplos:|Exemples:|Exemple:|Exempel:|
EXAMPLZ:|Examples:|Esempi:|Enghreifftiau:|Ekzemploj:|Eksempler:|Ejemplos:|
Dữ liệu:|Dead men tell no tales:|Dæmi:|Contoh:|Cenários:|Cenarios:|Beispiller:|
Beispiele:|Atburðarásir:|}

  let scenario =
    compile
      {|
場景:|场景:|劇本:|剧本:|シナリオ:|시나리오:|เหตุการณ์:|ಕಥಾಸಾರಾಂಶ:|సన్నివేశం:|ਪਟਕਥਾ:|परिदृश्य:|
سيناريو:|سناریو:|תרחיש:|Сценарій:|Сценарио:|Сценарий:|Пример:|Σενάριο:|
Tình huống:|The thing of it is:|Tapaus:|Szenario:|Swa:|Stsenaarium:|Skenario:|
Situai:|Senaryo:|Senario:|Scenaro:|Scenariusz:|Scenariu:|Scénario:|Scenario:|
Scenarijus:|Scenārijs:|Scenarij:|Scenarie:|Scénář:|Scenár:|Primer:|MISHUN:|
Kịch bản:|Keadaan:|Heave to:|Forgatókönyv:|Escenario:|Escenari:|Cenário:|
Cenario:|Awww, look mate:|Atburðarás:|}

  let step =
    compile
      {|
那麼|那么|而且|當|当|并且|同時|同时|前提|假设|假設|假定|假如|但是|但し|並且|もし|ならば|ただし|しかし|かつ|하지만|조건|먼저|만일|만약|
단|그리고|그러면|และ |เมื่อ |แต่ |ดังนั้น |กำหนดให้ |ಸ್ಥಿತಿಯನ್ನು |ಮತ್ತು |ನೀಡಿದ |ನಂತರ |
ಆದರೆ |మరియు |చెప్పబడినది |కాని |ఈ పరిస్థితిలో |అప్పుడు |ਪਰ |ਤਦ |ਜੇਕਰ |ਜਿਵੇਂ ਕਿ |
ਜਦੋਂ |ਅਤੇ |यदि |परन्तु |पर |तब |तदा |तथा |जब |चूंकि |किन्तु |कदा |और |अगर |و |
هنگامی |متى |لكن |عندما |ثم |بفرض |با فرض |اما |اذاً |آنگاه |כאשר |וגם |בהינתן |
אזי |אז |אבל |Якщо |Һәм |Унда |Тоді |Тогда |То |Также |Та |Пусть |
Припустимо, що |Припустимо |Онда |Но |Нехай |Нәтиҗәдә |Лекин |Ләкин |Коли |
Когда |Когато |Када |Кад |К тому же |І |И |Задато |Задати |Задате |Если |
Допустим |Дано |Дадено |Вә |Ва |Бирок |Әмма |Әйтик |Әгәр |Аммо |Али |Але |Агар |
А також |А |Τότε |Όταν |Και |Δεδομένου |Αλλά |Þurh |Þegar |Þa þe |Þá |Þa |
Zatati |Zakładając |Zadato |Zadate |Zadano |Zadani |Zadan |Za předpokladu |
Za predpokladu |Youse know when youse got |Youse know like when |Yna |Yeah nah |
Y'know |Y |Wun |Wtedy |When y'all |When |Wenn |WEN |wann |Ve |Và |Und |Un |
ugeholl |Too right |Thurh |Thì |Then y'all |Then |Tha the |Tha |Tetapi |Tapi |
Tak |Tada |Tad |Stel |Soit |Siis |Și |Şi |Si |Sed |Se |Så |Quando |Quand |Quan |
Pryd |Potom |Pokud |Pokiaľ |Però |Pero |Pak |Oraz |Onda |Ond |Oletetaan |Og |
Och |O zaman |Niin |Nhưng |När |Når |Mutta |Men |Mas |Maka |Majd |Mając |Mais |
Maar |mä |Ma |Lorsque |Lorsqu'|Logo |Let go and haul |Kun |Kuid |Kui |Kiedy |
Khi |Ketika |Kemudian |Keď |Když |Kaj |Kai |Kada |Kad |Jeżeli |Jeśli |Ja |
It's just unbelievable |Ir |I CAN HAZ |I |Ha |Givun |Givet |Given y'all |Given |
Gitt |Gegeven |Gegeben seien |Gegeben sei |Gdy |Gangway! |Fakat |Étant donnés |
Etant donnés |Étant données |Etant données |Étant donnée |Etant donnée |
Étant donné |Etant donné |Et |És |Entonces |Entón |Então |Entao |En |Eğer ki |
Ef |Eeldades |E |Ðurh |Duota |Dun |Donitaĵo |Donat |Donada |Do |Diyelim ki |
Diberi |Dengan |Den youse gotta |DEN |De |Dato |Dați fiind |Daţi fiind |
Dati fiind |Dati |Date fiind |Date |Data |Dat fiind |Dar |Dann |dann |Dan |
Dados |Dado |Dadas |Dada |Ða ðe |Ða |Cuando |Cho |Cando |Când |Cand |Cal |
But y'all |But at the end of the day I reckon |BUT |But |Buh |Blimey! |Biết |
Bet |Bagi |Aye |awer |Avast! |Atunci |Atesa |Atès |Apabila |Anrhegedig a |
Angenommen |And y'all |And |AN |An |an |Amikor |Amennyiben |Ama |Als |Alors |
Allora |Ali |Aleshores |Ale |Akkor |Ak |Adott |Ac |Aber |A zároveň |A tiež |
A taktiež |A také |A |a |7 |* |}
end

type section = Before_feature | Feature | Steps
type table_line = Header | Body
type argument = Unavailable | Ready | Doc_string | Table of table_line

type state = {
  mutable section : section;
  mutable allow_background : bool;
  mutable allow_placeholders : bool;
  mutable argument : argument;
  mutable in_keyword_line : bool;
}

let start_state _ =
  {
    section = Before_feature;
    allow_background = false;
    allow_placeholders = false;
    argument = Unavailable;
    in_keyword_line = false;
  }

let copy_state state = { state with section = state.section }
let quote = Char.code '"'
let pipe = Char.code '|'

let rec scan line length stop index =
  if index = length || stop (Text.get line index) then index
  else scan line length stop (index + 1)

let line_terminator = function
  | 0x000a | 0x000d | 0x2028 | 0x2029 -> true
  | _ -> false

let fallback_boundary = function
  | 0x40 | 0x22 | 0x3c | 0x23 -> true
  | _ -> false

let is_pipe unit = unit = pipe
let is_quote unit = unit = quote
let is_angle_close unit = unit = Char.code '>'
let is_not_whitespace unit = not (Stream.is_whitespace_code_unit unit)

let consume_delimited stream line from length close =
  let last = scan line length close (from + 1) in
  Stream.set_pos stream (if last < length then last + 1 else last)

let triple_quote line from length first =
  first = quote
  && from + 2 < length
  && Text.get line (from + 1) = quote
  && Text.get line (from + 2) = quote

let ordinary_token stream state line from length first =
  let keyword_line = state.in_keyword_line in
  let consume words = Keywords.consume words stream line from length first in
  if first = Char.code '#' then (
    Stream.set_pos stream (scan line length line_terminator (from + 1));
    Some "comment")
  else if
    (not keyword_line)
    && first = Char.code '@'
    && from + 1 < length
    && is_not_whitespace (Text.get line (from + 1))
  then (
    Stream.set_pos stream
      (scan line length Stream.is_whitespace_code_unit (from + 2));
    Some "tag")
  else if (not keyword_line) && consume Keywords.feature then (
    state.section <- Feature;
    state.allow_background <- true;
    state.allow_placeholders <- false;
    state.argument <- Unavailable;
    state.in_keyword_line <- true;
    Some "keyword")
  else if
    (not keyword_line) && state.allow_background && consume Keywords.background
  then (
    state.section <- Steps;
    state.allow_background <- false;
    state.allow_placeholders <- false;
    state.argument <- Unavailable;
    state.in_keyword_line <- true;
    Some "keyword")
  else if
    (not keyword_line)
    && state.section <> Before_feature
    && consume Keywords.outline
  then (
    state.section <- Steps;
    state.allow_placeholders <- true;
    state.argument <- Unavailable;
    state.in_keyword_line <- true;
    Some "keyword")
  else if state.section <> Before_feature && consume Keywords.examples then (
    (* Examples also matches inside a keyword line and preserves its flag. *)
    state.section <- Steps;
    state.allow_background <- false;
    state.allow_placeholders <- false;
    state.argument <- Ready;
    Some "keyword")
  else if
    (not keyword_line)
    && state.section <> Before_feature
    && consume Keywords.scenario
  then (
    state.section <- Steps;
    state.allow_background <- false;
    state.allow_placeholders <- false;
    state.argument <- Unavailable;
    state.in_keyword_line <- true;
    Some "keyword")
  else if (not keyword_line) && state.section = Steps && consume Keywords.step
  then (
    state.allow_placeholders <- true;
    state.argument <- Ready;
    state.in_keyword_line <- true;
    Some "keyword")
  else if first = quote then (
    consume_delimited stream line from length is_quote;
    Some "string")
  else if state.allow_placeholders && first = Char.code '<' then (
    consume_delimited stream line from length is_angle_close;
    Some "variable")
  else (
    if from < length then
      Stream.set_pos stream (scan line length fallback_boundary (from + 1));
    None)

let token stream state =
  let starts_line = Stream.sol stream in
  ignore (Stream.eat_space stream);
  let line = Stream.string stream in
  let length = Text.length line in
  let from = Stream.pos stream in
  let first = if from < length then Text.get line from else -1 in
  if starts_line then (
    state.in_keyword_line <- false;
    match state.argument with
    | Table _ ->
        state.argument <- (if first = pipe then Table Body else Unavailable)
    | _ -> ());
  match state.argument with
  | Doc_string ->
      if triple_quote line from length first then (
        Stream.set_pos stream (from + 3);
        state.argument <- Unavailable)
      else Stream.set_pos stream (scan line length line_terminator from);
      Some "string"
  | Table _ when first = pipe ->
      Stream.set_pos stream (scan line length is_not_whitespace (from + 1));
      Some "bracket"
  | Table row ->
      Stream.set_pos stream (scan line length is_pipe from);
      if row = Header then Some "header" else Some "string"
  | Ready when triple_quote line from length first ->
      Stream.set_pos stream (from + 3);
      state.argument <- Doc_string;
      Some "string"
  | Ready when first = pipe ->
      Stream.set_pos stream (from + 1);
      state.argument <- Table Header;
      Some "bracket"
  | Ready | Unavailable -> ordinary_token stream state line from length first

let gherkin = Mode.Parser.create ~name:"gherkin" ~start_state ~copy_state token
