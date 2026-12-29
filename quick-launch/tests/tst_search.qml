import QtQuick
import QtTest
import "../lib/search.mjs" as Search

TestCase {
    name: "Search"

    readonly property int now: 1800000000

    function app(name, keywords) {
        return {
            id: name + ".desktop", key: name, name: name, originalName: name,
            genericName: "", keywords: keywords || []
        }
    }

    readonly property var apps: [
        app("Files", ["FileManager"]),
        app("Firefox", ["WebBrowser", "Internet"]),
        app("Telegram", ["Chat"]),
        app("Text Editor"),
        app("Visual Studio Code", ["TextEditor"]),
        app("T3 Code"),
        app("Café"),
        app("Qt Assistant"),
        app("Пошта")
    ]

    function names(query, history) {
        return Search.search(apps, query, history || {}, now).map(a => a.name)
    }

    function test_best_match_data() {
        return [
            { tag: "prefix", query: "fire", expected: "Firefox" },
            { tag: "case", query: "FIRE", expected: "Firefox" },
            { tag: "later word", query: "studio", expected: "Visual Studio Code" },
            { tag: "initials", query: "vsc", expected: "Visual Studio Code" },
            { tag: "initials and word", query: "vscode", expected: "Visual Studio Code" },
            { tag: "partial words", query: "vs co", expected: "Visual Studio Code" },
            { tag: "words in any order", query: "code visual", expected: "Visual Studio Code" },
            { tag: "keyword", query: "browser", expected: "Firefox" },
            { tag: "accents", query: "cafe", expected: "Café" },
            { tag: "digit", query: "t3", expected: "T3 Code" },
            { tag: "wrong layout", query: "еуду", expected: "Telegram" },
            { tag: "wrong layout, capitals", query: "ЕУДУ", expected: "Telegram" },
            { tag: "wrong layout, two words", query: "мі сщ", expected: "Visual Studio Code" },
            { tag: "wrong layout, й", query: "йе", expected: "Qt Assistant" },
            { tag: "Cyrillic name", query: "пош", expected: "Пошта" }
        ]
    }

    function test_best_match(data) {
        compare(names(data.query)[0], data.expected)
    }

    function test_no_match() {
        compare(names("zzz"), [])
        compare(names("firefox zzz"), [])
    }

    function test_name_beats_keyword() {
        const result = names("text")
        compare(result[0], "Text Editor")
        verify(result.indexOf("Visual Studio Code") > 0)
    }

    function test_usage_breaks_ties() {
        compare(names("te")[0], "Telegram")
        compare(names("te", { "Text Editor": { visit_count: 20, last_visited_at: now } })[0], "Text Editor")
        // but never outranks a clearly better match
        compare(names("fire", { "Files": { visit_count: 9999, last_visited_at: now } })[0], "Firefox")
    }

    function test_empty_query_lists_most_used_first() {
        const result = names("", { "Telegram": { visit_count: 3, last_visited_at: now } })
        compare(result.length, apps.length)
        compare(result[0], "Telegram")
        compare(result[1], "Café")
    }

    function test_record_launch() {
        const first = Search.recordLaunch({}, "a", 100)
        compare(first.a, { visit_count: 1, last_visited_at: 100 })
        compare(Search.recordLaunch(first, "a", 200).a, { visit_count: 2, last_visited_at: 200 })
    }

    function test_import_vicinae() {
        const history = Search.importVicinae(JSON.stringify({ visited: {
            "applications:code": { visit_count: 2, last_visited_at: 5 },
            "clipboard:history": { visit_count: 9, last_visited_at: 5 }
        } }))
        compare(history, { code: { visit_count: 2, last_visited_at: 5 } })
    }
}
