pragma Singleton
import QtQuick
import Quickshell

Singleton {
    readonly property color bg: "#0d1117"
    readonly property color fg: "#e6edf3"
    readonly property color accent: "#00FF00"
    readonly property color accentDim: "#00CC00"
    readonly property color yellow: "#FFD700"
    readonly property color orange: "#FF8C00"
    readonly property color cyan: "#00BFFF"
    readonly property color red: "#FF4444"
    readonly property color green: "#44FF44"
    readonly property color dim: "#8b949e"
    readonly property color border: "#30363d"
    readonly property color surface: "#161b22"
    readonly property color surfaceAlt: "#1c2128"
    readonly property color surfaceHover: "#252b33"
    readonly property color surfaceHighlight: "#2d333b"

    readonly property string fontMono: "JetBrains Mono, Iosevka, monospace"
    readonly property string fontSans: "Inter, system-ui, sans-serif"
    readonly property int fontSizeSmall: 11
    readonly property int fontSizeNormal: 13
    readonly property int fontSizeLarge: 15
    readonly property int fontSizeTitle: 18

    readonly property int spacingTight: 4
    readonly property int spacingSmall: 8
    readonly property int spacingNormal: 12
    readonly property int spacingLarge: 18
    readonly property int spacingXl: 24

    readonly property int borderRadiusSmall: 4
    readonly property int borderRadiusNormal: 8
    readonly property int borderRadiusLarge: 12

    readonly property int animFast: 120
    readonly property int animNormal: 200
    readonly property int animSlow: 350

    readonly property real opacityDim: 0.6
    readonly property real opacityMuted: 0.4
}
