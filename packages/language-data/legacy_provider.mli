val find :
  module_name:string ->
  export:string ->
  Codemirror_ml_language.Language.Support.t option
(** Wrap a selected legacy stream mode in the production StreamLanguage driver.
    ASN.1 uses the factory's defaults, corresponding to upstream [asn1({})]. *)
