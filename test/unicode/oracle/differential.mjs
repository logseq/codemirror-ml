import assert from "node:assert/strict"
import { spawnSync } from "node:child_process"
import { createHash } from "node:crypto"
import { readFileSync } from "node:fs"
import { createRequire } from "node:module"
import { join, resolve } from "node:path"

const [ucdDirectory, upstreamDirectory] = process.argv.slice(2)
if (!ucdDirectory || !upstreamDirectory) {
  throw new Error("Usage: node differential.mjs <UCD directory> <upstream npm prefix>")
}
assert.equal(process.versions.unicode, "17.0", "Expected a Unicode 17.0 Node oracle")

const require = createRequire(import.meta.url)
const upstream = createRequire(join(resolve(upstreamDirectory), "package.json"))
const installedVersion = name =>
  JSON.parse(readFileSync(join(upstreamDirectory, "node_modules", name, "package.json"))).version
assert.equal(installedVersion("@codemirror/state"), "6.7.6")
assert.equal(installedVersion("@marijn/find-cluster-break"), "1.0.4")
const state = upstream("@codemirror/state")
const cluster = upstream("@marijn/find-cluster-break")

const build = resolve("_build/default/test/unicode")
const emitted = name =>
  require(join(build, "output/node_modules/codemirror-ml.unicode", name + ".js"))
const utf16 = emitted("utf16")
const normalize = emitted("normalize")
const casing = emitted("case")
const grapheme = emitted("grapheme")
const column = emitted("column")
const probe = join(build, "oracle/probe.exe")

function ucd(name, expectedSHA) {
  const input = readFileSync(join(ucdDirectory, name + ".txt"))
  assert.equal(createHash("sha256").update(input).digest("hex"), expectedSHA, name)
  return input.toString("utf8").split("\n").map(line => line.split("#")[0].trim())
    .filter(line => line && !line.startsWith("@"))
    .map(line => line.split(";").map(field => field.trim()))
}

const officialNormalization = ucd(
  "NormalizationTest", "5019ffd530751a741900c849c0e010332f142a3612234639bd200b82138a87db")
const simpleFold = new Map()
for (const [code, status, folded] of ucd(
  "CaseFolding", "ff8d8fefbf123574205085d6714c36149eb946d717a0c585c27f0f4ef58c4183")) {
  if (status === "C" || status === "S") {
    const cp = Number.parseInt(code, 16)
    const target = Number.parseInt(folded, 16)
    const re = new RegExp("^\\u{" + code + "}$", "iu")
    assert.ok(re.test(String.fromCodePoint(target)), "ECMAScript simple fold " + code)
    simpleFold.set(cp, target)
  }
}

const unitsOf = str => Array.from({ length: str.length }, (_, i) => str.charCodeAt(i))
const hex = units => units.map(unit => unit.toString(16)).join(",")
const parsePoints = field =>
  String.fromCodePoint(...field.split(/\s+/u).map(point => Number.parseInt(point, 16)))
const foldedHex = (cp, fold) => cp === undefined ? "" : fold(cp).toString(16)

function navigation(length, next, count, find) {
  const out = []
  for (const extending of [true, false])
    for (const forward of [true, false])
      for (let pos = -3; pos <= length + 3; pos++) out.push(next(pos, forward, extending))
  for (const tab of [1, 2, 4, 8]) {
    for (let pos = -1; pos <= length + 1; pos++) out.push(count(pos, tab))
    for (let col = 0; col <= length * tab + 1; col++)
      for (const strict of [true, false]) out.push(find(col, tab, strict))
  }
  return out.join(",")
}

