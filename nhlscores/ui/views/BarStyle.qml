import QtQuick

// Colours of the score bar, for each look and for the dark and light themes.
// "original" is the app's own look; the others are inspired by the score
// strips of RDS, NHL.com, ESPN and Sportsnet (no logo of theirs is used).
QtObject {
    id: style
    property string name: "original"
    property bool dark: true
    readonly property bool styled: name !== "original"

    // bg: behind the games · cell: a game · favorite: a favourite team's game
    // block: the date block · live/critical: state of a game in progress.
    readonly property var palettes: ({
        original: {
            dark: {bg: "#000000", cell: "#000000", text: "#ffffff", secondary: "#d8d8dc", muted: "#9a9aa2", line: "#2a2a2f",
                   hover: "#1c1c20", favorite: "#24242a", favoriteHover: "#2e2e35", block: "#000000", blockText: "#ffffff",
                   live: "#ef3340", critical: "#ef3340", arrow: "#ffffff"},
            light: {bg: "#ffffff", cell: "#ffffff", text: "#111114", secondary: "#3a3a40", muted: "#6b6b73", line: "#dcdce0",
                    hover: "#ececef", favorite: "#dedee3", favoriteHover: "#d2d2d8", block: "#ffffff", blockText: "#111114",
                    live: "#ef3340", critical: "#ef3340", arrow: "#111114"}
        },
        rds: {
            dark: {bg: "#0e0f11", cell: "#1e2023", text: "#f4f4f5", secondary: "#c9cbcf", muted: "#94979d", line: "#3a3d42",
                   hover: "#292c30", favorite: "#2c3036", favoriteHover: "#363b42", block: "#3d4045", blockText: "#ffffff",
                   live: "#ff5a5a", critical: "#d70000", arrow: "#ff5a5a"},
            light: {bg: "#e9ecef", cell: "#ffffff", text: "#242424", secondary: "#4a4d52", muted: "#73767c", line: "#d5d5d5",
                    hover: "#f3f4f6", favorite: "#fff3f3", favoriteHover: "#ffe6e6", block: "#3d4045", blockText: "#ffffff",
                    live: "#d70000", critical: "#d70000", arrow: "#d70000"}
        },
        nhl: {
            dark: {bg: "#121212", cell: "#121212", text: "#ffffff", secondary: "#d0d0d0", muted: "#9a9a9a", line: "#333333",
                   hover: "#1f1f1f", favorite: "#24272a", favoriteHover: "#2e3236", block: "#262626", blockText: "#ffffff",
                   live: "#349431", critical: "#e51c00", arrow: "#ffffff"},
            light: {bg: "#ffffff", cell: "#ffffff", text: "#121212", secondary: "#484f54", muted: "#6a6f73", line: "#e0e0e0",
                    hover: "#f5f5f5", favorite: "#eaf1f7", favoriteHover: "#dde8f1", block: "#eeeeee", blockText: "#121212",
                    live: "#2e842b", critical: "#e51c00", arrow: "#121212"}
        },
        espn: {
            dark: {bg: "#121314", cell: "#1d1e1f", text: "#f1f2f3", secondary: "#cbccce", muted: "#a5a6a7", line: "#48494a",
                   hover: "#2b2c2d", favorite: "#2a3038", favoriteHover: "#343b45", block: "#2b2c2d", blockText: "#f1f2f3",
                   live: "#ff5757", critical: "#ff5757", arrow: "#5aa9ff"},
            light: {bg: "#f1f2f3", cell: "#ffffff", text: "#1d1e1f", secondary: "#48494a", muted: "#6c6d6f", line: "#cbccce",
                    hover: "#f7f7f8", favorite: "#eaf2fb", favoriteHover: "#dce9f7", block: "#f9f9fb", blockText: "#48494a",
                    live: "#dd0000", critical: "#dd0000", arrow: "#0066cc"}
        },
        sportsnet: {
            dark: {bg: "#0c0c0d", cell: "#161618", text: "#ffffff", secondary: "#d0d0d0", muted: "#9c9ca0", line: "#36363a",
                   hover: "#222225", favorite: "#1b2836", favoriteHover: "#233446", block: "#202023", blockText: "#ffffff",
                   live: "#ffffff", critical: "#ffffff", arrow: "#4ea3e0"},
            light: {bg: "#ffffff", cell: "#ffffff", text: "#000000", secondary: "#505050", muted: "#6b6b6b", line: "#e2e2e2",
                    hover: "#f3f4f5", favorite: "#e8f2fa", favoriteHover: "#d9e9f6", block: "#f9f9f9", blockText: "#000000",
                    live: "#000000", critical: "#000000", arrow: "#1a6fb0"}
        }
    })
    readonly property var colors: (palettes[name] || palettes.original)[dark ? "dark" : "light"]
}
