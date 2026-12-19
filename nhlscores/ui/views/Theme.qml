pragma Singleton
import QtQuick

// Shared look inspired by NHL.com: black navigation, neutral surfaces,
// bold condensed numbers, team colours used as accents only.
QtObject {
    id: theme

    property bool dark: true
    property string scoreFont: ""
    property real scale: 1.0

    // Wall clock shared by the countdowns (intermission), ticking every second.
    property real now: Date.now()
    property Timer clockTimer: Timer {
        interval: 1000; running: true; repeat: true
        onTriggered: theme.now = Date.now()
    }
    // "m:ss" left until endMs, "" when unknown or over.
    function countdown(endMs) {
        const left = Math.ceil((Number(endMs || 0) - now) / 1000)
        if (!(left > 0)) return ""
        const seconds = left % 60
        return Math.floor(left / 60) + ":" + (seconds < 10 ? "0" : "") + seconds
    }

    readonly property color header: "#000000"
    readonly property color headerText: "#ffffff"
    readonly property color headerMuted: "#9b9ba1"
    readonly property color bg: dark ? "#0d0d0f" : "#efefef"
    readonly property color surface: dark ? "#18181b" : "#ffffff"
    readonly property color surfaceAlt: dark ? "#202024" : "#f5f5f5"
    readonly property color surfaceHover: dark ? "#29292e" : "#e9e9ea"
    readonly property color line: dark ? "#2e2e33" : "#dcdcde"
    readonly property color lineStrong: dark ? "#45454c" : "#bdbdc1"
    readonly property color text: dark ? "#ffffff" : "#111111"
    readonly property color textSecondary: dark ? "#c5c5ca" : "#3d3d40"
    readonly property color textMuted: dark ? "#8b8b93" : "#6e6e73"
    readonly property color accent: dark ? "#ffffff" : "#000000"
    readonly property color accentText: dark ? "#000000" : "#ffffff"
    readonly property color link: dark ? "#5eb0ff" : "#0057b8"
    readonly property color live: "#e4002b"
    readonly property color win: dark ? "#3ecf72" : "#1d7a3e"
    readonly property color loss: dark ? "#ff5a6a" : "#c8102e"
    readonly property color gold: dark ? "#f2c14e" : "#a77b06"
    readonly property color warning: dark ? "#ffb347" : "#b25e00"
    readonly property color overlay: dark ? "#cc000000" : "#99000000"

    readonly property int radius: 8
    readonly property int radiusSmall: 4

    function px(size) { return Math.max(7, Math.round(size * scale)) }

    readonly property var teamColors: ({
        ANA: ["#f47a38", "#b9975b"], BOS: ["#ffb81c", "#000000"], BUF: ["#003087", "#ffb81c"],
        CAR: ["#cc0000", "#000000"], CBJ: ["#002654", "#ce1126"], CGY: ["#c8102e", "#f1be48"],
        CHI: ["#cf0a2c", "#ffd100"], COL: ["#6f263d", "#236192"], DAL: ["#006847", "#8f8f8c"],
        DET: ["#ce1126", "#ffffff"], EDM: ["#ff4c00", "#041e42"], FLA: ["#c8102e", "#041e42"],
        LAK: ["#111111", "#a2aaad"], MIN: ["#154734", "#a6192e"], MTL: ["#af1e2d", "#192168"],
        NJD: ["#ce1126", "#111111"], NSH: ["#ffb81c", "#041e42"], NYI: ["#00539b", "#f47d30"],
        NYR: ["#0038a8", "#ce1126"], OTT: ["#c52032", "#c69214"], PHI: ["#f74902", "#000000"],
        PIT: ["#ffb81c", "#000000"], SEA: ["#99d9d9", "#001628"], SJS: ["#006d75", "#ea7208"],
        STL: ["#002f87", "#fcb514"], TBL: ["#002868", "#f0f0f0"], TOR: ["#00205b", "#f0f0f0"],
        UTA: ["#6e2b62", "#000000"], VAN: ["#00205b", "#00843d"], VGK: ["#b4975a", "#333f42"],
        WPG: ["#041e42", "#ac162c"], WSH: ["#c8102e", "#041e42"], ARI: ["#8c2633", "#e2d6b5"],
        HFD: ["#00a651", "#0055a4"], QUE: ["#005daa", "#ffffff"], WIN: ["#002e62", "#c8102e"],
        MNS: ["#008a4b", "#ffcc00"], ATL: ["#041e42", "#5c88b1"], CLR: ["#002868", "#c8102e"],
        KCS: ["#0046ad", "#ce1126"], AFM: ["#d2001c", "#ffcc00"], OAK: ["#006241", "#ffb81c"],
        CGS: ["#006241", "#ffb81c"], CLE: ["#c8102e", "#000000"], TAN: ["#00205b", "#ffffff"]
    })

    // Logos downloaded on first launch (folder set by Main.qml), light or dark
    // variant to suit the background; TeamLogo falls back to the NHL CDN while
    // a file is missing. logoRevision changes once new files are saved.
    property string logoBase: ""
    property int logoRevision: 0
    property bool logosReady: false
    function logo(code, onDark) {
        if (!logosReady || logoBase === "") return remoteLogo(code, onDark)
        const variant = (onDark === undefined ? dark : onDark) ? "dark" : "light"
        return logoBase + String(code || "NHL").toUpperCase() + "_" + variant + ".svg"
    }
    function remoteLogo(code, onDark) {
        const variant = (onDark === undefined ? dark : onDark) ? "dark" : "light"
        return "https://assets.nhle.com/logos/nhl/svg/" + String(code || "NHL").toUpperCase() + "_" + variant + ".svg"
    }

    function luminance(hex) {
        const value = String(hex).replace("#", "")
        const channels = [0, 2, 4].map(i => {
            const c = parseInt(value.substr(value.length === 8 ? i + 2 : i, 2), 16) / 255
            return c <= 0.03928 ? c / 12.92 : Math.pow((c + 0.055) / 1.055, 2.4)
        })
        return 0.2126 * channels[0] + 0.7152 * channels[1] + 0.0722 * channels[2]
    }
    function contrast(a, b) {
        const la = luminance(a), lb = luminance(b)
        return (Math.max(la, lb) + 0.05) / (Math.min(la, lb) + 0.05)
    }
    function shade(hex, percent) {
        const value = String(hex).replace("#", "")
        const parts = [0, 2, 4].map(i => Math.min(255, Math.max(0, Math.round(parseInt(value.substr(i, 2), 16) * (100 + percent) / 100))))
        return "#" + parts.map(c => (c < 16 ? "0" : "") + c.toString(16)).join("")
    }
    function teamColor(code) {
        const entry = teamColors[String(code || "").toUpperCase()]
        return entry ? entry[0] : "#808088"
    }
    // Team colour readable on the current surface, avoiding a clash with the
    // opponent (TOR/TBL, NJD/CAR…) the same way the plasmoid did.
    function teamAccent(code, opponent, isAway) {
        const entry = teamColors[String(code || "").toUpperCase()]
        if (!entry) return textMuted
        const background = String(surface)
        let chosen = entry[0]
        if (contrast(chosen, background) < 2.0 && contrast(entry[1], background) > contrast(chosen, background))
            chosen = entry[1]
        const other = teamColors[String(opponent || "").toUpperCase()]
        if (other && isAway) {
            let otherColour = other[0]
            if (contrast(otherColour, background) < 2.0 && contrast(other[1], background) > contrast(otherColour, background))
                otherColour = other[1]
            if (contrast(chosen, otherColour) < 1.35) {
                const alternate = chosen === entry[0] ? entry[1] : entry[0]
                if (contrast(alternate, otherColour) > 1.35 && contrast(alternate, background) > 1.5) chosen = alternate
            }
        }
        let guard = 0
        while (contrast(chosen, background) < 1.6 && guard++ < 6)
            chosen = shade(chosen, dark ? 25 : -25)
        return chosen
    }
    function badgeText(code) {
        return contrast(teamColor(code), "#ffffff") >= 3 ? "#ffffff" : "#111111"
    }
}
