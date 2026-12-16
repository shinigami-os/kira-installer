import QtQuick
import TheLine.Ui
import qs.components
import qs.services

Page {
    title: "Which *shell*?"
    sub: "What your terminal runs. It can be changed later (Settings > System on The Line, or chsh)."
    hints: [["↑↓", "move"], ["→", "go on"], ["←", "back"]]

    Choice {
        focus: true
        current: Installer.shell === "fish" ? "f" : "z"
        options: [
            { key: "z", label: "zsh", sub: "Kira's prompt, suggestions from your history, syntax colours" },
            { key: "f", label: "fish", sub: "Suggestions and colours built in, a friendlier syntax of its own" }
        ]
        onPicked: key => Installer.shell = key === "f" ? "fish" : "zsh"
    }
}
