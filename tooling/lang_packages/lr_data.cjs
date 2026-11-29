// Static extraction of the pinned Lezer generator's serialized LR format.
const fs = require("node:fs");
const path = require("node:path");
const {createRequire} = require("node:module");
const {createHash} = require("node:crypto");

const TABLE_FORMAT = 14;
const FIELDS = new Set((
  "version states stateData goto nodeNames maxTerm context nodeProps propSources " +
  "skippedNodes repeatNodeCount tokenData tokenizers topRules dialects dynamicPrecedences " +
  "specialized tokenPrec termNames"
).split(" "));

function fail(message, node) {
  throw new Error(`${message}${node ? ` at line ${node.loc.start.line}` : ""}`);
}

function properties(node) {
  if (node.type !== "ObjectExpression") fail("Expected an object", node);
  const seen = new Set();
  return node.properties.map(prop => {
    if (prop.type !== "Property" || prop.computed || prop.method || prop.kind !== "init") {
      fail("Unsupported object property", prop);
    }
    const key = prop.key.type === "Identifier" ? prop.key.name : String(prop.key.value);
    if (key.startsWith("$") || seen.has(key)) fail(`Invalid or duplicate property ${key}`, prop);
    seen.add(key);
    return [key, prop.value];
  });
}

function staticValue(node) {
  if (!node) fail("Sparse array");
  if (node.type === "Literal" && (node.value === null ||
      ["boolean", "string"].includes(typeof node.value) || Number.isSafeInteger(node.value))) {
    return node.value;
  }
  if (node.type === "UnaryExpression" && node.operator === "-" &&
      node.argument.type === "Literal" && Number.isSafeInteger(node.argument.value)) {
    return -node.argument.value;
  }
  if (node.type === "ArrayExpression") return node.elements.map(staticValue);
  if (node.type === "ObjectExpression") {
    return Object.fromEntries(properties(node).map(([key, value]) => [key, staticValue(value)]));
  }
  fail(`Unsupported static value ${node.type}`, node);
}

function declarations(program) {
  const result = new Map();
  for (const statement of program.body) {
    const entry = statement.type === "ExportNamedDeclaration" ? statement.declaration : statement;
    if (entry?.type === "ImportDeclaration") {
      for (const spec of entry.specifiers) {
        result.set(spec.local.name, {
          node: spec, module: entry.source.value, export: spec.imported?.name ?? "default"
        });
      }
    } else if (entry?.type === "VariableDeclaration") {
      for (const variable of entry.declarations) {
        if (variable.id.type === "Identifier") result.set(variable.id.name, {node: variable});
      }
    } else if (entry?.type === "FunctionDeclaration") {
      result.set(entry.id.name, {node: entry});
    }
  }
  return result;
}

function lookupSpecializer(fn, bindings) {
  // The generator emits an own-key dictionary holding pre-encoded term/extend pairs.
  if (fn.type !== "ArrowFunctionExpression" || fn.params.length !== 1 ||
      fn.params[0].type !== "Identifier") return null;
  const body = fn.body;
  if (body.type !== "LogicalExpression" || body.operator !== "||" ||
      body.right.type !== "UnaryExpression" || staticValue(body.right) !== -1 ||
      body.left.type !== "MemberExpression" || !body.left.computed ||
      body.left.object.type !== "Identifier" || body.left.property.name !== fn.params[0].name) {
    return null;
  }
  const dictionary = bindings.get(body.left.object.name)?.node.init;
  if (dictionary?.type !== "ObjectExpression") return null;
  const entries = properties(dictionary);
  if (entries[0]?.[0] !== "__proto__" || staticValue(entries[0][1]) !== null) return null;
  return {$specialize_lookup: entries.slice(1).map(([key, node]) => {
    const value = staticValue(node);
    if (!Number.isSafeInteger(value) || value <= 0) fail("Invalid encoded specialization", node);
    return [key, value];
  })};
}

