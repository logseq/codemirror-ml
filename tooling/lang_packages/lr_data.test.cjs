const assert = require("node:assert/strict");
const fs = require("node:fs");
const path = require("node:path");
const {createRequire} = require("node:module");
const {test} = require("node:test");
const {extractParsers, extractTerms} = require("./lr_data.cjs");

const workspace = path.resolve(process.env.CM_ORACLE_WORKSPACE);
const upstream = createRequire(path.join(workspace, "package.json"));
const acorn = upstream("acorn");
const parse = source => acorn.parse(source, {ecmaVersion: "latest", sourceType: "module", locations: true});

const source = `
import {LRParser as Parser, LocalTokenGroup as Group} from "@lezer/lr";
import {tokenize} from "./tokens";
const specialized = {__proto__: null, "given": 5, "new": 6};
export const parser = Parser.deserialize({
  version: 14,
  states: "ABC",
  stateData: "DEF",
  goto: "GHI",
  nodeNames: "⚠ Document Expression",
  maxTerm: 12,
  skippedNodes: [0],
  repeatNodeCount: 0,
  tokenData: "JKL",
  tokenizers: [tokenize, 1, new Group("MNO", 2), new Group("PQR", 3, 4)],
  specialized: [{term: 7, get: value => specialized[value] || -1}],
  dynamicPrecedences: {"10": -2},
  topRules: {Expression: [0, 2], Document: [1, 1]},
  tokenPrec: 0
});
`;

test("preserves ordered LR slots, compact token groups and specialization codes", () => {
  const [parser] = extractParsers(parse, source);
  assert.deepEqual(parser.tables.tokenizers, [
    {$binding: 0}, 1, {$local_token_group: ["MNO", 2]}, {$local_token_group: ["PQR", 3, 4]}
  ]);
  assert.deepEqual(parser.bindings.map(({slot, module, export: name}) => [slot, module, name]),
                   [[["tokenizers", 0], "./tokens", "tokenize"]]);
  assert.deepEqual(parser.tables.specialized, [{term: 7, get: {$specialize_lookup: [["given", 5], ["new", 6]]}}]);
  assert.deepEqual(Object.keys(parser.tables.topRules), ["Expression", "Document"]);
  assert.equal(parser.tables.dynamicPrecedences["10"], -2);
  assert.deepEqual(extractTerms(parse, "export const Document = 1, Expression = 2;"),
                   {Document: 1, Expression: 2});
});

test("rejects incompatible or non-literal LR table data", () => {
  const incompatible = [
    [source.replace("version: 14", "version: 15"), /Unsupported LR format/],
    [source.replace('states: "ABC"', 'states: tokenize()'), /Unsupported static value/],
    [source.replace('states: "ABC"', 'states: "ABC", states: "DEF"'), /duplicate property states/],
    [source.replace("tokenPrec: 0", "futureField: 0, tokenPrec: 0"), /Unknown LR format field/],
  ];
  for (const [input, expected] of incompatible) {
    assert.throws(() => extractParsers(parse, input), expected);
  }
});

test("the three static JSON assets reproduce upstream tree IDs and UTF-16 spans", () => {
  const {LRParser, LocalTokenGroup} = upstream("@lezer/lr");
  const {buildParser} = upstream("@lezer/generator");
  const output = path.resolve(process.env.CM_LR_DATA);
  const samples = [
    ["lang-wast", "wast", "Module", ["(module (func (result i32) i32.const 42))", "("]],
    ["lang-vue", "vue", "Content", ["👋 {{name}}", "{{"]],
    ["lang-vue", "vue", "Attribute", ['"thing + other"', "'a"]],
    ["lang-yaml", "frontmatter", "Document", ["---\na: 1\n---\nbody\n", "plain text"]]
  ];

  function decode(value) {
    if (Array.isArray(value)) return value.map(decode);
    if (value === null || typeof value !== "object") return value;
    if (value.$local_token_group) return new LocalTokenGroup(...value.$local_token_group);
    if (value.$specialize_lookup) {
      const codes = new Map(value.$specialize_lookup);
      return key => codes.get(key) ?? -1;
    }
    assert.ok(!("$binding" in value), "Static assets have no runtime bindings");
    return Object.fromEntries(Object.entries(value).map(([key, child]) => [key, decode(child)]));
  }

  function signature(tree) {
    const nodes = [];
    tree.iterate({enter: node => { nodes.push([node.type.id, node.name, node.from, node.to]); }});
    return nodes;
  }

  for (const [pkg, grammar, top, inputs] of samples) {
    const asset = JSON.parse(fs.readFileSync(path.join(output, "codemirror", pkg, `${grammar}.lr.json`)));
    assert.deepEqual(asset.bindings, []);
    const parser = LRParser.deserialize(decode(asset.tables)).configure({top});
    const original = fs.readFileSync(path.join(workspace, pkg, asset.grammar), "utf8");
    const reference = buildParser(original).configure({top});
    for (const input of inputs) {
      assert.deepEqual(signature(parser.parse(input)), signature(reference.parse(input)), `${pkg} ${top}`);
    }
  }
});
