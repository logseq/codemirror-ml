// Render JavaScript strings as OCaml UTF-8 byte strings. Preserve lone
// surrogates as WTF-8 for parser fixture text.
export function ocamlString(value) {
  const escaped = [];
  function append(byte) {
    if (byte === 34 || byte === 92) escaped.push("\\" + String.fromCharCode(byte));
    else if (byte >= 32 && byte < 127) escaped.push(String.fromCharCode(byte));
    else escaped.push("\\" + String(byte).padStart(3, "0"));
  }
  for (const char of value) {
    const code = char.codePointAt(0);
    if (code <= 0x7f) append(code);
    else if (code >= 0xd800 && code <= 0xdfff) {
      append(0xe0 | (code >> 12));
      append(0x80 | ((code >> 6) & 63));
      append(0x80 | (code & 63));
    } else {
      for (const byte of Buffer.from(char)) append(byte);
    }
  }
  return '"' + escaped.join("") + '"';
}