function extractParsers(parse, source) {
  const program = parse(source);
  const symbols = declarations(program);
  const isImport = (local, name) => {
    const binding = symbols.get(local);
    return binding?.module === "@lezer/lr" && binding.export === name;
  };
  const out = [];
  for (const [name, {node}] of symbols) {
    const call = node.init;
    if (call?.type !== "CallExpression" || call.callee.type !== "MemberExpression" ||
        call.callee.computed || call.callee.property.name !== "deserialize" ||
        !isImport(call.callee.object.name, "LRParser")) continue;
    if (call.arguments.length !== 1) fail("Expected one LRParser.deserialize argument", call);
    const bindings = [];
    function reference(expr, slot) {
      const symbol = expr.type === "Identifier" ? symbols.get(expr.name) : undefined;
      if (expr.type === "Identifier" && !symbol) fail(`Unbound reference ${expr.name}`, expr);
      const id = bindings.length;
      bindings.push({
        slot, expression: source.slice(expr.start, expr.end), line: expr.loc.start.line,
        ...(symbol && {declaration_line: symbol.node.loc.start.line}),
        ...(symbol?.module && {module: symbol.module, export: symbol.export})
      });
      return {$binding: id};
    }
    function field(key, value) {
      if (key === "context") return reference(value, [key]);
      if (key === "tokenizers" || key === "propSources" || key === "specialized") {
        if (value.type !== "ArrayExpression") fail(`Expected an array for ${key}`, value);
        return value.elements.map((entry, index) => {
          const slot = [key, index];
          if (!entry) fail(`Sparse array in ${key}`, value);
          if (key === "propSources") return reference(entry, slot);
          if (key === "specialized") {
            return Object.fromEntries(properties(entry).map(([prop, val]) => {
              if (prop === "term") return [prop, staticValue(val)];
              if (prop === "get") {
                return [prop, lookupSpecializer(val, symbols) ?? reference(val, [...slot, prop])];
              }
              if (prop === "external") return [prop, reference(val, [...slot, prop])];
              fail(`Unknown specializer field ${prop}`, val);
            }));
          }
          if (entry.type === "NewExpression" && isImport(entry.callee.name, "LocalTokenGroup")) {
            const args = entry.arguments.map(staticValue);
            if (args.length < 2 || args.length > 3 || typeof args[0] !== "string" ||
                !args.slice(1).every(Number.isSafeInteger)) fail("Invalid LocalTokenGroup", entry);
            return {$local_token_group: args};
          }
          return entry.type === "Literal" ? staticValue(entry) : reference(entry, slot);
        });
      }
      return staticValue(value);
    }
    const tables = Object.fromEntries(properties(call.arguments[0]).map(([key, value]) => {
      if (!FIELDS.has(key)) fail(`Unknown LR format field ${key}`, value);
      return [key, field(key, value)];
    }));
    if (tables.version !== TABLE_FORMAT) fail(`Unsupported LR format ${tables.version}`, call);
    for (const field of ["states", "stateData", "goto", "nodeNames", "tokenData"]) {
      if (typeof tables[field] !== "string") fail(`Expected a serialized string for ${field}`, call);
    }
    for (const field of ["maxTerm", "repeatNodeCount", "tokenPrec"]) {
      if (!Number.isSafeInteger(tables[field]) || tables[field] < 0) fail(`Invalid ${field}`, call);
    }
    if (!Array.isArray(tables.tokenizers) || !Array.isArray(tables.skippedNodes) ||
        !tables.topRules || !Object.keys(tables.topRules).length) fail("Incomplete LR format", call);
    out.push({name, line: call.loc.start.line, tables, bindings});
  }
  return out;
}

function extractTerms(parse, source) {
  const constants = [];
  for (const entry of parse(source).body) {
    if (entry.type !== "ExportNamedDeclaration" ||
        entry.declaration?.type !== "VariableDeclaration" || entry.declaration.kind !== "const") {
      fail("Unexpected generated term declaration", entry);
    }
    for (const term of entry.declaration.declarations) {
      const number = staticValue(term.init);
      if (term.id.type !== "Identifier" || !Number.isSafeInteger(number) || number < 0) {
        fail("Invalid generated term declaration", term);
      }
      constants.push([term.id.name, number]);
    }
  }
  return Object.fromEntries(constants);
}

function digest(source) {
  return createHash("sha256").update(source).digest("hex");
}

function main() {
  const [workspace] = process.argv.slice(2);
  const requireUpstream = createRequire(path.resolve(workspace, "package.json"));
  const acorn = requireUpstream("acorn");
  const {buildParserFile} = requireUpstream("@lezer/generator");
  const parse = source => acorn.parse(source, {ecmaVersion: "latest", sourceType: "module", locations: true});
  const jobs = JSON.parse(fs.readFileSync(0, "utf8"));
  const results = jobs.map(job => {
    try {
      const published = extractParsers(parse, job.bundle);
      const generated = Object.fromEntries(job.grammars.map(({path, source}) => {
        const {parser, terms} = buildParserFile(source, {
          fileName: path, moduleStyle: "es", warn: message => process.stderr.write(`${path}: ${message}\n`)
        });
        const [result, ...other] = extractParsers(parse, parser);
        if (!result || other.length) fail(`Expected exactly one parser from ${path}`);
        return [path, {
          ...result, terms: extractTerms(parse, terms),
          parser_sha256: digest(parser), terms_sha256: digest(terms)
        }];
      }));
      const published_terms = job.published_terms === null ? null : extractTerms(parse, job.published_terms);
      return {published, generated, published_terms};
    } catch (cause) {
      throw new Error(`Unable to extract ${job.package}: ${cause.message}`, {cause});
    }
  });
  process.stdout.write(JSON.stringify(results));
}

module.exports = {extractParsers, extractTerms};
if (require.main === module) main();
