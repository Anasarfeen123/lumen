// Which course a study page is about. One dropdown instead of a wall of names.
import QtQuick
import qs.components
import qs.services

LDropdown {
    property string any: ""              // set: offers "every course" with this name
    property var detail: null            // course → a second line in the list
    width: 340
    options: (any !== "" ? [{ id: "", label: any }] : []).concat(Study.courses.map(c => ({ id: c.code, label: c.title, detail: detail ? detail(c) : "" })))
}
