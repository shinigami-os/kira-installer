import QtQuick
import TheLine.Ui

// The kit's field at the installer's size: as tall as a list row, never wider than a name needs. A secret is dots.
Field {
    height: Theme.u(42)
    width: Math.min(parent ? parent.width : 0, Theme.u(400))
}
