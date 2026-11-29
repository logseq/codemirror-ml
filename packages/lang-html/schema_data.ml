(* Data from CodeMirror lang-html src/complete.ts at de1fbd825c6f5b2a3d4c7a6bceba328b8e4ad036.
   Copyright (C) 2018-2021 by Marijn Haverbeke and others. MIT. *)

type tag = {
  attrs : (string * string list option) list;
  children : string list option;
}

let tag ?(attrs = []) ?children () = { attrs; children }
let s = tag ()
let targets = [ "_blank"; "_self"; "_top"; "_parent" ]
let charsets = [ "ascii"; "utf-8"; "utf-16"; "latin1"; "latin1" ]
let methods = [ "get"; "post"; "put"; "delete" ]

let encodings =
  [ "application/x-www-form-urlencoded"; "multipart/form-data"; "text/plain" ]

let bool_values = [ "true"; "false" ]

let tags =
  [
    ( "a",
      tag
        ~attrs:
          [
            ("href", None);
            ("ping", None);
            ("type", None);
            ("media", None);
            ("target", Some targets);
            ("hreflang", None);
          ]
        () );
    ("abbr", s);
    ("address", s);
    ( "area",
      tag
        ~attrs:
          [
            ("alt", None);
            ("coords", None);
            ("href", None);
            ("target", None);
            ("ping", None);
            ("media", None);
            ("hreflang", None);
            ("type", None);
            ("shape", Some [ "default"; "rect"; "circle"; "poly" ]);
          ]
        () );
    ("article", s);
    ("aside", s);
    ( "audio",
      tag
        ~attrs:
          [
            ("src", None);
            ("mediagroup", None);
            ("crossorigin", Some [ "anonymous"; "use-credentials" ]);
            ("preload", Some [ "none"; "metadata"; "auto" ]);
            ("autoplay", Some [ "autoplay" ]);
            ("loop", Some [ "loop" ]);
            ("controls", Some [ "controls" ]);
          ]
        () );
    ("b", s);
    ("base", tag ~attrs:[ ("href", None); ("target", Some targets) ] ());
    ("bdi", s);
    ("bdo", s);
    ("blockquote", tag ~attrs:[ ("cite", None) ] ());
    ("body", s);
    ("br", s);
    ( "button",
      tag
        ~attrs:
          [
            ("form", None);
            ("formaction", None);
            ("name", None);
            ("value", None);
            ("autofocus", Some [ "autofocus" ]);
            ("disabled", Some [ "autofocus" ]);
            ("formenctype", Some encodings);
            ("formmethod", Some methods);
            ("formnovalidate", Some [ "novalidate" ]);
            ("formtarget", Some targets);
            ("type", Some [ "submit"; "reset"; "button" ]);
          ]
        () );
    ("canvas", tag ~attrs:[ ("width", None); ("height", None) ] ());
    ("caption", s);
    ("center", s);
    ("cite", s);
    ("code", s);
    ("col", tag ~attrs:[ ("span", None) ] ());
    ("colgroup", tag ~attrs:[ ("span", None) ] ());
    ( "command",
      tag
        ~attrs:
          [
            ("type", Some [ "command"; "checkbox"; "radio" ]);
            ("label", None);
            ("icon", None);
            ("radiogroup", None);
            ("command", None);
            ("title", None);
            ("disabled", Some [ "disabled" ]);
            ("checked", Some [ "checked" ]);
          ]
        () );
    ("data", tag ~attrs:[ ("value", None) ] ());
    ( "datagrid",
      tag
        ~attrs:
          [
            ("disabled", Some [ "disabled" ]); ("multiple", Some [ "multiple" ]);
          ]
        () );
    ("datalist", tag ~attrs:[ ("data", None) ] ());
    ("dd", s);
    ("del", tag ~attrs:[ ("cite", None); ("datetime", None) ] ());
    ("details", tag ~attrs:[ ("open", Some [ "open" ]) ] ());
    ("dfn", s);
    ("div", s);
    ("dl", s);
    ("dt", s);
    ("em", s);
    ( "embed",
      tag
        ~attrs:
          [ ("src", None); ("type", None); ("width", None); ("height", None) ]
        () );
    ("eventsource", tag ~attrs:[ ("src", None) ] ());
    ( "fieldset",
      tag
        ~attrs:
          [ ("disabled", Some [ "disabled" ]); ("form", None); ("name", None) ]
        () );
    ("figcaption", s);
    ("figure", s);
    ("footer", s);
    ( "form",
      tag
        ~attrs:
          [
            ("action", None);
            ("name", None);
            ("accept-charset", Some charsets);
            ("autocomplete", Some [ "on"; "off" ]);
            ("enctype", Some encodings);
            ("method", Some methods);
            ("novalidate", Some [ "novalidate" ]);
            ("target", Some targets);
          ]
        () );
    ("h1", s);
    ("h2", s);
    ("h3", s);
    ("h4", s);
    ("h5", s);
    ("h6", s);
    ( "head",
      tag
        ~children:
          [
            "title";
            "base";
            "link";
            "style";
            "meta";
            "script";
            "noscript";
            "command";
          ]
        () );
    ("header", s);
    ("hgroup", s);
    ("hr", s);
    ("html", tag ~attrs:[ ("manifest", None) ] ());
    ("i", s);
    ( "iframe",
      tag
        ~attrs:
          [
            ("src", None);
            ("srcdoc", None);
            ("name", None);
            ("width", None);
            ("height", None);
            ( "sandbox",
              Some
                [
                  "allow-top-navigation";
                  "allow-same-origin";
                  "allow-forms";
                  "allow-scripts";
                ] );
            ("seamless", Some [ "seamless" ]);
          ]
        () );
    ( "img",
      tag
        ~attrs:
          [
            ("alt", None);
            ("src", None);
            ("ismap", None);
            ("usemap", None);
            ("width", None);
            ("height", None);
            ("crossorigin", Some [ "anonymous"; "use-credentials" ]);
          ]
        () );
    ( "input",
      tag
        ~attrs:
          [
            ("alt", None);
            ("dirname", None);
            ("form", None);
            ("formaction", None);
            ("height", None);
            ("list", None);
            ("max", None);
            ("maxlength", None);
            ("min", None);
            ("name", None);
            ("pattern", None);
            ("placeholder", None);
            ("size", None);
            ("src", None);
            ("step", None);
            ("value", None);
            ("width", None);
            ("accept", Some [ "audio/*"; "video/*"; "image/*" ]);
            ("autocomplete", Some [ "on"; "off" ]);
            ("autofocus", Some [ "autofocus" ]);
            ("checked", Some [ "checked" ]);
            ("disabled", Some [ "disabled" ]);
            ("formenctype", Some encodings);
            ("formmethod", Some methods);
            ("formnovalidate", Some [ "novalidate" ]);
            ("formtarget", Some targets);
            ("multiple", Some [ "multiple" ]);
            ("readonly", Some [ "readonly" ]);
            ("required", Some [ "required" ]);
            ( "type",
              Some
                [
                  "hidden";
                  "text";
                  "search";
                  "tel";
                  "url";
                  "email";
                  "password";
                  "datetime";
                  "date";
                  "month";
                  "week";
                  "time";
                  "datetime-local";
                  "number";
                  "range";
                  "color";
                  "checkbox";
                  "radio";
                  "file";
                  "submit";
                  "image";
                  "reset";
                  "button";
                ] );
          ]
        () );
    ("ins", tag ~attrs:[ ("cite", None); ("datetime", None) ] ());
    ("kbd", s);
    ( "keygen",
      tag
        ~attrs:
          [
            ("challenge", None);
            ("form", None);
            ("name", None);
            ("autofocus", Some [ "autofocus" ]);
            ("disabled", Some [ "disabled" ]);
            ("keytype", Some [ "RSA" ]);
          ]
        () );
    ("label", tag ~attrs:[ ("for", None); ("form", None) ] ());
    ("legend", s);
    ("li", tag ~attrs:[ ("value", None) ] ());
    ( "link",
      tag
        ~attrs:
          [
            ("href", None);
            ("type", None);
            ("hreflang", None);
            ("media", None);
            ( "sizes",
              Some [ "all"; "16x16"; "16x16 32x32"; "16x16 32x32 64x64" ] );
          ]
        () );
    ("map", tag ~attrs:[ ("name", None) ] ());
    ("mark", s);
    ( "menu",
      tag
        ~attrs:
          [ ("label", None); ("type", Some [ "list"; "context"; "toolbar" ]) ]
        () );
    ( "meta",
      tag
        ~attrs:
          [
            ("content", None);
            ("charset", Some charsets);
            ( "name",
              Some
                [
                  "viewport";
                  "application-name";
                  "author";
                  "description";
                  "generator";
                  "keywords";
                ] );
            ( "http-equiv",
              Some
                [
                  "content-language"; "content-type"; "default-style"; "refresh";
                ] );
          ]
        () );
    ( "meter",
      tag
        ~attrs:
          [
            ("value", None);
            ("min", None);
            ("low", None);
            ("high", None);
            ("max", None);
            ("optimum", None);
          ]
        () );
    ("nav", s);
    ("noscript", s);
    ( "object",
      tag
        ~attrs:
          [
            ("data", None);
            ("type", None);
            ("name", None);
            ("usemap", None);
            ("form", None);
            ("width", None);
            ("height", None);
            ("typemustmatch", Some [ "typemustmatch" ]);
          ]
        () );
    ( "ol",
      tag
        ~attrs:
          [
            ("reversed", Some [ "reversed" ]);
            ("start", None);
            ("type", Some [ "1"; "a"; "A"; "i"; "I" ]);
          ]
        ~children:[ "li"; "script"; "template"; "ul"; "ol" ]
        () );
    ( "optgroup",
      tag ~attrs:[ ("disabled", Some [ "disabled" ]); ("label", None) ] () );
    ( "option",
      tag
        ~attrs:
          [
            ("disabled", Some [ "disabled" ]);
            ("label", None);
            ("selected", Some [ "selected" ]);
            ("value", None);
          ]
        () );
    ("output", tag ~attrs:[ ("for", None); ("form", None); ("name", None) ] ());
    ("p", s);
    ("param", tag ~attrs:[ ("name", None); ("value", None) ] ());
    ("pre", s);
    ("progress", tag ~attrs:[ ("value", None); ("max", None) ] ());
    ("q", tag ~attrs:[ ("cite", None) ] ());
    ("rp", s);
    ("rt", s);
    ("ruby", s);
    ("samp", s);
    ( "script",
      tag
        ~attrs:
          [
            ("type", Some [ "text/javascript" ]);
            ("src", None);
            ("async", Some [ "async" ]);
            ("defer", Some [ "defer" ]);
            ("charset", Some charsets);
          ]
        () );
    ("section", s);
    ( "select",
      tag
        ~attrs:
          [
            ("form", None);
            ("name", None);
            ("size", None);
            ("autofocus", Some [ "autofocus" ]);
            ("disabled", Some [ "disabled" ]);
            ("multiple", Some [ "multiple" ]);
          ]
        () );
    ("slot", tag ~attrs:[ ("name", None) ] ());
    ("small", s);
    ("source", tag ~attrs:[ ("src", None); ("type", None); ("media", None) ] ());
    ("span", s);
    ("strong", s);
    ( "style",
      tag
        ~attrs:
          [ ("type", Some [ "text/css" ]); ("media", None); ("scoped", None) ]
        () );
    ("sub", s);
    ("summary", s);
    ("sup", s);
    ("table", s);
    ("tbody", s);
    ( "td",
      tag ~attrs:[ ("colspan", None); ("rowspan", None); ("headers", None) ] ()
    );
    ("template", s);
    ( "textarea",
      tag
        ~attrs:
          [
            ("dirname", None);
            ("form", None);
            ("maxlength", None);
            ("name", None);
            ("placeholder", None);
            ("rows", None);
            ("cols", None);
            ("autofocus", Some [ "autofocus" ]);
            ("disabled", Some [ "disabled" ]);
            ("readonly", Some [ "readonly" ]);
            ("required", Some [ "required" ]);
            ("wrap", Some [ "soft"; "hard" ]);
          ]
        () );
    ("tfoot", s);
    ( "th",
      tag
        ~attrs:
          [
            ("colspan", None);
            ("rowspan", None);
            ("headers", None);
            ("scope", Some [ "row"; "col"; "rowgroup"; "colgroup" ]);
          ]
        () );
    ("thead", s);
    ("time", tag ~attrs:[ ("datetime", None) ] ());
    ("title", s);
    ("tr", s);
    ( "track",
      tag
        ~attrs:
          [
            ("src", None);
            ("label", None);
            ("default", None);
            ( "kind",
              Some
                [
                  "subtitles";
                  "captions";
                  "descriptions";
                  "chapters";
                  "metadata";
                ] );
            ("srclang", None);
          ]
        () );
    ("ul", tag ~children:[ "li"; "script"; "template"; "ul"; "ol" ] ());
    ("var", s);
    ( "video",
      tag
        ~attrs:
          [
            ("src", None);
            ("poster", None);
            ("width", None);
            ("height", None);
            ("crossorigin", Some [ "anonymous"; "use-credentials" ]);
            ("preload", Some [ "auto"; "metadata"; "none" ]);
            ("autoplay", Some [ "autoplay" ]);
            ("mediagroup", Some [ "movie" ]);
            ("muted", Some [ "muted" ]);
            ("controls", Some [ "controls" ]);
          ]
        () );
    ("wbr", s);
  ]

