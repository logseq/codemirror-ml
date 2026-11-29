(* Token ends in UTF-16 and styles recorded with Legacy Modes 6.5.5
   (cee55a6909d5497a48960d19ed7d53ce8e5d59a7) and StringStream 6.0.0. *)
let mathematica_lexical =
  [
    ( "___9 ___: _$_",
      "1:operator 2:operator 3:operator 4:number 5:_ 6:operator 7:operator \
       8:operator 9:operator 10:_ 12:variableName.special 13:operator" );
    ( "16^^a.B``1.2*^-3 2^^.A 12^^ 12^^2. 1.2`` .3` -4.*^+2 3*^- 2^^_",
      "16:number 17:_ 22:number 23:_ 25:number 26:operator 27:operator 28:_ \
       34:number 35:_ 39:number 40:operator 41:_ 44:number 45:_ 46:operator \
       52:number 53:_ 54:number 55:operator 56:operator 57:operator 58:_ \
       62:number" );
    ( "In[] Out[34] In[a] Out[12a] In[00] Output[1] In[1][x]",
      "4:atom 5:_ 12:atom 13:_ 15:keyword 16:bracket 17:keyword 18:bracket \
       19:_ 22:keyword 23:bracket 25:number 26:keyword 27:bracket 28:_ 34:atom \
       35:_ 41:keyword 42:bracket 43:number 44:bracket 45:_ 50:atom 51:bracket \
       52:keyword 53:bracket" );
    ( "pkg`Sub`f::usageSuffix pkg`1::error: f::tag f::1 `Package`foo``x",
      "16:meta 22:keyword 23:_ 36:string.special 37:_ 43:string.special 44:_ \
       45:keyword 46:operator 47:operator 48:number 49:_ 62:keyword 64:keyword"
    );
    ( "x_Integer x___ a1__Integer32 ___Type _ _9 a__2 a$b__c$d",
      "9:variableName.special 10:_ 14:variableName.special 15:_ \
       28:variableName.special 29:_ 36:variableName.special 37:_ 38:operator \
       39:_ 40:operator 41:number 42:_ 45:variableName.special 46:number 47:_ \
       55:variableName.special" );
    ( "\\[Gamma] \\[9] \\[$] []{}() # ## #3 ##99 ### #name ##name",
      "8:character 9:_ 10:operator 11:bracket 12:number 13:bracket 14:_ \
       18:character 19:_ 20:bracket 21:bracket 22:bracket 23:bracket \
       24:bracket 25:bracket 26:_ 27:variableName.constant 28:_ \
       30:variableName.constant 31:_ 33:variableName.constant 34:_ \
       37:variableName.constant 38:number 39:_ 42:variableName.constant 43:_ \
       48:variableName.constant 49:_ 51:variableName.constant 55:keyword" );
    ( "+-*/,;.@~=><&|_`' ^?!% $id alpha9 😄 #é",
      "1:operator 2:operator 3:operator 4:operator 5:operator 6:operator \
       7:operator 8:operator 9:operator 10:operator 11:operator 12:operator \
       13:operator 14:operator 15:operator 16:operator 17:operator 18:_ \
       19:operator 20:operator 21:operator 22:operator 23:_ 26:keyword 27:_ \
       33:keyword 34:_ 35:error 36:error 37:_ 38:variableName.constant \
       39:error" );
    ("a : x + 5 (* pattern eats the rest *)", "37:variableName.special");
    ( "a := b a :> c a :: d a :",
      "1:keyword 2:_ 3:operator 4:operator 5:_ 6:keyword 7:_ 8:keyword 9:_ \
       10:operator 11:operator 12:_ 13:keyword 14:_ 15:keyword 16:_ \
       17:operator 18:operator 19:_ 20:keyword 21:_ 22:keyword 23:_ \
       24:operator" );
    ("a:b end", "3:variableName.special 4:_ 7:keyword");
    ("a: end", "6:variableName.special");
    ("a  :=>b", "1:keyword 3:_ 4:operator 5:operator 6:operator 7:keyword");
  ]

let mathematica_state =
  [
    ("(* outer (* inner", "17:comment");
    ("", "");
    ("  only inner ends *) remain", "2:_ 27:comment");
    ("   ", "3:_");
    ("  (* *) outer ends *) x", "2:_ 21:comment 22:_ 23:keyword");
    ("(*(*)*) x", "7:comment 8:_ 9:keyword");
    ("\"string \\\"quotes\\\" and \\", "24:string");
    ("   \" next", "3:_ 4:string 5:_ 9:keyword");
    ("\"abc", "4:string");
    ("   ", "3:_");
    ("  continued 😄\" next", "2:_ 15:string 16:_ 20:keyword");
  ]

