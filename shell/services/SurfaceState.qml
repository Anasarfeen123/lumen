pragma Singleton
// One transient surface at a time in this shell. Claim before dismissing the
// old owner, so its delayed close cannot release the new surface's focus.
import QtQuick
import Quickshell

Singleton {
    id: root
    property QtObject active: null
    function claim(owner) { active = owner; }
    function release(owner) { if (active === owner) active = null; }
}
