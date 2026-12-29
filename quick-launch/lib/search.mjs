// Ranks apps for a query. Scores run from 0 to 100, plus up to 6 for usage,
// which is how much vicinae lets usage count.

const USAGE_WEIGHT = 6
const KEYWORD_WEIGHT = 0.6
const DAY = 86400

// The same keys on the Ukrainian and US layouts
const UKRAINIAN = "йцукенгшщзхїфівапролджєячсмитьбюґ"
const US = "qwertyuiop[]asdfghjkl;'zxcvbnm,.\\"

// What the same key presses type on the US layout: "еуду" → "tele"
export function toUsLayout(text) {
    return text.toLowerCase().replace(/[а-яіїєґ]/g, c => {
        const key = UKRAINIAN.indexOf(c)
        return key === -1 ? c : US[key]
    })
}

function normalize(text) {
    return text.toLowerCase().normalize("NFD").replace(/[\u0300-\u036f]/g, "")
}

function isWordStart(text, i) {
    return i === 0 || /[\s\-_.:/()]/.test(text[i - 1])
}

// "vscode" matches "visual studio code": every piece starts at a word start
function matchesWordStarts(query, text, from) {
    if (query === "") return true
    for (let i = from; i < text.length; i++) {
        if (!isWordStart(text, i)) continue
        let length = 0
        while (length < query.length && text[i + length] === query[length]) length++
        for (; length > 0; length--) {
            if (matchesWordStarts(query.slice(length), text, i + length)) return true
        }
    }
    return false
}

function scoreText(query, text) {
    if (text === query) return 100
    let at = text.indexOf(query)
    if (at === 0) return 95
    const inside = at !== -1
    while (at !== -1) {
        if (isWordStart(text, at)) return 88
        at = text.indexOf(query, at + 1)
    }
    if (query.length > 1 && matchesWordStarts(query, text, 0)) return 80
    return inside ? 70 : 0
}

// Vicinae's formula: 0 to 1, from launch count and a 30-day recency decay
export function usageScore(visit, now) {
    if (!visit) return 0
    const frequency = 5 * Math.log(1 + (visit.visit_count || 0) * 0.1)
    const days = Math.max(0, (now - (visit.last_visited_at || 0)) / DAY)
    return Math.min(25, frequency + 10 * Math.exp(-days / 30)) / 25
}

function scoreApp(app, query) {
    const words = query.split(" ")
    const names = [normalize(app.name), normalize(app.originalName)]
    const keywords = app.keywords.concat(app.genericName).map(normalize)
    const best = part => Math.max(
        scoreText(part, names[0]),
        scoreText(part, names[1]),
        KEYWORD_WEIGHT * Math.max.apply(null, keywords.map(k => scoreText(part, k)))
    )

    const whole = best(query)
    if (words.length === 1) return whole
    // Every word has to match something
    const scores = words.map(best)
    if (Math.min.apply(null, scores) === 0) return whole
    return Math.max(whole, scores.reduce((a, b) => a + b, 0) / scores.length)
}

// history: { appKey: { visit_count, last_visited_at } }, now: unix seconds
export function search(apps, text, history, now) {
    const typed = text.trim().replace(/\s+/g, " ")
    const query = normalize(typed)
    // Converted before normalize(), which would turn "й" into "и"
    const converted = normalize(toUsLayout(typed))
    const score = app => converted === query
        ? scoreApp(app, query)
        : Math.max(scoreApp(app, query), scoreApp(app, converted))
    return apps
        .map(app => ({ app: app, score: query === "" ? 1 : score(app) }))
        .filter(result => result.score > 0)
        .map(result => ({
            app: result.app,
            score: result.score + USAGE_WEIGHT * usageScore(history[result.app.key], now)
        }))
        .sort((a, b) => b.score - a.score
            || a.app.name.localeCompare(b.app.name)
            || (a.app.id < b.app.id ? -1 : 1))
        .map(result => result.app)
}

export function recordLaunch(history, key, now) {
    const updated = Object.assign({}, history)
    const count = history[key] ? history[key].visit_count || 0 : 0
    updated[key] = { visit_count: count + 1, last_visited_at: now }
    return updated
}

// App usage from vicinae's metadata.json, used once to seed our own history
export function importVicinae(text) {
    const prefix = "applications:"
    const visited = JSON.parse(text).visited || {}
    const history = {}
    Object.keys(visited).forEach(id => {
        if (id.indexOf(prefix) === 0) history[id.slice(prefix.length)] = visited[id]
    })
    return history
}