let mathematica_seed = [ ("(* outer (* inner", "17:comment") ]

let mathematica_left =
  [
    ("*) closes inner *) x", "18:comment 19:_ 20:keyword");
    ("\"hello", "6:string");
  ]

let mathematica_right =
  [
    ("*) closes inner x", "17:comment");
    ("  continues *) In[2]", "2:_ 14:comment 15:_ 20:atom");
  ]

let fortran_lexical =
  [
    ( "PROGRAM Example; iNtEgEr C_INT_LEAST64_T Kind áSin .TRUE. .NeQv. .EQV. \
       .Lt. .XOR.",
      "7:keyword 8:_ 15:variable 16:variable 17:_ 24:builtin 25:_ 40:builtin \
       41:_ 45:builtin 46:_ 50:variable 51:_ 56:variable 57:variable 58:_ \
       64:operator 65:_ 70:operator 71:_ 75:operator 76:_ 80:variable \
       81:variable" );
    ( ".and. .or. .eq. .le. .gt. .ge. .ne. .not. .gt.a .neqv. .eqx. ..eq.",
      "5:operator 6:_ 10:operator 11:_ 15:operator 16:_ 20:operator 21:_ \
       25:operator 26:_ 30:operator 31:_ 35:operator 36:_ 41:operator 42:_ \
       46:operator 47:variable 48:_ 54:operator 55:_ 59:variable 60:variable \
       61:_ 62:variable 66:operator" );
    ( "eXiT abstract pure real ABS c_float_complex pointer IS_IOSTAT_END \
       hasOwnProperty __proto__",
      "4:keyword 5:_ 13:keyword 14:_ 18:keyword 19:_ 23:builtin 24:_ \
       27:builtin 28:_ 43:builtin 44:_ 51:keyword 52:_ 65:builtin 66:_ \
       80:variable 81:_ 90:variable" );
    ( "123.45e6 .5 1_2 4.5D-5 2.eq.3 0xff 1abc😄 $name foo$bar éname Å 🎲x",
      "8:number 9:_ 11:variable 12:_ 15:number 16:_ 20:number 21:operator \
       22:number 23:_ 29:number 30:_ 34:number 35:_ 39:number 40:variable \
       41:variable 42:_ 47:variable 48:_ 55:variable 56:_ 61:variable 62:_ \
       63:variable 64:_ 65:variable 67:variable" );
    ( "array(1,2)[3] :: a=>b /== -+*&<>: / ! write \"comment\"",
      "5:keyword 6:_ 7:number 8:_ 9:number 10:_ 11:_ 12:number 13:_ 14:_ \
       16:operator 17:_ 18:variable 20:operator 21:variable 22:_ 25:operator \
       26:_ 33:operator 34:_ 35:operator 36:_ 53:comment" );
    ( "#include <file> {n} & z%kind .A B",
      "8:variable 9:_ 10:operator 14:variable 15:operator 16:_ 18:variable \
       19:variable 20:_ 21:operator 22:_ 23:variable 28:variable 29:_ \
       31:variable 32:_ 33:variable" );
  ]

let fortran_state =
  [
    ( "  \"escaped \\\" double\" 'escaped \\' single' x",
      "2:_ 21:string 22:_ 41:string 42:_ 43:variable" );
    ("\"unterminated next line resets", "30:string");
    ("  INTEGER", "2:_ 9:builtin");
    ("\"continued \\", "12:string");
    ("", "");
    ("   ", "3:_");
    ("   \" next", "3:_ 4:string 5:_ 9:variable");
    ("'next line continues \\", "22:string");
    ("   x ends without a quote", "3:_ 25:string");
    (" WRITE  !finished", "1:_ 6:keyword 8:_ 17:comment");
    ("\"parallel \\\\", "12:string");
    (" REAL", "1:_ 5:builtin");
    ( "\"double\"\"double\" 'single''single'",
      "8:string 16:string 17:_ 25:string 33:string" );
  ]

let fortran_seed = [ ("'escaped \\", "10:string") ]

let fortran_left =
  [ ("' done", "1:string 2:_ 6:variable"); ("\"open \\", "7:string") ]

let fortran_right =
  [
    ("  stays \\", "2:_ 9:string");
    ("' exits INTEGER", "1:string 2:_ 7:variable 8:_ 15:builtin");
  ]
