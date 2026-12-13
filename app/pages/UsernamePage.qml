import QtQuick
import TheLine.Ui
import qs.components
import qs.services

Page {
    id: page
    title: "Who is *using* it?"
    sub: "Your account. You get sudo through the wheel group."
    typing: true
    hints: [["enter", "go on"], ["alt+←", "back"], ["esc", "leave"]]
    readonly property bool valid: /^[a-z_][a-z0-9_-]*$/.test(field.text)
    ready: valid
    notice: field.text !== "" && !valid ? "lowercase letters, numbers, _ and -, starting with a letter or _." : ""

    Entry {
        id: field
        focus: true
        text: Installer.username
        placeholder: "kira"
        invalid: field.text !== "" && !page.valid
        onTextChanged: Installer.username = text
        onAccepted: if (page.ready)
            Installer.next()
    }
}
