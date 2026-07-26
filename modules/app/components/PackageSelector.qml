import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import qs.config

Item {
    id: root

    property var packages: []
    property int selectedIndex: -1

    signal packageSelected(var target)

    function focusList(): void {
        packageList.forceActiveFocus()
    }

    ListView {
        id: packageList
        anchors.fill: parent
        clip: true
        focus: true
        currentIndex: 0
        reuseItems: true

        model: root.packages

        Keys.onUpPressed: {
            if (currentIndex > 0) currentIndex--
        }
        Keys.onDownPressed: {
            if (currentIndex < root.packages.length - 1) currentIndex++
        }
        Keys.onReturnPressed: {
            if (currentIndex >= 0 && currentIndex < root.packages.length) {
                handleSelection(root.packages[currentIndex])
            }
        }

        section {
            property: "category"
            criteria: ViewSection.FullString
            delegate: Item {
                width: packageList.width
                height: section === "quit" ? 12 : 24

                Rectangle {
                    anchors { left: parent.left; right: parent.right; verticalCenter: parent.verticalCenter }
                    height: 1
                    color: Theme.border
                    visible: section !== "all"
                }
            }
        }

        delegate: Item {
            required property var modelData
            required property int index

            readonly property string cat: modelData.category

            width: packageList.width
            height: cat === "quit" ? 52 : 48

            Rectangle {
                anchors.fill: parent
                anchors.leftMargin: 0
                radius: Theme.borderRadiusSmall
                color: index === packageList.currentIndex ? Theme.surfaceHover : "transparent"

                Behavior on color {
                    ColorAnimation { duration: Theme.animFast }
                }

                Rectangle {
                    anchors { left: parent.left; verticalCenter: parent.verticalCenter }
                    width: 3
                    height: index === packageList.currentIndex ? 24 : 0
                    radius: 1.5
                    color: cat === "all" ? Theme.yellow : cat === "quit" ? Theme.red : Theme.accent

                    Behavior on height {
                        NumberAnimation { duration: Theme.animFast; easing.type: Easing.OutCubic }
                    }
                }

                RowLayout {
                    anchors { left: parent.left; leftMargin: 14; right: parent.right; rightMargin: 10; verticalCenter: parent.verticalCenter }
                    spacing: 10

                    Text {
                        font.family: Theme.fontMono
                        font.pixelSize: Theme.fontSizeNormal
                        font.bold: index === packageList.currentIndex
                        color: cat === "quit" ? Theme.red : cat === "all" ? Theme.yellow : Theme.fg
                        text: {
                            if (cat === "all") return "▶  Update All Packages"
                            if (cat === "quit") return "✕  Quit"
                            const tag = modelData.source === "pacman" ? "P" : "A"
                            const tagColor = tag === "P" ? Theme.cyan : Theme.orange
                            return "<font color='" + tagColor + "'>[" + tag + "]</font>  " + modelData.name
                        }
                        textFormat: Text.RichText
                        Layout.fillWidth: true
                        elide: Text.ElideRight
                    }

                    Text {
                        font.family: Theme.fontMono
                        font.pixelSize: Theme.fontSizeSmall
                        color: Theme.dim
                        text: {
                            if (cat === "all") return root.packages.length + " packages"
                            if (cat === "quit") return "Exit without updating"
                            return "<font color='" + Theme.red + "'>" + modelData.oldVersion + "</font>  →  <font color='" + Theme.green + "'>" + modelData.newVersion + "</font>"
                        }
                        textFormat: Text.RichText
                        Layout.preferredWidth: 260
                        horizontalAlignment: Text.AlignRight
                        elide: Text.ElideRight
                    }
                }

                MouseArea {
                    anchors.fill: parent
                    hoverEnabled: true

                    onHoveredChanged: {
                        if (containsMouse && index !== packageList.currentIndex) {
                            packageList.currentIndex = index
                        }
                    }

                    onClicked: {
                        packageList.currentIndex = index
                        handleSelection(modelData)
                    }
                }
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

    function handleSelection(item: var): void {
        if (item.category === "all") {
            root.packageSelected("all")
        } else if (item.category === "quit") {
            root.packageSelected("quit")
        } else {
            root.packageSelected(item)
        }
    }
}
