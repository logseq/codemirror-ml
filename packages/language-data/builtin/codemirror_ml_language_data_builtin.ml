module Data = Codemirror_ml_language_data

let sql_dialect : Data.sql_dialect -> _ =
  let open Codemirror_ml_lang_sql in
  function
  | Cassandra -> cassandra
  | Maria_sql -> maria_sql
  | Ms_sql -> mssql
  | My_sql -> mysql
  | Plsql -> plsql
  | Postgre_sql -> postgresql
  | Standard_sql -> standard_sql
  | Sqlite -> sqlite

let support : Data.request -> _ = function
  | Angular -> Codemirror_ml_lang_angular.angular ()
  | Cpp -> Codemirror_ml_lang_cpp.cpp ()
  | Css -> Codemirror_ml_lang_css.css ()
  | Go -> Codemirror_ml_lang_go.go ()
  | Html -> Codemirror_ml_lang_html.html ()
  | Java -> Codemirror_ml_lang_java.java ()
  | Javascript dialect ->
      let jsx = dialect = Jsx || dialect = Tsx in
      let typescript = dialect = Ts || dialect = Tsx in
      Codemirror_ml_lang_javascript.javascript ~jsx ~typescript ()
  | Jinja -> Codemirror_ml_lang_jinja.jinja ()
  | Json -> Codemirror_ml_lang_json.json ()
  | Less -> Codemirror_ml_lang_less.less ()
  | Liquid -> Codemirror_ml_lang_liquid.liquid ()
  | Php -> Codemirror_ml_lang_php.php ()
  | Python -> Codemirror_ml_lang_python.python ()
  | Rust -> Codemirror_ml_lang_rust.rust ()
  | Sass dialect ->
      Codemirror_ml_lang_sass.sass ~indented:(dialect = Indented) ()
  | Sql dialect -> Codemirror_ml_lang_sql.sql ~dialect:(sql_dialect dialect) ()
  | Vue -> Codemirror_ml_lang_vue.vue ()
  | Wast -> Codemirror_ml_lang_wast.wast ()
  | Xml -> Codemirror_ml_lang_xml.xml ()
  | Yaml -> Codemirror_ml_lang_yaml.yaml ()
  | Markdown -> Codemirror_ml_lang_markdown.markdown ()

module Make (Async : Codemirror_ml_language.Language_description.Async) = struct
  module Catalog = Data.Make (Async)

  let languages () =
    Catalog.languages ~load:(fun request -> Async.return (Ok (support request))) ()
end
