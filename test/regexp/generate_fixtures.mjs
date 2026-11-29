import assert from "node:assert/strict";

// RegExp indices are UTF-16 offsets even when u/v controls advancement.
assert.equal(process.versions.node.split(".")[0], "24", "Use Node.js 24");

const raw = String.raw;
const cases = [];

const repeat = (fragment, count) => ({ fragment, count });

function patternString(pattern) {
  if (typeof pattern === "string") return pattern;
  return pattern.map((part) =>
    typeof part === "string" ? part : part.fragment.repeat(part.count)).join("");
}

function add(name, pattern, flags, input, options = {}) {
  cases.push({ name, pattern, flags, input, options });
}

function invalid(name, pattern, flags) {
  cases.push({ name, pattern, flags, invalid: true });
}

const astral = "😀";
const split = "\ud83dX\ude00";

add("default flags", "a", undefined, "baaa", {
  exec: [undefined, -4, 2, 9],
  from: [undefined, 2, 4, 5],
  replace: ["X"],
});
add("global lastIndex", "a", "g", "baabaa", {
  exec: [undefined, 0, -2, 2, 4, 5, 6, 7, 2147483647, 1, undefined],
  from: [undefined, -2, 2, 6, 7, 2147483647],
  replace: ["X"],
});
for (const flags of ["y", "gy"]) {
  add("sticky position " + flags, "a", flags, "aabaa", {
    exec: [undefined, 1, 2, 3, 5, 6, -1, 1, undefined],
    from: [undefined, 1, 2, 3, 4, 5],
    replace: ["X"],
  });
}
add("empty match at end", "$", "g", "a", { exec: [0, 1, 2], from: [1, 2] });
add("non-word boundary from trailing surrogate", raw`\B`, "gu", "1" + astral, {
  exec: [undefined, 1, 2, 3],
  from: [undefined, 1, 2, 3],
  replace: ["|"],
});
add("sticky non-word boundary inside a surrogate pair", raw`\B`, "yvi",
  "1" + astral + split, {
    exec: [1, 2, 3, 4, 5],
    from: [1, 2, 3],
});
add("empty document", ".*", "gmu", "");
add("single vs multiline anchors", "^.*$", "g", "a\r\nb\u2028c\u2029");
add("all ECMAScript line terminators", "^.*$", "mg", "a\r\nb\u2028c\u2029");
add("CRLF anchor positions", "^|$", "mg", "\r\n");
add("dollar with final newline", "a$", "g", "a\n");
add("dot without dotAll", ".", "gu", "x\n\r\u2028\u2029" + astral);
add("dotAll", ".", "dsgu", "x\n\r\u2028\u2029" + astral);
add("whitespace class", raw`[\s]+`, "gu", "\u0085\u00a0\ufeff\u2003\u2029x");
add("ASCII digits under u", raw`\d+`, "gu", "１２a١٢b12");
add("Unicode decimal numbers", raw`\p{Decimal_Number}+`, "gu", "１２a١٢b12");

for (const flags of ["g", "gu", "gv", "y", "yu", "yv"]) {
  const options = {
    exec: [undefined, 1, 2, 3, 4, 5, 0],
    from: [undefined, 1, 2, 4, 5],
    replace: ["|"],
  };
  add("dot at a surrogate boundary " + flags, ".", flags, "a" + astral + "z", options);
  add("empty at a surrogate boundary " + flags, "(?:)", flags, "a" + astral + "z", options);
}
add("zero-width and nonempty alternatives", "a|(?=b)|b", "g", "abab", {
  replace: ["<$&>"],
});
add("isolated surrogate dot", ".", "gu", split);
add("isolated high surrogate pattern", "\ud83d", "gu", astral + split);
add("isolated low surrogate pattern legacy", "\ude00", "g", astral + split);
add("lone surrogate property", raw`\p{Surrogate}+`, "gu", astral + split);
add("astral code point escape", raw`\u{1F600}`, "gu", "x" + astral + "y");
add("paired surrogate escapes", raw`\uD83D\uDE00`, "gu", split + astral);
add("NUL in pattern and input", "\0", "g", "a\0b\0");

