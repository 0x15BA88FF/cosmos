// The delegate below declares every model property it reads as `required`,
// which is what Bound mode is for: the capture is checked at compile time
// instead of resolved through the creation context at runtime (DI-021).
pragma ComponentBehavior: Bound

import QtQuick

// A row of actions, in catalogue order.
//
// It takes the list rather than finding it, so the same row draws the island's
// actions view and would draw any other surface that wants a strip of actions —
// which is the point of the catalogue being a tree the island merely reads.
Row {
    id: root

    // IslandAction nodes, already filtered to the ones that want to be shown.
    property var actions: []

    spacing: 4

    Repeater {
        model: root.actions

        delegate: ActionButton {
            required property var modelData

            node: modelData
        }
    }
}