function evaluate(operation, str, units) {
  const converted = utf16.of_code_units(units)
  assert.equal(converted.TAG, 0, "Expected Melange Result.Ok")
  const text = converted._0
  const norm = () => hex(utf16.to_code_units(normalize.nfkd(text)))
  if (operation === "N") return norm()
  if (operation === "C") return [norm(), hex(utf16.to_code_units(casing.to_lowercase(text))),
    hex(utf16.to_code_units(casing.to_uppercase(text))),
    foldedHex(str.codePointAt(0), casing.simple_case_fold)].join("/")
  return navigation(str.length,
    (pos, forward, ext) => grapheme.find_cluster_break(forward, ext, text, pos),
    (pos, tab) => column.count_column(pos, tab, text),
    (col, tab, strict) => column.find_column(strict, tab, col, text) ?? -1)
}

let batch = []
function flush() {
  if (!batch.length) return
  const input = batch.map(({ request }) => request).join("\n") + "\n"
  const result = spawnSync(probe, [], { input, encoding: "ascii", maxBuffer: 16_000_000 })
  if (result.error) throw result.error
  assert.equal(result.status, 0, result.stderr)
  const lines = result.stdout.slice(0, -1).split("\n")
  assert.equal(lines.length, batch.length, "Native result count")
  for (let i = 0; i < lines.length; i++) {
    assert.equal(lines[i], batch[i].expected, "Native " + batch[i].request)
  }
  batch = []
}

function check(operation, input, expected) {
  const units = unitsOf(input)
  const request = operation + "\t" + hex(units)
  assert.equal(evaluate(operation, input, units), expected, "Melange " + request)
  batch.push({ request, expected })
  if (batch.length >= 4096) flush()
}

function checkCase(input) {
  check("C", input, [hex(unitsOf(input.normalize("NFKD"))), hex(unitsOf(input.toLowerCase())),
    hex(unitsOf(input.toUpperCase())),
    foldedHex(input.codePointAt(0), cp => simpleFold.get(cp) ?? cp)].join("/"))
}

for (const row of officialNormalization) {
  const expected = parsePoints(row[4])
  for (const field of row.slice(0, 5)) {
    const input = parsePoints(field)
    assert.equal(input.normalize("NFKD"), expected, field)
    check("N", input, hex(unitsOf(expected)))
  }
}
flush()
console.log(officialNormalization.length + " official NFKD rows (5 inputs each)")

for (let cp = 0; cp <= 0x10ffff; cp++) checkCase(String.fromCodePoint(cp))
flush()
console.log("1114112 individual code points, including all lone surrogates")

const alphabet = [
  0x00, 0x09, 0x0d, 0x0a, 0x27, 0x41, 0x49, 0x61, 0x130, 0x300, 0x315,
  0x327, 0x345, 0x3a3, 0x3c2, 0xbc7, 0x200d, 0x212b, 0xac00, 0xd800, 0xd83d,
  0xdc00, 0xde00, 0xfb00, 0x10400, 0x1612a, 0x1f1e6, 0x1f1e7, 0x1f1e8, 0x1f3fd,
]
let seed = 0x6bdf47a1
function random() {
  seed ^= seed << 13
  seed ^= seed >>> 17
  seed ^= seed << 5
  return seed >>> 0
}
const mixed = [
  "", "AΣ'Σ́A", "\u0345Σ", "AΣ\udc00B", "A\ud800Σ", "🇦🇧🇨🇩🇪", "\t́X",
  "Straße ﬃ", "iıİi\u0307", "ΐ\u0345σς",
  "\ud801ß\u{16ebb}\udc28\u{10428}\udc00",
]
for (let i = 0; i < 4096; i++) {
  mixed.push(String.fromCodePoint(...Array.from(
    { length: random() % 25 }, () => alphabet[random() % alphabet.length])))
}
for (const input of mixed) {
  checkCase(input)
  check("G", input, navigation(input.length,
    (pos, forward, ext) => cluster.findClusterBreak(input, pos, forward, ext),
    (pos, tab) => state.countColumn(input, tab, pos),
    (col, tab, strict) => state.findColumn(input, col, tab, strict)))
}
flush()
console.log(mixed.length + " mixed strings for NFKD, case, graphemes and columns")