for (const flags of ["gi", "giu", "giv"]) {
  add("word-folding " + flags, raw`\b[k-s]+\b`, flags, "KkK ss ſS σςΣ");
  add("non-word-folding " + flags, raw`\W+`, flags, "ſKß_é");
  add("simple case-folding " + flags, "[σi𐐀ß]+", flags, "σςΣ Iıİi 𐐀𐐨 ẞßSS");
  add("folded backreference " + flags, raw`(k)\1`, flags, "kK kK KK");
}
add("property scripts and categories", raw`\p{sc=Greek}+\p{Letter}*`, "gu", "Aελληνικά, β!");
add("script vs script extensions", raw`(?<script>\p{sc=Hira})|(?<extensions>\p{scx=Hira})`, "gu", "あーア");
add("complement case-folding u", raw`\P{Lowercase_Letter}+`, "giu", "AaKſ-1");
add("complement case-folding v", raw`\P{Lowercase_Letter}+`, "giv", "AaKſ-1");
add("Unicode set intersection", raw`[\p{ASCII}&&\p{Letter}]+`, "gv", "aΩz 9b");
add("Unicode set intersection with Kelvin-sign folding", raw`[\p{ASCII}&&\p{Letter}]`, "vi", "K");
add("Unicode ASCII properties partition unpaired surrogates and folded letters",
  raw`(?<ascii>\p{ASCII})|(?<other>\P{ASCII})`, "gvi", "KkSs9KſΩ" + astral + "\ud800");
add("Unicode set subtraction", raw`[\p{Script=Greek}--[αβ]]+`, "gv", "αβγδεζ");
add("Unicode set string alternatives", raw`[\q{ab|abc|a}]+`, "gv", "zabcabab");
add("Unicode property of strings", raw`\p{RGI_Emoji}`, "gv", "x👨‍👩‍👧‍👦👩🏻‍💻🇺🇳y");
add("Unicode set punctuation outside a class", "/&&", "v", "x/&&y");
add("Unicode set escaped ampersand", raw`[\&]`, "v", "x&y");
add("Unicode set escaped hyphen in string disjunction", raw`[\q{\-}]`, "v", "x-y");

add("positive lookahead captures beyond match", raw`(?=(a+))a`, "g", "baaa");
add("negative lookahead undefined capture", raw`(?!x(y))(?<letter>[a-z])`, "g", "axy");
add("variable-length lookbehind", raw`(?<=([ab]+)([bc]+))$`, "g", "abc");
add("negative lookbehind", raw`(?<!ab)c`, "g", "abc xc ac c");
add("lookbehind captures before zero-width match", raw`(?<=(?<before>a))(?=b)`, "gu", "abab", {
  replace: ["[$<before>]"],
});
add("unmatched pattern backreference", raw`(?:a|(b))\1c`, "g", "ac bbc bc");
add("forward reference", raw`\1(a)`, "g", "aa");
add("named backreference and default case sensitivity", raw`(?<part>[a-z]+)-\k<part>`, "gu", "foo-foo Foo-foo bar-baz");
add("quantified groups reset", raw`(z)((a+)?(b+)?(c))*`, "g", "zaacbbbcac");
add("group slots distinguish empty and absent", raw`(?<empty>)|(?<other>x)`, "dg", "x");
add("alternative capture has stable index", raw`(?:(a)|(b()))`, "dg", "ba");
add("no named group object", raw`(a)`, "d", "xa");
add("non-ASCII and escaped group names", raw`(?<é>a)(?<\u{10400}>b)?`, "gu", "a ab", {
  replace: ["<$<é>,$<𐐀>>"],
});
add("group names shadow object properties", "(?<__proto__>a)(?<constructor>b)?", "g", "a ab");
add("duplicate group names in alternatives", "(?:(?<id>a)|(?<id>b))", "gu", "aba", {
  replace: ["<$<id>>"],
});

add("all replacement substitutions", "(?<first>a)(b)?", "g", "xab a!", {
  replace: [
    "[$$][$&][$\u0060][$'][$1][$2][$12][$01][$0][$99][$<first>][$<missing>]",
    "$<first> $$ $<missing $& $<first $1",
    "$<missing$&> $<first> $02",
  ],
});
add("longest replacement capture number", "(a)(b)(c)(d)(e)(f)(g)(h)(i)(j)(k)(l)", "", "abcdefghijkl", {
  replace: ["<$10,$11,$12,$13,$01,$00,$123>"],
});
add("literal replacement without named groups", "(a)", "", "aaa", {
  replace: ["$<missing> $3 $ $$ $&"],
});
add("replacement when no match", "(x)", "g", "aaa", { replace: ["<$1>"] });
add("replacement with unmatched surrogate", "(.)", "g", astral + split, {
  replace: ["\ud800<$1>\udfff"],
});
add("empty replacement deletes the match", "a", "g", "ababa", { replace: [""] });

