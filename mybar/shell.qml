pragma ComponentBehavior: Bound

import Quickshell
import Quickshell.Hyprland

ShellRoot {
    Theme { id: sharedTheme }

    GlobalShortcut {
        id: leftAlt
        appid: "mybar"
        name: "vitals-left"
        description: "Expand system vitals while left Alt is held"
    }

    GlobalShortcut {
        id: rightAlt
        appid: "mybar"
        name: "vitals-right"
        description: "Expand system vitals while right Alt is held"
    }

    Variants {
        model: Quickshell.screens
        Bar {
            theme: sharedTheme
            showVitals: leftAlt.pressed || rightAlt.pressed
        }
    }
}
