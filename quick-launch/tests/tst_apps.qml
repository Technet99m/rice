import QtQuick
import QtTest
import "../lib/apps.mjs" as Apps

TestCase {
    name: "Apps"

    function file(id, lines) {
        return "\x1eF" + id + "\x1f[Desktop Entry]\nType=Application\n" + lines.join("\n") + "\n"
    }

    function parse(output, locale) {
        return Apps.parseScan(output, { locale: locale || "en_US.UTF-8", desktops: ["Hyprland"] })
    }

    function names(output, locale) {
        return parse(output, locale).apps.map(a => a.name)
    }

    function test_visibility_data() {
        return [
            { tag: "plain", lines: [], shown: true },
            { tag: "NoDisplay", lines: ["NoDisplay=true"], shown: false },
            { tag: "Hidden", lines: ["Hidden=true"], shown: false },
            { tag: "OnlyShowIn other", lines: ["OnlyShowIn=GNOME;KDE;"], shown: false },
            { tag: "OnlyShowIn this", lines: ["OnlyShowIn=GNOME;Hyprland;"], shown: true },
            { tag: "NotShowIn this", lines: ["NotShowIn=Hyprland;"], shown: false },
            { tag: "NotShowIn other", lines: ["NotShowIn=KDE;"], shown: true },
            { tag: "TryExec missing", lines: ["TryExec=nope"], shown: false },
            { tag: "TryExec found", lines: ["TryExec=yes"], shown: true }
        ]
    }

    function test_visibility(data) {
        const output = "\x1eTyes" + file("a.desktop", ["Name=A", "Exec=a"].concat(data.lines))
        compare(names(output).length, data.shown ? 1 : 0)
    }

    function test_first_file_with_an_id_wins() {
        compare(names(file("a.desktop", ["Name=User", "Exec=a"]) + file("a.desktop", ["Name=System", "Exec=a"])),
                ["User"])
        // A hidden user copy removes the system one
        compare(names(file("a.desktop", ["Hidden=true"]) + file("a.desktop", ["Name=System", "Exec=a"])), [])
    }

    function test_not_launchable() {
        compare(names(file("a.desktop", ["Name=No exec"])), [])
        compare(names(file("a.desktop", ["Exec=no-name"])), [])
        compare(names("\x1eFa.desktop\x1fgarbage"), [])
        compare(names(""), [])
    }

    function test_locale() {
        const output = file("a.desktop", ["Name=Files", "Name[uk]=Файли", "Name[pt_BR]=Arquivos", "Exec=a"])
        compare(names(output, "uk_UA.UTF-8"), ["Файли"])
        compare(names(output, "pt_BR.UTF-8"), ["Arquivos"])
        compare(names(output, "pt_PT.UTF-8"), ["Files"])
        compare(names(output, "C"), ["Files"])
        compare(parse(output, "uk_UA.UTF-8").apps[0].originalName, "Files")
    }

    function test_actions_do_not_override_the_entry() {
        const app = parse(file("a.desktop", ["Name=A", "Exec=a", "[Desktop Action new]", "Name=New", "Exec=a --new"])).apps[0]
        compare(app.name, "A")
        compare(app.command, ["a"])
    }

    function test_exec_data() {
        return [
            { tag: "placeholders", exec: "app %U --flag %f", expected: ["app", "--flag"] },
            { tag: "quotes", exec: "sh -c \"echo 'a b'\"", expected: ["sh", "-c", "echo 'a b'"] },
            { tag: "empty argument", exec: "app \"\" x", expected: ["app", "", "x"] },
            { tag: "escaped quote", exec: "app \"a \\\"b\\\"\"", expected: ["app", "a \"b\""] },
            { tag: "percent", exec: "app 100%%", expected: ["app", "100%"] },
            { tag: "name and icon", exec: "app %i %c", expected: ["app", "--icon", "ico", "My App"] }
        ]
    }

    function test_exec(data) {
        compare(Apps.parseExec(data.exec, "My App", "ico"), data.expected)
    }

    function test_link() {
        const app = parse("\x1eFl.desktop\x1f[Desktop Entry]\nType=Link\nName=Docs\nURL=https://example.com/\n").apps[0]
        compare(app.command, ["xdg-open", "https://example.com/"])
    }

    function test_vicinae_key() {
        compare(parse(file("org.telegram.desktop.desktop", ["Name=T", "Exec=t"])).apps[0].key, "org.telegram")
    }

    readonly property string terminals:
        file("foot-server.desktop", ["Name=Foot server", "Exec=foot --server", "Categories=TerminalEmulator;"])
        + file("kitty.desktop", ["Name=kitty", "Exec=kitty", "Categories=System;TerminalEmulator;", "X-TerminalArgExec=--"])
        + file("xfce4-terminal.desktop", ["Name=Xfce", "Exec=/usr/bin/xfce4-terminal", "Categories=TerminalEmulator;"])
        + file("htop.desktop", ["Name=Htop", "Exec=htop", "Terminal=true"])

    function test_terminal_apps() {
        const htop = result => result.apps.find(a => a.name === "Htop")
        let result = parse(terminals)
        compare(Apps.launchCommand(htop(result), result.terminal, ["uwsm-app", "--"]),
                ["uwsm-app", "--", "kitty", "--", "htop"])

        result = parse("\x1eX# comment\nmissing.desktop\nxfce4-terminal.desktop" + terminals)
        compare(Apps.launchCommand(htop(result), result.terminal, []),
                ["/usr/bin/xfce4-terminal", "-x", "htop"])

        result = parse(file("htop.desktop", ["Name=Htop", "Exec=htop", "Terminal=true"]))
        compare(Apps.launchCommand(htop(result), result.terminal, []), null)
    }
}
