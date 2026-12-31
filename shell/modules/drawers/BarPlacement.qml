import QtQuick
import qs.modules.bar

// Which edge the bar holds on to, and which way it stretches.
StateGroup {
    id: root

    required property BarWrapper bar

    states: [
        State {
            name: "left"
            when: root.bar.position === "left"

            AnchorChanges {
                target: root.bar
                anchors.left: root.bar.parent.left
                anchors.right: undefined
                anchors.top: root.bar.parent.top
                anchors.bottom: root.bar.parent.bottom
            }
            PropertyChanges {
                target: root.bar
                width: root.bar.implicitWidth
                height: undefined
            }
        },
        State {
            name: "right"
            when: root.bar.position === "right"

            AnchorChanges {
                target: root.bar
                anchors.left: undefined
                anchors.right: root.bar.parent.right
                anchors.top: root.bar.parent.top
                anchors.bottom: root.bar.parent.bottom
            }
            PropertyChanges {
                target: root.bar
                width: root.bar.implicitWidth
                height: undefined
            }
        },
        State {
            name: "top"
            when: root.bar.position === "top"

            AnchorChanges {
                target: root.bar
                anchors.left: root.bar.parent.left
                anchors.right: root.bar.parent.right
                anchors.top: root.bar.parent.top
                anchors.bottom: undefined
            }
            PropertyChanges {
                target: root.bar
                width: undefined
                height: root.bar.implicitHeight
            }
        },
        State {
            name: "bottom"
            when: root.bar.position === "bottom"

            AnchorChanges {
                target: root.bar
                anchors.left: root.bar.parent.left
                anchors.right: root.bar.parent.right
                anchors.top: undefined
                anchors.bottom: root.bar.parent.bottom
            }
            PropertyChanges {
                target: root.bar
                width: undefined
                height: root.bar.implicitHeight
            }
        }
    ]
}
