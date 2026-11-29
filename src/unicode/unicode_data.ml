type case_context = Other | Cased | Ignorable

let byte = String.get_uint8

let uint24 data offset =
  byte data offset
  lor (byte data (offset + 1) lsl 8)
  lor (byte data (offset + 2) lsl 16)

let rec search data stride compare key low high =
  if low = high then -1
  else
    let mid = low + ((high - low) / 2) in
    let offset = mid * stride in
    if key < uint24 data offset then search data stride compare key low mid
    else if compare data offset key then
      search data stride compare key (mid + 1) high
    else offset

let find data ~stride key compare =
  search data stride compare key 0 (String.length data / stride)

let key_after data offset key = key > uint24 data offset
let range_after data offset key = key >= uint24 data (offset + 3)

let property data code =
  let offset = find data ~stride:7 code range_after in
  if offset < 0 then 0 else byte data (offset + 6)

let combining_class = property Ucd_data.combining

let case_context code =
  match property Ucd_data.case_context code with
  | 1 -> Cased
  | 2 -> Ignorable
  | _ -> Other

let mapping index values code emit =
  let offset = find index ~stride:6 code key_after in
  if offset < 0 then false
  else
    let start = byte index (offset + 3) lor (byte index (offset + 4) lsl 8) in
    let count = byte index (offset + 5) in
    for i = start to start + count - 1 do
      emit (uint24 values (i * 3))
    done;
    true

let decompose = mapping Ucd_data.nfkd_index Ucd_data.nfkd_values
let lowercase = mapping Ucd_data.lowercase_index Ucd_data.lowercase_values
let uppercase = mapping Ucd_data.uppercase_index Ucd_data.uppercase_values

let simple_fold code =
  let offset = find Ucd_data.simple_fold ~stride:6 code key_after in
  if offset < 0 then code else uint24 Ucd_data.simple_fold (offset + 3)
