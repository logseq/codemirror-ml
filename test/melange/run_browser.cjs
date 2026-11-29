const { spawn } = require("node:child_process")
const { once } = require("node:events")
const { existsSync, mkdtempSync, rmSync } = require("node:fs")
const { tmpdir } = require("node:os")
const { join } = require("node:path")
const { pathToFileURL } = require("node:url")

const macChrome = "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome"
const browser = process.env.CHROME_BIN || (existsSync(macChrome) ? macChrome : "chromium")
const url = pathToFileURL(process.argv[2]).href
const profile = mkdtempSync(join(tmpdir(), "codemirror-ml-chrome-"))
const child = spawn(browser, [
  "--headless",
  "--disable-gpu",
  "--disable-background-networking",
  "--disable-extensions",
  "--no-first-run",
  "--no-default-browser-check",
  "--allow-file-access-from-files",
  "--remote-debugging-pipe",
  `--user-data-dir=${profile}`,
  "about:blank"
], { stdio: ["ignore", "ignore", "pipe", "pipe", "pipe"] })
const [commands, responses] = child.stdio.slice(3)
let nextId = 0
const pending = new Map()
let buffer = ""
let status
let diagnostics = ""
child.stderr.setEncoding("utf8")
child.stderr.on("data", (chunk) => { diagnostics = (diagnostics + chunk).slice(-16384) })

function send(method, params = {}, sessionId) {
  return new Promise((resolve, reject) => {
    const id = ++nextId
    pending.set(id, { resolve, reject })
    commands.write(JSON.stringify({ id, method, params, sessionId }) + "\0")
  })
}

responses.setEncoding("utf8")
responses.on("data", (chunk) => {
  buffer += chunk
  for (let separator; (separator = buffer.indexOf("\0")) >= 0;) {
    const message = JSON.parse(buffer.slice(0, separator))
    buffer = buffer.slice(separator + 1)
    const request = pending.get(message.id)
    if (request) {
      pending.delete(message.id)
      if (message.error) request.reject(Error(message.error.message))
      else request.resolve(message.result)
    }
    if (message.method === "Runtime.consoleAPICalled") {
      const [marker, verdict, details] = message.params.args.map((argument) => argument.value)
      if (marker === "codemirror-ml browser host result" && message.sessionId === status?.sessionId) {
        status.resolve({ verdict, details })
      }
    }
  }
})
commands.on("error", (error) => { for (const request of pending.values()) request.reject(error) })
responses.on("error", (error) => { for (const request of pending.values()) request.reject(error) })

async function run() {
  const { targetId } = await send("Target.createTarget", { url: "about:blank" })
  const { sessionId } = await send("Target.attachToTarget", { targetId, flatten: true })
  await send("Runtime.enable", {}, sessionId)
  const result = new Promise((resolve) => { status = { sessionId, resolve } })
  await send("Page.navigate", { url }, sessionId)
  const { verdict, details } = await result
  if (verdict !== "passed") throw new Error(details)
  console.log(details)
}

async function main() {
  const closed = once(child, "close")
  let timeout
  try {
    await Promise.race([
      run(),
      closed.then(([code, signal]) => { throw new Error(`Browser exited (${code ?? signal})`) }),
      new Promise((_, reject) => {
        timeout = setTimeout(() => reject(new Error("Timed out waiting for the browser host result")), 45000)
      })
    ])
  } finally {
    clearTimeout(timeout)
    child.kill()
    await closed.catch(() => {})
    rmSync(profile, { force: true, recursive: true })
  }
}

main().catch((error) => {
  console.error(error)
  if (diagnostics) console.error(diagnostics)
  process.exitCode = 1
})
