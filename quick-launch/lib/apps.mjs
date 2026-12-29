// Turns the output of scripts/scan-apps.sh into launchable apps.
// Follows vicinae's rules: the first file with a given ID wins, and Hidden,
// NoDisplay, OnlyShowIn, NotShowIn and TryExec decide whether it is shown.
// Runs in Qt's JS engine as well as Bun, so no object spread or newer syntax.

const RECORD = "\x1e"
const FIELD = "\x1f"

// Same defaults as xdg-terminal-exec: these can't run a command in a new window
const NOT_A_TERMINAL = [
    "org.kde.yakuake.desktop", "kitty-open.desktop", "foot-server.desktop", "footclient.desktop"
]

const TERMINAL_EXEC_FLAGS = {
    "gnome-terminal": "--",
    "kgx": "--",
    "mate-terminal": "-x",
    "xfce4-terminal": "-x"
}

const ESCAPES = { s: " ", n: "\n", t: "\t", r: "\r", "\\": "\\" }

function unescapeValue(value) {
    return value.replace(/\\(.?)/g, (_, c) => ESCAPES[c] || "")
}

function splitList(value) {
    const parts = []
    let part = ""
    for (let i = 0; i < value.length; i++) {
        if (value[i] === "\\" && i + 1 < value.length) {
            i++
            part += value[i] === ";" ? ";" : "\\" + value[i]
        } else if (value[i] === ";") {
            parts.push(part)
            part = ""
        } else {
            part += value[i]
        }
    }
    parts.push(part)
    return parts.map(unescapeValue).filter(p => p !== "")
}

// Locale suffixes to try, most specific first: "uk_UA.UTF-8" → ["uk_UA", "uk"]
export function localeKeys(locale) {
    const match = /^([A-Za-z]+)(?:_([A-Za-z]+))?(?:\.[^@]*)?(?:@(.+))?$/.exec(locale || "")
    if (!match || match[1] === "C" || match[1] === "POSIX") return []
    const lang = match[1], country = match[2], modifier = match[3]
    const keys = []
    if (country && modifier) keys.push(lang + "_" + country + "@" + modifier)
    if (country) keys.push(lang + "_" + country)
    if (modifier) keys.push(lang + "@" + modifier)
    keys.push(lang)
    return keys
}

// Key/value pairs of the [Desktop Entry] group, or null if there is none
function readEntry(text) {
    let values = null
    const lines = text.split("\n")
    for (let i = 0; i < lines.length; i++) {
        const line = lines[i].trim()
        if (line === "" || line[0] === "#") continue
        if (line[0] === "[") {
            if (values) break
            if (line === "[Desktop Entry]") values = {}
            continue
        }
        const eq = line.indexOf("=")
        if (!values || eq < 1) continue
        const key = line.slice(0, eq).trim()
        if (!(key in values)) values[key] = line.slice(eq + 1).trim()
    }
    return values
}

// Split an Exec value into arguments, dropping file and URL placeholders
export function parseExec(exec, name, icon) {
    const args = []
    let part = ""
    let started = false
    let quote = ""

    function flush() {
        if (started) args.push(part)
        part = ""
        started = false
    }

    for (let i = 0; i < exec.length; i++) {
        const c = exec[i]
        if (c === "\\") {
            part += exec[++i] || ""
            started = true
        } else if (quote) {
            if (c === quote) quote = ""
            else part += c
        } else if (c === '"' || c === "'") {
            quote = c
            started = true
        } else if (/\s/.test(c)) {
            flush()
        } else if (c === "%") {
            const code = exec[++i]
            if (code === "%") {
                part += "%"
                started = true
            } else if (code === "c") {
                part += name
                started = true
            } else if (code === "i" && icon) {
                flush()
                args.push("--icon", icon)
            }
        } else {
            part += c
            started = true
        }
    }
    flush()
    return args
}

