import QtQuick
import TheLine.Ui
import qs.services

// A step: what goes under the line. The shell puts the question (title, sub) above the line and the notice and the
// hints at the bottom; the page holds the choice. The parts arrive one after another, each fading in with a 4 px slide.
FocusScope {
    id: page

    property string title
    property string sub
    property bool destructive: false   // the title's lit word is what gets erased: coral, not violet
    // [key, what it does, optional function]: shown as key caps; →, ←, alt+←, enter and esc act without a function
    property var hints: [["→", "go on"], ["←", "back"], ["esc", "leave"]]
    property bool typing: false      // a text field has the keys: ← is then alt+← (global back)
    property bool ready: true        // may the user go on?
    property string notice: ""       // a coral line at the bottom, why not
    property bool wide: false        // needs the whole width: the answers column steps aside
    default property alias body: bodyHost.data

    // 0 → total ms; each part reads its own progress out of it.
    property real el: 0
    NumberAnimation on el {
        from: 0
        to: Anim.itemStart + Anim.stagger * 3 + Anim.base
        duration: Anim.d(Anim.itemStart + Anim.stagger * 3 + Anim.base)
    }
    function prog(delay) {
        return Anim.out((el - delay) / Anim.base);
    }

    Item {
        id: bodyHost
        y: (1 - opacity) * Theme.u(4)
        width: page.width
        height: page.height
        opacity: page.prog(Anim.itemStart + Anim.stagger * 2)
    }
}
