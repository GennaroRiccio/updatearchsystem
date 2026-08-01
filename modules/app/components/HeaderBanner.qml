import QtQuick
import QtQuick.Layouts
import qs.config

Item {
    id: root

    implicitHeight: 72

    property string title: "SYSTEM UPDATE CHECKER"
    property string subtitle: "Gennaro Riccio 2026"

    Rectangle {
        anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
        height: 2
        radius: 1
        gradient: Gradient {
            orientation: Gradient.Horizontal
            GradientStop { position: 0.0; color: Theme.accent }
            GradientStop { position: 0.5; color: Theme.cyan }
            GradientStop { position: 1.0; color: Theme.accent }
        }
    }

    RowLayout {
        anchors { left: parent.left; right: parent.right; verticalCenter: parent.verticalCenter }
        spacing: Theme.spacingNormal

        Rectangle {
            Layout.preferredWidth: 40
            Layout.preferredHeight: 40
            radius: Theme.borderRadiusNormal
            color: Theme.surfaceAlt

            Text {
                anchors.centerIn: parent
                font.family: Theme.fontMono
                font.pixelSize: Theme.fontSizeTitle
                font.bold: true
                color: Theme.accent
                text: "◈"
            }
        }

        ColumnLayout {
            Layout.fillWidth: true
            spacing: 2

            Text {
                Layout.fillWidth: true
                font.family: Theme.fontMono
                font.pixelSize: Theme.fontSizeTitle
                font.bold: true
                font.letterSpacing: 2
                color: Theme.fg
                text: root.title
            }

            Text {
                Layout.fillWidth: true
                font.family: Theme.fontMono
                font.pixelSize: Theme.fontSizeSmall
                color: Theme.dim
                text: root.subtitle
            }
        }

        Rectangle {
            Layout.preferredWidth: 24
            Layout.preferredHeight: 24
            radius: 12
            color: Theme.surfaceAlt

            Text {
                anchors.centerIn: parent
                font.family: Theme.fontMono
                font.pixelSize: Theme.fontSizeSmall
                font.bold: true
                color: Theme.accent
                text: "v1.4"
            }
        }
    }
}
