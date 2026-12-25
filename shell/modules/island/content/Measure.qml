// How wide a text would like to be: its longest line, unwrapped. Cards size to
// this; asking the laid-out Text instead loops, as its answer follows its width.
import QtQuick
import qs.components

LText {
    property string of: ""
    visible: false
    text: String(of).split("\n").reduce((a, b) => b.length > a.length ? b : a, "").slice(0, 120)
    textFormat: Text.PlainText
}
