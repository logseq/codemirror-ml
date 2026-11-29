"use strict";

const fs = require("node:fs");
const path = require("node:path");
const { createRequire, SourceMap } = require("node:module");
const { fileURLToPath } = require("node:url");

// This function also runs in the upstream browser test page.
function observeTests(Mocha) {
  const registrations = [];
  const add = Mocha.Suite.prototype.addTest;
  Mocha.Suite.prototype.addTest = function (test) {
    registrations.push({test, stack: new Error().stack});
    return add.call(this, test);
  };
  return function results(suite) {
    Mocha.Suite.prototype.addTest = add;
    if (suite.hasOnly()) throw new Error("Exclusive upstream test registration");
    return registrations.map(({test, stack}) => ({
      title: test.fullTitle(), pending: Boolean(test.isPending()), stack,
    }));
  };
}

async function browserRegistrations(workspace, requireUpstream, testtool, files, browser) {
  const {Builder} = requireUpstream("selenium-webdriver");
  const webdriver = requireUpstream("selenium-webdriver/" + browser);
  const builder = new Builder().forBrowser(browser);
  if (browser === "chrome") {
    builder.setChromeOptions(new webdriver.Options().addArguments("--headless=new"));
  } else {
    builder.setFirefoxOptions(new webdriver.Options().addArguments("-headless"));
  }

  const driver = await builder.build();
  const originalHTML = testtool.testHTML;
  const hook = "onload = () => mocha.run()";
  testtool.testHTML = (...args) => {
    const html = originalHTML(...args);
    if (!html.includes(hook)) throw new Error("Upstream browser runner HTML changed");
    return html.replace(hook, `
      const releaseRegistrations = (${observeTests.toString()})(mocha.constructor);
      onload = () => {
        try {
          if (output.length) throw new Error(JSON.stringify(output));
          window.releaseDiscovery = {cases: releaseRegistrations(mocha.suite)};
        } catch (error) {
          window.releaseDiscovery = {error: String(error)};
        }
      };
    `);
  };

  // The upstream server still handles module resolution and supplies the actual
  // Mocha page. The injected hook stops after registration, before execution.
  let server;
  try {
    server = testtool.createTestServer({files, root: workspace, selenium: true});
    await driver.get("http://localhost:" + server.address().port);
    const result = await driver.wait(
      () => driver.executeScript("return window.releaseDiscovery || null"),
      30000,
      "Upstream browser registration did not complete",
    );
    if (result.error) throw new Error(result.error);
    return result.cases;
  } finally {
    testtool.testHTML = originalHTML;
    if (server) server.close();
    await driver.quit();
  }
}

function sourceFiles(workspace, ts, files) {
  return new Map(files.map(file => {
    const relative = path.relative(workspace, file).split(path.sep).join("/");
    const source = file.replace(/\.js$/, ".ts");
    const text = fs.readFileSync(source, "utf8");
    const {outputText, sourceMapText} = ts.transpileModule(text, {
      fileName: source,
      compilerOptions: {
        target: ts.ScriptTarget.ES2015, module: ts.ModuleKind.ES2020,
        newLine: ts.NewLineKind.LineFeed, sourceMap: true,
      },
    });
    const built = fs.readFileSync(file, "utf8");
    // Buildtool expands triple-slash comments into JSDoc. Compare all other
    // lines before translating stack frames with the independent TS source map.
    function codeLines(content) {
      let docComment = false;
      return content.trimEnd().split("\n").map((text, index) => ({text, index})).filter(({text}) => {
        if (/^\s*\/\/\//.test(text)) return false;
        if (/^\s*\/\*\*/.test(text)) docComment = true;
        if (!docComment) return true;
        if (/\*\/\s*$/.test(text)) docComment = false;
        return false;
      });
    }
    const emittedLines = codeLines(outputText.replace(/\n\/\/# sourceMappingURL=.*$/, ""));
    const builtLines = codeLines(built);
    if (builtLines.length !== emittedLines.length ||
        builtLines.some(({text}, i) => text !== emittedLines[i].text)) {
      throw new Error("Cannot align compiled test to TypeScript source map: " + relative);
    }
    const offsets = new Map(builtLines.map(({index}, i) => [index, emittedLines[i].index]));
    return [relative, {text, offsets, map: new SourceMap(JSON.parse(sourceMapText))}];
  }));
}

function sourceCase(workspace, site, sources, registration) {
  for (const frame of registration.stack.split("\n")) {
    // Firefox uses frames such as "tests/<@http://…". Prefer a URL over
    // interpreting a slash in the function name as a filesystem path.
    const match = frame.match(/((?:file|https?):\/\/[^\s)]+):(\d+):(\d+)\)?$/) ||
      frame.match(/(\/[^\s)]+):(\d+):(\d+)\)?$/);
    if (!match) continue;
    const [, raw, jsLine, jsColumn] = match;
    let file;
    if (/^https?:/.test(raw)) {
      file = new URL(raw).pathname.replace(/^\/_m\//, "");
    } else {
      const absolute = raw.startsWith("file:") ? fileURLToPath(raw) : raw;
      file = path.relative(workspace, absolute).split(path.sep).join("/");
    }
    const source = sources.get(file);
    if (!source) continue;
    const offset = source.offsets.get(Number(jsLine) - 1);
    if (offset === undefined) break;
    const entry = source.map.findEntry(offset, Number(jsColumn) - 1);
    if (entry.originalLine === undefined) break;
    return {
      file: file.replace(/\.js$/, ".ts"), line: entry.originalLine + 1,
      title: registration.title, pending: registration.pending, runner: site,
    };
  }
  throw new Error("Missing source location for " + registration.title + "\n" + registration.stack);
}