add("legacy identity escape", raw`\q`, "", "aq");
add("legacy brace literal", "x{", "g", "x{ x");
add("legacy octal escape", raw`\141\1`, "g", "a\x01");
add("Unicode escaped slash", raw`\/`, "gu", "a/b");
add("inline modifier group", "(?i:todo(?-i:X))", "g", "TODOx todoX ToDoX");

// Representative CodeMirror inputs. Cursor windows and CodeMirror's separate
// replacement grammar belong to the search layer.
add("CodeMirror search: overlapping candidate starts", "fofo", "gmu", "fofofofo", {
  exec: [0, 1, 2, 3, 4, 5],
});
add("CodeMirror search: multiline pattern", raw`a[^]*b`, "gmu", "x a\nc\nb y");
add("CodeMirror search: word boundary and ignore case", raw`\bfoo\b`, "gimu", "Foo foo food afoo");
add("CodeMirror language: filename selector", raw`(?:^|[/\\])(?:Dockerfile|Containerfile)(?:\.[^./\\]+)?$`, "i",
  "project/Dockerfile.dev");
add("CodeMirror legacy mode: quoted token", raw`^"(?:[^"\\\n]|\\.)*"`, "",
  raw`"a\"b\\c" tail`);
add("CodeMirror legacy mode: anchored indentation and comment", raw`^([ \t]*)(?:#|//).*`, "gm",
  "  # TODO\n\t// note\nvalue");

invalid("duplicate flag", "x", "gg");
invalid("unknown flag", "x", "x");
invalid("mutually exclusive u and v", "x", "uv");
invalid("unterminated group", "(", "");
invalid("unmatched parenthesis", "x)", "");
invalid("unterminated character class", "[abc", "");
invalid("backwards class range", "[z-a]", "");
invalid("descending quantifier", "a{2,1}", "u");
invalid("nothing to repeat", "*a", "");
invalid("invalid escape in Unicode mode", raw`\q`, "u");
invalid("legacy octal under u", raw`\141`, "u");
invalid("brace literal under u", "x{", "u");
invalid("invalid code point", raw`\u{110000}`, "u");
invalid("property names are case sensitive", raw`\p{script=Greek}`, "u");
invalid("unknown binary property", raw`\p{Missing_Property}`, "u");
invalid("string property under u", raw`\p{RGI_Emoji}`, "u");
invalid("negated Unicode property of strings", raw`\P{RGI_Emoji}`, "v");
invalid("malformed Unicode set operator", "[a&&]", "v");
invalid("Unicode set bare hyphen in string disjunction", raw`[\q{-}]`, "v");
invalid("duplicate group name in one alternative", "(?<a>x)(?<a>y)", "");
invalid("invalid group name", "(?<1>a)", "u");
invalid("unknown named backreference", raw`(?<a>x)\k<b>`, "u");
invalid("missing backreference", raw`(a)\2`, "u");
invalid("trailing backslash", "x\\", "");
invalid("empty value for Unicode ASCII property", raw`\p{ASCII=}`, "vi");

add("wide capture index survives backreference and reset", [
  repeat("()", 255), raw`(?:(a)|b)+\256`,
], "gu", "aba aa");
add("maximum explicit captures", [repeat("()|", 32766), "()"], "u", "", {
  from: [],
});
invalid("one over maximum explicit captures", [repeat("()", 32768)], "u");
const longName = repeat("𐐀", 2048);
add("long supplementary group name and forward and backward references", [
  raw`\k<`, longName, ">(?<", longName, raw`>x)\k<`, longName, ">",
], "u", "xx");
add("deeply nested groups inside lookbehind", [
  "(?<=a", repeat("(?:", 10000), "x", repeat(")", 10000), ")b",
], "u", "axb");
add("deeply nested counted repetitions", [
  repeat("(?:", 512), "x", repeat("){1,2}?", 512),
], "u", "x");
add("deeply nested Unicode set intersection and subtraction", [
  raw`[[\p{Letter}&&`, repeat("[", 1024), raw`\p{ASCII}`, repeat("]", 1024),
  raw`]--[s\q{Q}]]`,
], "gvi", "KkKſsSqQ");