let event_attributes =
  String.split_on_char ' '
    "beforeunload copy cut dragstart dragover dragleave dragenter dragend drag \
     paste focus blur change click load mousedown mouseenter mouseleave \
     mouseup keydown keyup resize scroll unload"
  |> List.map (fun name -> "on" ^ name)

let global_attrs =
  [
    ("accesskey", None);
    ("class", None);
    ("contenteditable", Some bool_values);
    ("contextmenu", None);
    ("dir", Some [ "ltr"; "rtl"; "auto" ]);
    ("draggable", Some [ "true"; "false"; "auto" ]);
    ("dropzone", Some [ "copy"; "move"; "link"; "string:"; "file:" ]);
    ("hidden", Some [ "hidden" ]);
    ("id", None);
    ("inert", Some [ "inert" ]);
    ("itemid", None);
    ("itemprop", None);
    ("itemref", None);
    ("itemscope", Some [ "itemscope" ]);
    ("itemtype", None);
    ( "lang",
      Some
        [
          "ar";
          "bn";
          "de";
          "en-GB";
          "en-US";
          "es";
          "fr";
          "hi";
          "id";
          "ja";
          "pa";
          "pt";
          "ru";
          "tr";
          "zh";
        ] );
    ("spellcheck", Some bool_values);
    ("autocorrect", Some bool_values);
    ("autocapitalize", Some bool_values);
    ("style", None);
    ("tabindex", None);
    ("title", None);
    ("translate", Some [ "yes"; "no" ]);
    ( "rel",
      Some
        [
          "stylesheet";
          "alternate";
          "author";
          "bookmark";
          "help";
          "license";
          "next";
          "nofollow";
          "noreferrer";
          "prefetch";
          "prev";
          "search";
          "tag";
        ] );
    ( "role",
      Some
        [
          "alert";
          "application";
          "article";
          "banner";
          "button";
          "cell";
          "checkbox";
          "complementary";
          "contentinfo";
          "dialog";
          "document";
          "feed";
          "figure";
          "form";
          "grid";
          "gridcell";
          "heading";
          "img";
          "list";
          "listbox";
          "listitem";
          "main";
          "navigation";
          "region";
          "row";
          "rowgroup";
          "search";
          "switch";
          "tab";
          "table";
          "tabpanel";
          "textbox";
          "timer";
        ] );
    ("aria-activedescendant", None);
    ("aria-atomic", Some bool_values);
    ("aria-autocomplete", Some [ "inline"; "list"; "both"; "none" ]);
    ("aria-busy", Some bool_values);
    ("aria-checked", Some [ "true"; "false"; "mixed"; "undefined" ]);
    ("aria-controls", None);
    ("aria-describedby", None);
    ("aria-disabled", Some bool_values);
    ("aria-dropeffect", None);
    ("aria-expanded", Some [ "true"; "false"; "undefined" ]);
    ("aria-flowto", None);
    ("aria-grabbed", Some [ "true"; "false"; "undefined" ]);
    ("aria-haspopup", Some bool_values);
    ("aria-hidden", Some bool_values);
    ("aria-invalid", Some [ "true"; "false"; "grammar"; "spelling" ]);
    ("aria-label", None);
    ("aria-labelledby", None);
    ("aria-level", None);
    ("aria-live", Some [ "off"; "polite"; "assertive" ]);
    ("aria-multiline", Some bool_values);
    ("aria-multiselectable", Some bool_values);
    ("aria-owns", None);
    ("aria-posinset", None);
    ("aria-pressed", Some [ "true"; "false"; "mixed"; "undefined" ]);
    ("aria-readonly", Some bool_values);
    ("aria-relevant", None);
    ("aria-required", Some bool_values);
    ("aria-selected", Some [ "true"; "false"; "undefined" ]);
    ("aria-setsize", None);
    ("aria-sort", Some [ "ascending"; "descending"; "none"; "other" ]);
    ("aria-valuemax", None);
    ("aria-valuemin", None);
    ("aria-valuenow", None);
    ("aria-valuetext", None);
  ]
  @ List.map (fun name -> (name, None)) event_attributes
