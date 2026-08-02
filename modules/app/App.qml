import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import qs.config
import qs.services
import qs.modules.app.components

FloatingWindow {
    id: root

    title: "System Update Checker"
    implicitWidth: 680
    implicitHeight: 560
    color: Theme.bg

    Component.onCompleted: {
        Qt.callLater(() => Scanner.scan())
    }

    property string screen: "scanning"
    property var packages: []
    property var updateTarget: null
    property string passwordInput: ""
    property bool showSudoPrompt: false
    property bool updateDone: false
    property string updatePhaseLabel: ""
    property string updatePhaseIcon: ""
    property string updateLogContent: ""
    property string updateBadgeText: ""
    property color updateBadgeColor: Theme.cyan
    property int menuCurrentIndex: 0
    property int packageListFocus: 0
    property string cacheSizeResult: ""
    property string cacheActionType: "" // "", "size", "cleanSc", "cleanScc"
    property bool cacheCleanRunning: false
    property string cacheCleanOutput: ""
    property string cacheSudoPassword: "" // saved pw for re-fetch after cleanup
    property string packageListSearch: ""

    Process {
        id: cacheProc
        running: false

        property string rawOutput: ""

        stdout: SplitParser {
            onRead: data => {
                cacheProc.rawOutput += data + "\n"
            }
        }

        onExited: (code, status) => {
            if (root.cacheActionType !== "size") {
                // cleanup finished — now re-fetch size
                root.cacheCleanRunning = false
                root.cacheActionType = "size"
                root.runCacheCommand(root.cacheSudoPassword)
                return
            }
            const lines = cacheProc.rawOutput.trim().split("\n")
            let size = ""
            for (let i = lines.length - 1; i >= 0; i--) {
                const trimmed = lines[i].trim()
                if (!trimmed) continue
                // Match size pattern anywhere in line: "123M", "1.5G", etc.
                const m = trimmed.match(/([\d.]+[KMGTP])\s*\t/)
                if (m) {
                    size = m[1]
                    break
                }
            }
            root.cacheSizeResult = size || "N/A"
            root.screen = "cacheSize"
        }
    }

    function runCacheCommand(pw: string): void {
        cacheSizeResult = ""
        cacheProc.rawOutput = ""
        root.cacheSudoPassword = pw
        root.screen = "scanning"

        const cmd = root.cacheActionType === "cleanSc"
            ? ["pacman", "-Sc", "--noconfirm"]
            : root.cacheActionType === "cleanScc"
                ? ["pacman", "-Scc", "--noconfirm"]
                : ["du", "-sh", "/var/cache/pacman/pkg/"]

        const argsStr = cmd.map(a => "'" + a.replace(/'/g, "'\\''") + "'").join(" ")
        const needsSudo = root.cacheActionType !== "size"
        if (needsSudo) {
            const escaped = (pw || "").replace(/'/g, "'\\''")
            cacheProc.command = ["sh", "-c", "echo '" + escaped + "' | sudo -S " + argsStr + " 2>&1"]
        } else {
            cacheProc.command = ["sh", "-c", argsStr + " 2>&1"]
        }
        cacheProc.running = true
    }

    Connections {
        target: Scanner
        function onScanComplete(): void {
            packages = buildPackageList(Scanner.packages)
            root.screen = "menu"
        }

        function onInstalledListComplete(): void {
            root.screen = "packageList"
        }
    }

    Connections {
        target: Updater
        function onPhaseChanged(phase: string): void {
            root.updatePhaseIcon = "▶"
            root.updatePhaseLabel = phase
        }
        function onOutputReceived(text: string): void {
            root.updateLogContent += text + "\n"
        }
        function onUpdateComplete(success: bool): void {
            root.updatePhaseLabel = ""
            root.updatePhaseIcon = ""
            root.updateDone = true
            if (success) {
                root.updateLogContent += "\n═══════════════════════════════════════\n  ✅  Update completed successfully!\n═══════════════════════════════════════\n"
                root.updateBadgeText = "SUCCESS"
                root.updateBadgeColor = Theme.green
            } else {
                root.updateLogContent += "\n═══════════════════════════════════════\n  ❌  Update failed!\n═══════════════════════════════════════\n"
                root.updateBadgeText = "FAILED"
                root.updateBadgeColor = Theme.red
            }
        }
        function onSudoCheckResult(available: bool): void {
            if (root.cacheActionType) {
                if (root.cacheActionType === "size") {
                    root.runCacheCommand("")
                } else {
                    root.showSudoPrompt = true
                    root.screen = "password"
                }
            } else {
                root.showSudoPrompt = true
                root.screen = "password"
            }
        }
    }

    function handleMenuAction(action: string): void {
        if (action === "updates") {
            if (Scanner.hasUpdates) {
                packages = buildPackageList(Scanner.packages)
                root.screen = "selection"
            } else {
                root.screen = "noUpdates"
            }
        } else if (action === "list") {
            root.screen = "scanning"
            Qt.callLater(() => Scanner.listInstalled())
        } else if (action === "cache") {
            cacheActionType = "size"
            root.cacheSudoPassword = ""
            root.runCacheCommand("")
        } else if (action === "quit") {
            Qt.quit()
        }
    }

    function filterPackages(list: var, term: string): var {
        if (!term || !term.length) return list
        const lower = term.toLowerCase()
        return list.filter(pkg => pkg.name.toLowerCase().includes(lower))
    }

    function buildPackageList(scanned: var): var {
        const items = []
        items.push({ name: "Update All Packages", category: "all", description: scanned.length + " packages", source: "", oldVersion: "", newVersion: "" })

        for (let i = 0; i < scanned.length; i++) {
            const pkg = scanned[i]
            items.push({ name: pkg.name, category: "packages", description: pkg.oldVersion + " → " + pkg.newVersion, source: pkg.source, oldVersion: pkg.oldVersion, newVersion: pkg.newVersion })
        }

        items.push({ name: "Quit", category: "quit", description: "Exit without updating", source: "", oldVersion: "", newVersion: "" })
        return items
    }

    function beginUpdate(target: var): void {
        cacheActionType = ""
        if (target === "all") {
            root.updateTarget = "all"
        } else if (target === "quit") {
            Qt.quit()
            return
        } else {
            root.updateTarget = target
        }
        root.updateDone = false
        root.updateLogContent = ""
        root.updateBadgeText = ""
        root.updatePhaseLabel = ""
        root.updatePhaseIcon = ""
        root.showSudoPrompt = true
        root.screen = "password"
    }

    function submitPassword(): void {
        if (passwordInput.length === 0) return
        showSudoPrompt = false
        if (cacheActionType) {
            root.screen = "scanning"
            if (cacheActionType !== "size") {
                root.cacheCleanRunning = true
            }
            root.runCacheCommand(passwordInput)
            passwordInput = ""
        } else {
            root.updateDone = false
            root.updateLogContent = ""
            root.updateBadgeText = ""
            root.updatePhaseLabel = ""
            root.updatePhaseIcon = ""
            root.screen = "updating"
            Updater.startUpdate(root.updateTarget === "all" ? "all" : root.updateTarget, passwordInput)
            passwordInput = ""
        }
    }

    Shortcut {
        sequence: "Q"
        enabled: root.screen !== "password"
        onActivated: Qt.quit()
    }

    Shortcut {
        sequence: "Escape"
        onActivated: {
            if (showSudoPrompt) {
                showSudoPrompt = false
                root.screen = cacheActionType ? "menu" : "selection"
                cacheActionType = ""
            } else if (root.screen === "noUpdates") {
                root.screen = "menu"
            } else if (root.screen === "menu") {
                Qt.quit()
            } else if (root.screen === "packageList") {
                if (root.packageListSearch.length > 0) {
                    root.packageListSearch = ""
                } else {
                    root.screen = "menu"
                }
            } else if (root.screen === "cacheSize") {
                if (root.cacheCleanRunning) {
                    root.cacheActionType = ""
                    root.cacheCleanRunning = false
                    cacheProc.running = false
                }
                root.screen = "menu"
            }
        }
    }

    Rectangle {
        anchors.fill: parent
        radius: Theme.borderRadiusLarge
        color: "transparent"
        border { color: Theme.border; width: 1 }
        clip: true

        Rectangle {
            anchors.fill: parent
            radius: Theme.borderRadiusLarge
            color: Theme.bg

            ColumnLayout {
                anchors.fill: parent
                anchors.margins: Theme.spacingLarge
                spacing: Theme.spacingNormal

                HeaderBanner {
                    Layout.fillWidth: true
                }

                Loader {
                    id: screenLoader
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    sourceComponent: {
                        switch (root.screen) {
                            case "scanning": return scanningScreen
                            case "noUpdates": return noUpdatesScreen
                            case "selection": return selectionScreen
                            case "updating": return updatingScreen
                            case "password": return passwordScreen
                            case "menu": return menuScreen
                            case "packageList": return packageListScreen
                            case "cacheSize": return cacheSizeScreen
                        }
                        return null
                    }

                    Behavior on opacity {
                        NumberAnimation { duration: Theme.animNormal }
                    }
                }

                Rectangle {
                    Layout.fillWidth: true
                    height: Theme.spacingTight
                    color: Theme.border
                    opacity: Theme.opacityMuted
                }

                Rectangle {
                    Layout.fillWidth: true
                    height: 20

                    RowLayout {
                        anchors { left: parent.left; right: parent.right; verticalCenter: parent.verticalCenter }
                        spacing: Theme.spacingSmall

                        Text {
                            font.family: Theme.fontMono
                            font.pixelSize: Theme.fontSizeSmall
                            color: root.updateDone ? Theme.green : Theme.dim
                            text: {
                                if (root.screen === "updating" && root.updateDone) {
                                    return root.updateBadgeText === "SUCCESS"
                                        ? "  ✅  Update complete — press Q to exit"
                                        : "  ❌  Update failed — press Q to exit"
                                }
                                switch (root.screen) {
                                    case "scanning": return "  Scanning..."
                                    case "noUpdates": return "  System is up to date"
                                    case "selection": return "  Select packages to update"
                                    case "updating": return "  Updating..."
                                    case "password": return "  Authentication required"
                                    case "menu": return ""
                                    case "packageList": return "  Installed packages"
                                    case "cacheSize": return ""
                                }
                                return ""
                            }
                            Layout.fillWidth: true
                        }

                        Row {
                            spacing: 6
                            visible: root.screen !== "password"

                            KeyHint {
                                label: "↑↓"
                                text: "Navigate"
                                visible: !root.updateDone
                            }
                            KeyHint {
                                label: "↵"
                                text: "Confirm"
                                visible: !root.updateDone
                            }

                            Rectangle {
                                width: 1
                                height: 12
                                color: Theme.border
                                anchors.verticalCenter: parent.verticalCenter
                                visible: root.screen === "updating" && !root.updateDone
                            }

                            KeyHint {
                                label: "Q"
                                text: "Quit"
                                visible: root.screen !== "password"
                            }
                        }
                    }
                }
            }
        }
    }

    // --- Scanning Screen ---
    Component {
        id: scanningScreen
        ColumnLayout {
            spacing: Theme.spacingNormal

            Item { Layout.fillHeight: true }

            RowLayout {
                Layout.alignment: Qt.AlignHCenter
                spacing: 16

                Text {
                    font.family: Theme.fontMono
                    font.pixelSize: 32
                    color: Theme.cyan
                    text: "◈"
                    opacity: 0.6

                    NumberAnimation on opacity {
                        from: 0.3; to: 1.0
                        duration: 800
                        loops: Animation.Infinite
                        easing.type: Easing.InOutQuad
                    }
                }

                ColumnLayout {
                    spacing: 4

                    Text {
                        font.family: Theme.fontMono
                        font.pixelSize: Theme.fontSizeLarge
                        font.bold: true
                        color: Theme.cyan
                        text: "Scanning for available updates"
                    }

                    Text {
                        font.family: Theme.fontMono
                        font.pixelSize: Theme.fontSizeSmall
                        color: Theme.dim
                        text: "Checking pacman and AUR repositories"
                    }
                }
            }

            Item { height: 8 }

            Rectangle {
                Layout.alignment: Qt.AlignHCenter
                width: 200
                height: 2
                radius: 1
                color: Theme.surfaceHighlight

                Rectangle {
                    width: parent.width * 0.6
                    height: parent.height
                    radius: 1
                    color: Theme.cyan

                    NumberAnimation on x {
                        from: -parent.width * 0.6
                        to: parent.width
                        duration: 1500
                        loops: Animation.Infinite
                    }
                }
            }

            Item { Layout.fillHeight: true }
        }
    }

    // --- No Updates Screen ---
    Component {
        id: noUpdatesScreen
        ColumnLayout {
            spacing: Theme.spacingSmall

            Item { Layout.fillHeight: true }

            Text {
                Layout.alignment: Qt.AlignHCenter
                font.family: Theme.fontMono
                font.pixelSize: 48
                color: Theme.accent
                text: "✓"
            }

            Text {
                Layout.alignment: Qt.AlignHCenter
                font.family: Theme.fontMono
                font.pixelSize: Theme.fontSizeLarge
                font.bold: true
                color: Theme.accent
                text: "System is fully up to date!"
            }

             Text {
                 Layout.alignment: Qt.AlignHCenter
                 font.family: Theme.fontMono
                 font.pixelSize: Theme.fontSizeSmall
                 color: Theme.dim
                 text: "No updates available — press Esc to go back"
             }

             Item { Layout.fillHeight: true }

             Rectangle {
                 Layout.alignment: Qt.AlignHCenter
                 Layout.bottomMargin: Theme.spacingLarge
                 width: 120
                 height: 32
                 radius: Theme.borderRadiusSmall
                 color: Theme.surfaceAlt

                 Text {
                     anchors.centerIn: parent
                     font.family: Theme.fontMono
                     font.pixelSize: Theme.fontSizeSmall
                     font.bold: true
                     color: Theme.dim
                     text: "Back (Esc)"
                 }

                 MouseArea {
                     anchors.fill: parent
                     cursorShape: Qt.PointingHandCursor
                     onClicked: root.screen = "menu"
                }

                Behavior on color {
                    ColorAnimation { duration: Theme.animFast }
                }
            }
        }
    }

    // --- Selection Screen ---
    Component {
        id: selectionScreen
        ColumnLayout {
            spacing: Theme.spacingSmall

            RowLayout {
                Layout.fillWidth: true
                spacing: Theme.spacingSmall

                Rectangle {
                    Layout.preferredWidth: 80
                    Layout.preferredHeight: 22
                    radius: Theme.borderRadiusSmall
                    color: Theme.yellow
                    opacity: 0.15

                    Text {
                        anchors.centerIn: parent
                        font.family: Theme.fontMono
                        font.pixelSize: Theme.fontSizeSmall
                        font.bold: true
                        color: Theme.yellow
                        text: (packages.length - 2) + " updates"
                    }
                }

                Item { Layout.fillWidth: true }

                Text {
                    font.family: Theme.fontMono
                    font.pixelSize: Theme.fontSizeSmall
                    color: Theme.cyan
                    opacity: Theme.opacityDim
                    text: "P pacman"
                }

                Text {
                    font.family: Theme.fontMono
                    font.pixelSize: Theme.fontSizeSmall
                    color: Theme.orange
                    opacity: Theme.opacityDim
                    text: "A aur"
                }
            }

            PackageSelector {
                id: packageSelector
                Layout.fillWidth: true
                Layout.fillHeight: true
                packages: root.packages

                onPackageSelected: (target) => {
                    beginUpdate(target === "all" ? "all" : target)
                }

                Component.onCompleted: {
                    Qt.callLater(() => packageSelector.focusList())
                }
            }
        }
    }

    // --- Updating Screen ---
    Component {
        id: updatingScreen
        ColumnLayout {
            spacing: Theme.spacingSmall

            RowLayout {
                Layout.fillWidth: true
                spacing: Theme.spacingSmall
                visible: root.updatePhaseLabel.length > 0

                Text {
                    font.family: Theme.fontMono
                    font.pixelSize: Theme.fontSizeNormal
                    color: Theme.cyan
                    text: root.updatePhaseIcon
                }

                Text {
                    font.family: Theme.fontMono
                    font.pixelSize: Theme.fontSizeNormal
                    font.bold: true
                    color: Theme.cyan
                    text: root.updatePhaseLabel
                    Layout.fillWidth: true
                    elide: Text.ElideRight
                }

                Rectangle {
                    width: 72
                    height: 20
                    radius: Theme.borderRadiusSmall
                    color: root.updateBadgeColor
                    visible: root.updateBadgeText.length > 0

                    Text {
                        anchors.centerIn: parent
                        font.family: Theme.fontMono
                        font.pixelSize: Theme.fontSizeSmall
                        font.bold: true
                        color: Theme.bg
                        text: root.updateBadgeText
                    }
                }
            }

            Rectangle {
                Layout.fillWidth: true
                Layout.fillHeight: true
                color: Theme.surface
                radius: Theme.borderRadiusNormal
                border { color: Theme.border; width: 1 }
                clip: true

                Flickable {
                    id: updateFlickable
                    anchors.fill: parent
                    anchors.margins: Theme.spacingSmall
                    contentHeight: updateLogArea.implicitHeight
                    contentWidth: updateLogArea.implicitWidth

                    TextEdit {
                        id: updateLogArea
                        font.family: Theme.fontMono
                        font.pixelSize: Theme.fontSizeSmall
                        color: Theme.fg
                        readOnly: true
                        selectByMouse: true
                        textFormat: Text.PlainText
                        width: updateFlickable.width
                        wrapMode: Text.Wrap
                        leftPadding: 4
                        rightPadding: 4
                        text: root.updateLogContent
                    }

                    onContentHeightChanged: {
                        if (contentHeight > height) {
                            contentY = contentHeight - height
                        }
                    }

                    Behavior on contentY {
                        NumberAnimation { duration: Theme.animFast; easing.type: Easing.OutCubic }
                    }
                }
            }

            Row {
                spacing: 6
                visible: Updater.running

                Rectangle {
                    width: 8; height: 8; radius: 4
                    color: Theme.cyan
                    NumberAnimation on opacity {
                        from: 0.3; to: 1.0; duration: 600; loops: Animation.Infinite
                    }
                }

                Text {
                    font.family: Theme.fontMono
                    font.pixelSize: Theme.fontSizeSmall
                    color: Theme.dim
                    text: "Running..."
                }
            }

            Rectangle {
                Layout.alignment: Qt.AlignHCenter
                Layout.preferredWidth: 120
                Layout.preferredHeight: 32
                radius: Theme.borderRadiusSmall
                color: root.updateBadgeText === "SUCCESS" ? Theme.green : Theme.red
                visible: root.updateDone
                opacity: 0.9

                Text {
                    anchors.centerIn: parent
                    font.family: Theme.fontMono
                    font.pixelSize: Theme.fontSizeSmall
                    font.bold: true
                    color: Theme.bg
                    text: "✕  Close (Q)"
                }

                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: Qt.quit()
                }
            }
        }
    }

    // --- Password Screen ---
    Component {
        id: passwordScreen
        ColumnLayout {
            spacing: Theme.spacingNormal

            Item { Layout.fillHeight: true; Layout.fillWidth: true }

            Rectangle {
                Layout.alignment: Qt.AlignHCenter
                Layout.preferredWidth: 60
                Layout.preferredHeight: 60
                radius: 30
                color: Theme.surfaceAlt

                Text {
                    anchors.centerIn: parent
                    font.family: Theme.fontMono
                    font.pixelSize: 24
                    color: Theme.yellow
                    text: "🔑"
                }
            }

            Text {
                Layout.alignment: Qt.AlignHCenter
                font.family: Theme.fontMono
                font.pixelSize: Theme.fontSizeLarge
                font.bold: true
                color: Theme.yellow
                text: "Authentication Required"
            }

            Text {
                Layout.alignment: Qt.AlignHCenter
                font.family: Theme.fontMono
                font.pixelSize: Theme.fontSizeSmall
                color: Theme.dim
                text: "Sudo password needed to run system updates"
            }

            Item { height: Theme.spacingSmall }

            Rectangle {
                Layout.alignment: Qt.AlignHCenter
                Layout.preferredWidth: 320
                Layout.preferredHeight: 40
                color: Theme.surfaceAlt
                radius: Theme.borderRadiusNormal
                border { color: passwordField.focus ? Theme.yellow : Theme.border; width: passwordField.focus ? 2 : 1 }

                Behavior on border.color {
                    ColorAnimation { duration: Theme.animFast }
                }

                TextInput {
                    id: passwordField
                    anchors { fill: parent; leftMargin: 14; rightMargin: 14 }
                    verticalAlignment: TextInput.AlignVCenter
                    font.family: Theme.fontMono
                    font.pixelSize: Theme.fontSizeNormal
                    color: Theme.fg
                    echoMode: TextInput.Password
                    passwordCharacter: "●"
                    focus: true
                    maximumLength: 256
                    text: root.passwordInput
                    onTextChanged: root.passwordInput = text

                    onAccepted: root.submitPassword()
                    Keys.onEscapePressed: {
                        root.showSudoPrompt = false
                        root.screen = root.cacheActionType ? "menu" : "selection"
                        root.cacheActionType = ""
                    }
                }
            }

            Row {
                Layout.alignment: Qt.AlignHCenter
                spacing: Theme.spacingSmall
                topPadding: 4

                Rectangle {
                    width: 80
                    height: 28
                    radius: Theme.borderRadiusSmall
                    color: Theme.surfaceAlt

                    Text {
                        anchors.centerIn: parent
                        font.family: Theme.fontMono
                        font.pixelSize: Theme.fontSizeSmall
                        color: Theme.fg
                        text: "Submit"
                    }

                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.submitPassword()
                    }
                }

                Rectangle {
                    width: 80
                    height: 28
                    radius: Theme.borderRadiusSmall
                    color: "transparent"
                    border { color: Theme.border; width: 1 }

                    Text {
                        anchors.centerIn: parent
                        font.family: Theme.fontMono
                        font.pixelSize: Theme.fontSizeSmall
                        color: Theme.dim
                        text: "Cancel"
                    }

                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            root.showSudoPrompt = false
                            root.screen = root.cacheActionType ? "menu" : "selection"
                            root.cacheActionType = ""
                        }
                    }
                }
            }

            Item { Layout.fillHeight: true; Layout.fillWidth: true }
        }
    }

    // --- Menu Screen ---
    Component {
        id: menuScreen
        ColumnLayout {
            spacing: Theme.spacingSmall

            Item { Layout.fillHeight: true }

            Text {
                Layout.alignment: Qt.AlignHCenter
                font.family: Theme.fontMono
                font.pixelSize: 24
                font.bold: true
                color: Theme.cyan
                text: "◈  System Update Manager"
            }

            Item { height: Theme.spacingSmall }

            Rectangle {
                Layout.alignment: Qt.AlignHCenter
                Layout.preferredWidth: 340
                height: 1
                color: Theme.border
                opacity: Theme.opacityMuted
            }

            Item { height: Theme.spacingTight }

            Item {
                Layout.alignment: Qt.AlignHCenter
                Layout.preferredWidth: 360
                Layout.preferredHeight: 200
                focus: true

                Keys.onUpPressed: {
                    if (root.menuCurrentIndex > 0) root.menuCurrentIndex--
                }
                Keys.onDownPressed: {
                    if (root.menuCurrentIndex < 3) root.menuCurrentIndex++
                }
                Keys.onReturnPressed: {
                    const actions = ["updates", "list", "cache", "quit"]
                    root.handleMenuAction(actions[root.menuCurrentIndex])
                }

                ColumnLayout {
                    anchors.fill: parent
                    spacing: Theme.spacingTight

                    Repeater {
                        model: [
                            {
                                label: "Check for Updates",
                                subtitle: Scanner.hasUpdates
                                    ? (Scanner.packages.length) + " packages available"
                                    : "System is up to date",
                                icon: Theme.yellow
                            },
                            {
                                label: "List Installed Packages",
                                subtitle: "Browse pacman and AUR packages",
                                icon: Theme.accent
                            },
                            {
                                label: "Check Cache Size",
                                subtitle: "Pacman package cache usage",
                                icon: Theme.yellow
                            },
                            {
                                label: "Quit",
                                subtitle: "Exit the application",
                                icon: Theme.red
                            },
                        ]

                        delegate: Item {
                            required property var modelData
                            required property int index

                            Layout.fillWidth: true
                            height: 56

                            Rectangle {
                                anchors.fill: parent
                                radius: Theme.borderRadiusSmall
                                color: index === root.menuCurrentIndex ? Theme.surfaceHover : "transparent"

                                Behavior on color {
                                    ColorAnimation { duration: Theme.animFast }
                                }

                                Rectangle {
                                    anchors { left: parent.left; verticalCenter: parent.verticalCenter }
                                    width: 3
                                    height: index === root.menuCurrentIndex ? 28 : 0
                                    radius: 1.5
                                    color: modelData.icon

                                    Behavior on height {
                                        NumberAnimation { duration: Theme.animFast; easing.type: Easing.OutCubic }
                                    }
                                }

                                RowLayout {
                                    anchors { left: parent.left; leftMargin: 14; right: parent.right; rightMargin: 10; verticalCenter: parent.verticalCenter }
                                    spacing: 10

                                    ColumnLayout {
                                        spacing: 2
                                        Layout.fillWidth: true

                                        Text {
                                            font.family: Theme.fontMono
                                            font.pixelSize: Theme.fontSizeNormal
                                            font.bold: index === root.menuCurrentIndex
                                            color: modelData.icon
                                            text: "▶  " + modelData.label
                                            Layout.fillWidth: true
                                            elide: Text.ElideRight
                                        }

                                        Text {
                                            font.family: Theme.fontMono
                                            font.pixelSize: Theme.fontSizeSmall
                                            color: Theme.dim
                                            text: modelData.subtitle
                                        }
                                    }

                                    Text {
                                        font.family: Theme.fontMono
                                        font.pixelSize: Theme.fontSizeSmall
                                        color: Theme.dim
                                        text: "→"
                                    }
                                }

                                MouseArea {
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    onHoveredChanged: {
                                        if (containsMouse && index !== root.menuCurrentIndex) {
                                            root.menuCurrentIndex = index
                                        }
                                    }
                                    onClicked: {
                                        root.menuCurrentIndex = index
                                        const actions = ["updates", "list", "cache", "quit"]
                                        root.handleMenuAction(actions[index])
                                    }
                                }
                            }
                        }
                    }
                }
            }

            Item { Layout.fillHeight: true }
        }
    }

    // --- Cache Size Screen ---
    Component {
        id: cacheSizeScreen
        ColumnLayout {
            spacing: Theme.spacingNormal

            // --- Cleaning output view ---
            Rectangle {
                Layout.fillWidth: true
                Layout.fillHeight: true
                visible: root.cacheCleanRunning
                color: Theme.surface
                radius: Theme.borderRadiusNormal
                border { color: Theme.border; width: 1 }
                clip: true

                ColumnLayout {
                    anchors.fill: parent
                    anchors.margins: Theme.spacingSmall
                    spacing: Theme.spacingTight

                    RowLayout {
                        spacing: 6
                        Rectangle {
                            width: 8; height: 8; radius: 4
                            color: Theme.yellow
                            NumberAnimation on opacity {
                                from: 0.3; to: 1.0; duration: 600; loops: Animation.Infinite
                            }
                        }
                        Text {
                            font.family: Theme.fontMono
                            font.pixelSize: Theme.fontSizeSmall
                            font.bold: true
                            color: Theme.yellow
                            text: root.cacheActionType === "cleanSc" ? "Removing cached packages..." : "Removing everything..."
                        }
                    }

                    Rectangle {
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        color: Theme.surfaceAlt
                        radius: Theme.borderRadiusSmall

                        Flickable {
                            anchors.fill: parent
                            anchors.margins: 4
                            contentHeight: logText.implicitHeight

                            Text {
                                id: logText
                                font.family: Theme.fontMono
                                font.pixelSize: Theme.fontSizeSmall
                                color: Theme.fg
                                text: cacheProc.rawOutput
                                wrapMode: Text.Wrap
                                width: parent.width
                            }

                            onContentHeightChanged: {
                                if (contentHeight > height) {
                                    contentY = contentHeight - height
                                }
                            }
                        }
                    }
                }
            }

            // --- Normal size display ---
            ColumnLayout {
                visible: !root.cacheCleanRunning
                spacing: Theme.spacingNormal
                Layout.fillWidth: true

                Item { Layout.fillHeight: true }

                Rectangle {
                    Layout.alignment: Qt.AlignHCenter
                    Layout.preferredWidth: 80
                    Layout.preferredHeight: 80
                    radius: 40
                    color: {
                        const s = root.cacheSizeResult
                        if (s.endsWith("G")) return Theme.red
                        if (s.endsWith("M")) return Theme.yellow
                        return Theme.green
                    }
                    opacity: 0.15

                    Text {
                        anchors.centerIn: parent
                        font.family: Theme.fontMono
                        font.pixelSize: 32
                        color: {
                            const s = root.cacheSizeResult
                            if (s.endsWith("G")) return Theme.red
                            if (s.endsWith("M")) return Theme.yellow
                            return Theme.green
                        }
                        text: {
                            const s = root.cacheSizeResult
                            if (s.endsWith("G")) return "◈"
                            if (s.endsWith("M")) return "◈"
                            return "✓"
                        }
                    }
                }

                Text {
                    Layout.alignment: Qt.AlignHCenter
                    font.family: Theme.fontMono
                    font.pixelSize: 36
                    font.bold: true
                    color: {
                        const s = root.cacheSizeResult
                        if (s.endsWith("G")) return Theme.red
                        if (s.endsWith("M")) return Theme.yellow
                        return Theme.green
                    }
                    text: root.cacheSizeResult === "N/A" ? "N/A" : root.cacheSizeResult
                }

                Text {
                    Layout.alignment: Qt.AlignHCenter
                    font.family: Theme.fontMono
                    font.pixelSize: Theme.fontSizeSmall
                    color: Theme.dim
                    text: {
                        if (root.cacheSizeResult === "N/A") return "Could not determine cache size"
                        const s = root.cacheSizeResult
                        if (s.endsWith("G")) return "Cache is large — consider cleaning"
                        if (s.endsWith("M")) return "Cache size is moderate"
                        return "Cache is small"
                    }
                }

                Item { height: Theme.spacingNormal }

                Rectangle {
                    Layout.alignment: Qt.AlignHCenter
                    Layout.preferredWidth: 300
                    height: 1
                    color: Theme.border
                    opacity: Theme.opacityMuted
                }

                Item { height: Theme.spacingTight }

                Text {
                    Layout.alignment: Qt.AlignHCenter
                    font.family: Theme.fontMono
                    font.pixelSize: Theme.fontSizeSmall
                    color: Theme.dim
                    text: "/var/cache/pacman/pkg/"
                }

                Item { height: Theme.spacingNormal }

                Rectangle {
                    Layout.alignment: Qt.AlignHCenter
                    Layout.preferredWidth: 300
                    height: 12
                    radius: 6
                    color: Theme.surfaceAlt
                    clip: true

                    Rectangle {
                        width: {
                            const s = root.cacheSizeResult
                            if (s.endsWith("G")) {
                                const val = parseFloat(s)
                                return parent.width * Math.min(val / 10, 1)
                            }
                            if (s.endsWith("M")) {
                                const val = parseFloat(s)
                                return parent.width * Math.min(val / 1024, 1)
                            }
                            return parent.width * 0.05
                        }
                        height: parent.height
                        radius: 6
                        color: {
                            const s = root.cacheSizeResult
                            if (s.endsWith("G")) return Theme.red
                            if (s.endsWith("M")) return Theme.yellow
                            return Theme.green
                        }
                        opacity: 0.7

                        Behavior on width {
                            NumberAnimation { duration: 500; easing.type: Easing.OutCubic }
                        }
                    }
                }

                Item { height: Theme.spacingSmall }

                Text {
                    Layout.alignment: Qt.AlignHCenter
                    font.family: Theme.fontMono
                    font.pixelSize: Theme.fontSizeSmall
                    color: Theme.dim
                    text: "0                        10 GB"
                }

                Item { Layout.fillHeight: true }

                // Cleanup buttons
                ColumnLayout {
                    Layout.alignment: Qt.AlignHCenter
                    spacing: Theme.spacingSmall

                    Rectangle {
                        Layout.preferredWidth: 260
                        Layout.preferredHeight: 40
                        radius: Theme.borderRadiusSmall
                        color: Theme.surfaceHover

                        Rectangle {
                            anchors { left: parent.left; top: parent.top; bottom: parent.bottom }
                            width: 3
                            radius: 1.5
                            color: Theme.yellow
                        }

                        Text {
                            anchors { left: parent.left; leftMargin: 14; verticalCenter: parent.verticalCenter }
                            font.family: Theme.fontMono
                            font.pixelSize: Theme.fontSizeNormal
                            font.bold: true
                            color: Theme.fg
                            text: "$ pacman -Sc"
                        }

                        Text {
                            anchors { right: parent.right; rightMargin: 10; verticalCenter: parent.verticalCenter }
                            font.family: Theme.fontMono
                            font.pixelSize: Theme.fontSizeSmall
                            color: Theme.yellow
                            text: "Remove old"
                        }

                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            hoverEnabled: true
                            onEntered: parent.color = Theme.surfaceHighlight
                            onExited: parent.color = Theme.surfaceHover
                             onClicked: {
                                 root.cacheActionType = "cleanSc"
                                 root.cacheCleanRunning = true
                                 root.showSudoPrompt = true
                                 root.screen = "password"
                             }
                        }

                        Behavior on color {
                            ColorAnimation { duration: Theme.animFast }
                        }
                    }

                    Rectangle {
                        Layout.preferredWidth: 260
                        Layout.preferredHeight: 40
                        radius: Theme.borderRadiusSmall
                        color: Theme.surfaceHover

                        Rectangle {
                            anchors { left: parent.left; top: parent.top; bottom: parent.bottom }
                            width: 3
                            radius: 1.5
                            color: Theme.red
                        }

                        Text {
                            anchors { left: parent.left; leftMargin: 14; verticalCenter: parent.verticalCenter }
                            font.family: Theme.fontMono
                            font.pixelSize: Theme.fontSizeNormal
                            font.bold: true
                            color: Theme.fg
                            text: "$ pacman -Scc"
                        }

                        Text {
                            anchors { right: parent.right; rightMargin: 10; verticalCenter: parent.verticalCenter }
                            font.family: Theme.fontMono
                            font.pixelSize: Theme.fontSizeSmall
                            color: Theme.red
                            text: "Remove all"
                        }

                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            hoverEnabled: true
                            onEntered: parent.color = Theme.surfaceHighlight
                            onExited: parent.color = Theme.surfaceHover
                             onClicked: {
                                 root.cacheActionType = "cleanScc"
                                 root.cacheCleanRunning = true
                                 root.showSudoPrompt = true
                                 root.screen = "password"
                             }
                        }

                        Behavior on color {
                            ColorAnimation { duration: Theme.animFast }
                        }
                    }
                }

                Item { height: Theme.spacingSmall }
            }

            Rectangle {
                Layout.alignment: Qt.AlignHCenter
                Layout.preferredWidth: 120
                Layout.preferredHeight: 32
                radius: Theme.borderRadiusSmall
                color: Theme.surfaceAlt

                Text {
                    anchors.centerIn: parent
                    font.family: Theme.fontMono
                    font.pixelSize: Theme.fontSizeSmall
                    font.bold: true
                    color: Theme.dim
                    text: root.cacheCleanRunning ? "Cancel" : "Back (Esc)"
                }

                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        if (root.cacheCleanRunning) {
                            root.cacheActionType = ""
                            root.cacheCleanRunning = false
                            cacheProc.running = false
                        }
                        root.screen = "menu"
                    }
                }

                Behavior on color {
                    ColorAnimation { duration: Theme.animFast }
                }
            }
        }
    }

    // --- Package List Screen ---
    Component {
        id: packageListScreen
        ColumnLayout {
            spacing: Theme.spacingTight

            // Search bar
            RowLayout {
                Layout.fillWidth: true
                spacing: Theme.spacingSmall

                Rectangle {
                    Layout.preferredWidth: 320
                    Layout.preferredHeight: 26
                    radius: Theme.borderRadiusSmall
                    color: packageSearchField.activeFocus ? Theme.surfaceHover : Theme.surfaceAlt
                    border { color: packageSearchField.activeFocus ? Theme.cyan : Theme.border; width: 1 }

                    Behavior on color { ColorAnimation { duration: Theme.animFast } }
                    Behavior on border.color { ColorAnimation { duration: Theme.animFast } }

                    TextInput {
                        id: packageSearchField
                        anchors { left: parent.left; right: parent.right; leftMargin: 10; rightMargin: 10; verticalCenter: parent.verticalCenter }
                        font.family: Theme.fontMono
                        font.pixelSize: Theme.fontSizeSmall
                        color: Theme.fg
                        text: root.packageListSearch
                        activeFocusOnPress: true
                        selectByMouse: true
                        onTextChanged: root.packageListSearch = text

                        Keys.onEscapePressed: {
                            if (root.packageListSearch.length > 0) {
                                root.packageListSearch = ""
                            } else {
                                root.screen = "menu"
                            }
                        }
                    }

                    Text {
                        anchors { left: parent.left; leftMargin: 10; verticalCenter: parent.verticalCenter }
                        font.family: Theme.fontMono
                        font.pixelSize: Theme.fontSizeSmall
                        color: Theme.dim
                        text: "Search packages  (press / to focus)"
                        visible: packageSearchField.text.length === 0
                        elide: Text.ElideRight
                    }
                }

                Text {
                    font.family: Theme.fontMono
                    font.pixelSize: Theme.fontSizeSmall
                    color: Theme.dim
                    text: root.filterPackages(Scanner.installedNative, root.packageListSearch).length + " / " +
                          root.filterPackages(Scanner.installedForeign, root.packageListSearch).length
                    visible: root.packageListSearch.length > 0
                }
            }

            Shortcut {
                sequence: "/"
                enabled: root.screen === "packageList" && !packageSearchField.activeFocus
                onActivated: packageSearchField.forceActiveFocus()
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: Theme.spacingNormal

                RowLayout {
                    spacing: 6
                    Rectangle {
                        width: 8; height: 8; radius: 4
                        color: Theme.cyan
                    }
                    Text {
                        font.family: Theme.fontMono
                        font.pixelSize: Theme.fontSizeNormal
                        font.bold: true
                        color: Theme.cyan
                        text: root.packageListSearch.length > 0
                            ? "PACMAN  [" + root.filterPackages(Scanner.installedNative, root.packageListSearch).length + "/" + Scanner.installedNative.length + "]"
                            : "PACMAN  [" + Scanner.installedNative.length + "]"
                    }
                }

                RowLayout {
                    spacing: 6
                    Rectangle {
                        width: 8; height: 8; radius: 4
                        color: Theme.orange
                    }
                    Text {
                        font.family: Theme.fontMono
                        font.pixelSize: Theme.fontSizeNormal
                        font.bold: true
                        color: Theme.orange
                        text: root.packageListSearch.length > 0
                            ? "AUR  [" + root.filterPackages(Scanner.installedForeign, root.packageListSearch).length + "/" + Scanner.installedForeign.length + "]"
                            : "AUR  [" + Scanner.installedForeign.length + "]"
                    }
                }

                Item { Layout.fillWidth: true }

                Text {
                    font.family: Theme.fontMono
                    font.pixelSize: Theme.fontSizeSmall
                    color: Theme.dim
                    text: "← → switch"
                }
            }

            Rectangle {
                Layout.fillWidth: true
                Layout.fillHeight: true
                color: Theme.surface
                radius: Theme.borderRadiusNormal
                border { color: Theme.border; width: 1 }
                clip: true

                RowLayout {
                    anchors.fill: parent
                    spacing: 0

                    // PACMAN column
                    Item {
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        clip: true

                        ColumnLayout {
                            anchors.fill: parent
                            spacing: 0

                            Rectangle {
                                Layout.fillWidth: true
                                height: 26
                                color: root.packageListFocus === 0 ? Theme.surfaceHover : "transparent"

                                Behavior on color {
                                    ColorAnimation { duration: Theme.animFast }
                                }

                                Text {
                                    anchors { left: parent.left; leftMargin: 10; verticalCenter: parent.verticalCenter }
                                    font.family: Theme.fontMono
                                    font.pixelSize: Theme.fontSizeSmall
                                    font.bold: true
                                    color: Theme.cyan
                                     text: root.packageListSearch.length > 0
                                    ? "PACMAN  [" + root.filterPackages(Scanner.installedNative, root.packageListSearch).length + "/" + Scanner.installedNative.length + "]"
                                    : "PACMAN  [" + Scanner.installedNative.length + "]"
                                }
                            }

                            ListView {
                                Layout.fillWidth: true
                                Layout.fillHeight: true
                                model: root.filterPackages(Scanner.installedNative, root.packageListSearch)
                                clip: true
                                focus: root.packageListFocus === 0

                                Keys.onLeftPressed: root.packageListFocus = 0
                                Keys.onRightPressed: root.packageListFocus = 1

                                delegate: Item {
                                    required property var modelData
                                    required property int index

                                    width: parent ? parent.width : 0
                                    height: 22

                                    Rectangle {
                                        anchors.fill: parent
                                        color: index % 2 === 0 ? "transparent" : Qt.rgba(1, 1, 1, 0.02)
                                    }

                                    Text {
                                        anchors { left: parent.left; leftMargin: 10; verticalCenter: parent.verticalCenter }
                                        font.family: Theme.fontMono
                                        font.pixelSize: Theme.fontSizeSmall
                                        color: Theme.fg
                                        text: modelData.name
                                    }

                                    Text {
                                        anchors { right: parent.right; rightMargin: 10; verticalCenter: parent.verticalCenter }
                                        font.family: Theme.fontMono
                                        font.pixelSize: Theme.fontSizeSmall
                                        color: Theme.dim
                                        text: modelData.version
                                        elide: Text.ElideRight
                                        maximumLineCount: 1
                                    }
                                }

                                ScrollBar.vertical: ScrollBar {
                                    policy: ScrollBar.AsNeeded
                                    active: true
                                    contentItem: Rectangle {
                                        radius: 2
                                        color: Theme.surfaceHighlight
                                        implicitWidth: 6
                                        implicitHeight: 40
                                    }
                                }
                            }
                        }
                    }

                    Rectangle {
                        width: 1
                        Layout.fillHeight: true
                        color: Theme.border
                    }

                    // AUR column
                    Item {
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        clip: true

                        ColumnLayout {
                            anchors.fill: parent
                            spacing: 0

                            Rectangle {
                                Layout.fillWidth: true
                                height: 26
                                color: root.packageListFocus === 1 ? Theme.surfaceHover : "transparent"

                                Behavior on color {
                                    ColorAnimation { duration: Theme.animFast }
                                }

                                Text {
                                    anchors { left: parent.left; leftMargin: 10; verticalCenter: parent.verticalCenter }
                                    font.family: Theme.fontMono
                                    font.pixelSize: Theme.fontSizeSmall
                                    font.bold: true
                                    color: Theme.orange
                                     text: root.packageListSearch.length > 0
                                    ? "AUR  [" + root.filterPackages(Scanner.installedForeign, root.packageListSearch).length + "/" + Scanner.installedForeign.length + "]"
                                    : "AUR  [" + Scanner.installedForeign.length + "]"
                                }
                            }

                            ListView {
                                Layout.fillWidth: true
                                Layout.fillHeight: true
                                model: root.filterPackages(Scanner.installedForeign, root.packageListSearch)
                                clip: true
                                focus: root.packageListFocus === 1

                                Keys.onLeftPressed: root.packageListFocus = 0
                                Keys.onRightPressed: root.packageListFocus = 1

                                delegate: Item {
                                    required property var modelData
                                    required property int index

                                    width: parent ? parent.width : 0
                                    height: 22

                                    Rectangle {
                                        anchors.fill: parent
                                        color: index % 2 === 0 ? "transparent" : Qt.rgba(1, 1, 1, 0.02)
                                    }

                                    Text {
                                        anchors { left: parent.left; leftMargin: 10; verticalCenter: parent.verticalCenter }
                                        font.family: Theme.fontMono
                                        font.pixelSize: Theme.fontSizeSmall
                                        color: Theme.fg
                                        text: modelData.name
                                    }

                                    Text {
                                        anchors { right: parent.right; rightMargin: 10; verticalCenter: parent.verticalCenter }
                                        font.family: Theme.fontMono
                                        font.pixelSize: Theme.fontSizeSmall
                                        color: Theme.dim
                                        text: modelData.version
                                        elide: Text.ElideRight
                                        maximumLineCount: 1
                                    }
                                }

                                ScrollBar.vertical: ScrollBar {
                                    policy: ScrollBar.AsNeeded
                                    active: true
                                    contentItem: Rectangle {
                                        radius: 2
                                        color: Theme.surfaceHighlight
                                        implicitWidth: 6
                                        implicitHeight: 40
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    // --- KeyHint Component ---
    component KeyHint: Item {
        property string label: ""
        property string text: ""
        implicitHeight: 18

        Row {
            spacing: 4

            Rectangle {
                width: keyLabel.implicitWidth + 8
                height: 16
                radius: 3
                color: Theme.surfaceHighlight

                Text {
                    id: keyLabel
                    anchors.centerIn: parent
                    font.family: Theme.fontMono
                    font.pixelSize: Theme.fontSizeSmall
                    font.bold: true
                    color: Theme.dim
                    text: parent.parent.parent.label
                }
            }

            Text {
                anchors.verticalCenter: parent.verticalCenter
                font.family: Theme.fontMono
                font.pixelSize: Theme.fontSizeSmall
                color: Theme.dim
                opacity: Theme.opacityDim
                text: parent.parent.text
            }
        }
    }
}
