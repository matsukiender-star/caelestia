import QtQuick
import QtQuick.Layouts
import Caelestia.Config
import qs.components
import qs.components.controls
import qs.services

// The search field over the list. Return opens the first match.
StyledRect {
    id: root

    required property NoteStore store

    signal accepted

    function focusAll(): void {
        input.forceActiveFocus();
        input.selectAll();
    }

    implicitHeight: 44
    radius: Tokens.rounding.full
    color: input.activeFocus ? Colours.tPalette.m3surfaceContainerHighest : Colours.tPalette.m3surfaceContainerHigh

    Behavior on color {
        CAnim {}
    }

    Connections {
        function onQueryChanged(): void {
            if (input.text !== root.store.query)
                input.text = root.store.query;
        }

        target: root.store
    }

    RowLayout {
        anchors.fill: parent
        anchors.leftMargin: Tokens.padding.large
        anchors.rightMargin: Tokens.padding.medium
        spacing: Tokens.spacing.small

        MaterialIcon {
            text: "search"
            fontStyle: Tokens.font.icon.medium
            color: input.activeFocus ? Colours.palette.m3primary : Colours.palette.m3onSurfaceVariant

            Behavior on color {
                CAnim {}
            }
        }

        TextInput {
            id: input

            Layout.fillWidth: true
            clip: true
            font: Tokens.font.body.medium
            color: Colours.palette.m3onSurface
            selectByMouse: true
            selectionColor: Qt.alpha(Colours.palette.m3primary, 0.4)
            selectedTextColor: color
            renderType: TextInput.NativeRendering
            onTextEdited: root.store.query = text

            Keys.onEscapePressed: root.store.query = ""
            Keys.onReturnPressed: {
                if (root.store.visibleIdx.length > 0) {
                    root.store.selectedIndex = root.store.visibleIdx[0];
                    root.accepted();
                }
            }

            StyledText {
                anchors.verticalCenter: parent.verticalCenter
                visible: input.text.length === 0
                text: qsTr("Search notes")
                font: input.font
                color: Colours.palette.m3onSurfaceVariant
            }
        }

        MaterialIcon {
            visible: root.store.query.length > 0
            text: "close"
            fontStyle: Tokens.font.icon.small
            color: Colours.palette.m3onSurfaceVariant

            CustomMouseArea {
                anchors.fill: parent
                anchors.margins: -Tokens.padding.small
                cursorShape: Qt.PointingHandCursor
                onClicked: root.store.query = ""
            }
        }
    }
}