function shownOn(desktops, only, not) {
    const matches = list => list.some(d => desktops.indexOf(d) !== -1)
    return (only.length === 0 || matches(only)) && !matches(not)
}

function parseApp(id, text, env) {
    const values = readEntry(text)
    if (!values) return null

    const suffixes = localeKeys(env.locale)
    const raw = key => {
        for (let i = 0; i < suffixes.length; i++) {
            const localized = values[key + "[" + suffixes[i] + "]"]
            if (localized !== undefined) return localized
        }
        return values[key]
    }
    const string = key => unescapeValue(raw(key) || "")
    const list = key => splitList(raw(key) || "")
    const flag = key => values[key] === "true"

    const name = string("Name")
    const icon = string("Icon")
    const url = values.Type === "Link" ? string("URL") : ""
    const command = url ? ["xdg-open", url] : parseExec(string("Exec"), name, icon)
    if (!name || command.length === 0 || flag("Hidden")) return null

    const tryExec = string("TryExec")
    const shownHere = shownOn(env.desktops, list("OnlyShowIn"), list("NotShowIn"))
    const categories = list("Categories")

    return {
        id: id,
        // Vicinae's key for the same app, so its usage history can be reused
        key: id.split(".desktop").join(""),
        name: name,
        originalName: unescapeValue(values.Name || ""),
        genericName: string("GenericName"),
        keywords: categories.concat(list("Keywords")),
        icon: icon,
        command: command,
        workingDirectory: string("Path"),
        terminal: !url && flag("Terminal"),
        isTerminal: shownHere && categories.indexOf("TerminalEmulator") !== -1,
        terminalExecFlag: string("X-TerminalArgExec"),
        shown: shownHere && !flag("NoDisplay") && (!tryExec || env.programs.indexOf(tryExec) !== -1)
    }
}

function pickTerminal(apps, lists) {
    const excluded = {}
    const listed = {}
    const preferred = []
    lists.join("\n").split("\n").forEach(line => {
        const match = /^([+-]?)([^\s#/:]+\.desktop)/.exec(line.trim())
        if (!match || listed[match[2]]) return
        listed[match[2]] = true
        if (match[1] === "-") excluded[match[2]] = true
        else if (match[1] === "") preferred.push(match[2])
    })
    NOT_A_TERMINAL.forEach(id => { if (!listed[id]) excluded[id] = true })

    const terminals = apps.filter(app => app.isTerminal)
    for (let i = 0; i < preferred.length; i++) {
        const found = terminals.find(app => app.id === preferred[i])
        if (found) return found
    }
    return terminals.find(app => !excluded[app.id]) || null
}

// env: { locale, desktops: [string] }
// Returns { apps: shown apps, terminal: app that runs Terminal=true apps, or null }
export function parseScan(output, env) {
    const files = []
    const lists = []
    const programs = []
    output.split(RECORD).forEach(record => {
        const body = record.slice(1)
        if (record[0] === "T") programs.push(body)
        else if (record[0] === "X") lists.push(body)
        else if (record[0] === "F") files.push(body)
    })

    const context = { locale: env.locale, desktops: env.desktops, programs: programs }
    const seen = {}
    const apps = []
    files.forEach(file => {
        const split = file.indexOf(FIELD)
        const id = file.slice(0, split)
        if (seen[id]) return
        seen[id] = true
        const app = parseApp(id, file.slice(split + 1), context)
        if (app) apps.push(app)
    })

    return { apps: apps.filter(app => app.shown), terminal: pickTerminal(apps, lists) }
}

// Full command line for an app, or null if it needs a terminal and there is none.
// prefix: launcher to run it under, such as ["uwsm-app", "--"]
export function launchCommand(app, terminal, prefix) {
    if (!app.terminal) return prefix.concat(app.command)
    if (!terminal) return null
    const program = terminal.command[0].split("/").pop()
    const flag = terminal.terminalExecFlag || TERMINAL_EXEC_FLAGS[program] || "-e"
    return prefix.concat(terminal.command, [flag], app.command)
}