function autocompleteScenarios(ts, source) {
  if (!source) throw new Error("Autocomplete scenario source missing");
  const tree = ts.createSourceFile("webtest-autocomplete.ts", source.text, ts.ScriptTarget.Latest, true);
  const scenarios = [];
  function visit(node) {
    if (ts.isCallExpression(node) && ts.isPropertyAccessExpression(node.expression) &&
        ts.isIdentifier(node.expression.expression) && node.expression.expression.text === "run" &&
        ["test", "options"].includes(node.expression.name.text)) {
      if (!node.arguments[0] || !ts.isStringLiteral(node.arguments[0])) {
        throw new Error("Autocomplete scenario no longer has a literal name");
      }
      scenarios.push({
        title: node.arguments[0].text,
        line: tree.getLineAndCharacterOfPosition(node.getStart(tree)).line + 1,
      });
    }
    ts.forEachChild(node, visit);
  }
  visit(tree);
  if (!scenarios.length) throw new Error("No named autocomplete scenarios discovered");
  return scenarios;
}

async function main() {
  const [workspace, browser] = process.argv.slice(2);
  const requireUpstream = createRequire(path.join(workspace, "package.json"));
  const {packages, buildPackages} = requireUpstream("./bin/packages.js").loadPackages();
  const testtool = requireUpstream("@marijn/testtool");
  const ts = requireUpstream("typescript");
  const {options} = requireUpstream("@codemirror/buildhelper/src/options");
  const built = await requireUpstream("@marijn/buildtool").build(buildPackages.map(p => p.main), options);
  if (!built) throw new Error("Upstream build failed");

  const {tests, browserTests} = testtool.gatherTests(buildPackages.map(p => p.dir));
  const Mocha = requireUpstream("mocha");
  const mocha = new Mocha({ui: "bdd"});
  const results = observeTests(Mocha);
  for (const file of tests) mocha.addFile(file);
  await mocha.loadFilesAsync();
  const nodeCases = results(mocha.suite);
  const webCases = await browserRegistrations(workspace, requireUpstream, testtool, browserTests, browser);
  const nodeSources = sourceFiles(workspace, ts, tests);
  const webSources = sourceFiles(workspace, ts, browserTests);
  const relativeSources = sources => [...sources.keys()].map(file => file.replace(/\.js$/, ".ts"));
  const cases = [
    ...nodeCases.map(registration => sourceCase(workspace, "node", nodeSources, registration)),
    ...webCases.map(registration => sourceCase(workspace, "browser", webSources, registration)),
  ];
  return {
    packages: packages.map(p => p.name),
    files: {node: relativeSources(nodeSources), browser: relativeSources(webSources)},
    cases,
    autocompleteScenarios: autocompleteScenarios(ts, webSources.get("autocomplete/test/webtest-autocomplete.js")),
  };
}

// This is a one-shot command. The upstream tooling can keep event-loop handles
// open after registration, so exit as soon as the output stream is flushed.
main().then(result => {
  process.stdout.write(JSON.stringify(result) + "\n", () => process.exit(0));
}).catch(error => {
  process.stderr.write((error.stack || String(error)) + "\n", () => process.exit(1));
});