const list = (items, show) => "[" + items.map(show).join("; ") + "]";
const option = (value, show) => value == null ? "None" : "Some (" + show(value) + ")";
const literalUnits = (string) => {
  const values = [];
  for (let i = 0; i < string.length; i++) {
    values.push("0x" + string.charCodeAt(i).toString(16).padStart(4, "0"));
  }
  return "[|" + values.join("; ") + "|]";
};
const repeatedUnits = (fragment, count) =>
  "(let part = " + literalUnits(fragment) + " in " +
  "Array.concat (List.init " + count + " (fun _ -> part)))";
const units = (string) => {
  if (string.length >= 64) {
    for (let width = 1; width <= 4; width++) {
      if (string.length % width === 0) {
        const fragment = string.slice(0, width);
        const count = string.length / width;
        if (fragment.repeat(count) === string) return repeatedUnits(fragment, count);
      }
    }
  }
  return literalUnits(string);
};
const span = ([start, stop]) => "(" + start + ", " + stop + ")";

function patternUnits(pattern) {
  if (typeof pattern === "string") return units(pattern);
  return "(Array.concat " + list(pattern, (part) => {
    if (typeof part === "string") return units(part);
    return repeatedUnits(part.fragment, part.count);
  }) + ")";
}

function matched({ indices }) {
  const shown = indices.map((index) => option(index, span));
  let suffix = shown.length - 1;
  while (suffix > 0 && shown[suffix - 1] === shown[shown.length - 1]) suffix--;
  const count = shown.length - suffix;
  const captures = count < 32 ? list(shown, (index) => index) :
    "(" + list(shown.slice(0, suffix), (index) => index) + " @ List.init " +
    count + " (fun _ -> " + shown[shown.length - 1] + "))";
  const named = option(indices.groups, (groups) =>
    list(Object.entries(groups), ([key, index]) => "(" + units(key) + ", " + option(index, span) + ")"));
  return "{ span = " + span(indices[0]) + "; captures = " + captures + "; named_captures = " + named + " }";
}

function expectation({ name, pattern, flags, input, options, invalid }) {
  pattern = patternString(pattern);
  if (invalid) {
    assert.throws(() => new RegExp(pattern, flags), SyntaxError, name);
    return "Invalid";
  }
  const regexp = new RegExp(pattern, flags);
  const indexed = regexp.hasIndices ? regexp.flags : regexp.flags + "d";
  const iterable = regexp.global ? indexed : indexed + "g";
  const checks = [];
  for (const offset of options.exec ?? [undefined]) {
    const query = new RegExp(regexp, indexed);
    if (offset !== undefined) query.lastIndex = offset;
    const result = query.exec(input);
    checks.push("Exec (" + option(offset, String) + ", (" +
      option(result, matched) + ", " + query.lastIndex + "))");
  }
  for (const from of options.from ?? [undefined]) {
    // matchAll requires g. Adding it to y preserves sticky matching. matchAll
    // itself handles zero-width advancement under both Unicode flags.
    const query = new RegExp(regexp, iterable);
    if (from !== undefined) query.lastIndex = from;
    checks.push("Find_all (" + option(from, String) + ", " +
      list(Array.from(input.matchAll(query)), matched) + ")");
  }
  for (const replacement of options.replace ?? []) {
    checks.push("Replace (" + units(replacement) + ", " +
      units(input.replace(new RegExp(regexp), replacement)) + ")");
  }
  const operations = checks.length ? "[\n      " + checks.join(";\n      ") + "\n    ]" : "[]";
  return "Valid (" + units(input) + ", " + operations + ")";
}

assert.equal(new Set(cases.map(({ name }) => name)).size, cases.length);
const source = cases.map((entry) => "  { name = " + JSON.stringify(entry.name) +
  "; pattern = " + patternUnits(entry.pattern) + "; flags = " + option(entry.flags, JSON.stringify) +
  ";\n    expected = " + expectation(entry) + ";\n  };").join("\n");
console.log("(* Generated by generate_fixtures.mjs with Node.js 24. *)\n" +
  "open Regexp_fixture\n\nlet cases : case list = [\n" + source + "\n]");
