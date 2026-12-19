"""Real Qt keyboard, pointer and accessibility checks, without a desktop session.

Requires PySide6. Theme's file watcher is replaced with its default tokens;
the controls and their accessibility implementations are the production files.
"""
import os
from pathlib import Path
import tempfile
import unittest

try:
    from PySide6.QtCore import QObject, QPointF, Qt, QUrl
    from PySide6.QtGui import QAccessible, QAccessibleActionInterface, QGuiApplication
    from PySide6.QtQml import QQmlComponent, QQmlEngine
    from PySide6.QtQuick import QQuickItem, QQuickWindow
    from PySide6.QtTest import QTest
    HAVE_QT = True
    QT_SKIP = ""
except ImportError as error:
    # Distinguish "not installed" from "installed but built against another Qt"
    # (a private-ABI mismatch after a system Qt update), which needs a rebuild.
    HAVE_QT = False
    QT_SKIP = f"PySide6 is unusable for offscreen UI checks: {error}"

ROOT = Path(__file__).resolve().parents[1]


@unittest.skipUnless(HAVE_QT, QT_SKIP)
class ControlsTest(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        os.environ["QT_QPA_PLATFORM"] = "offscreen"
        cls.app = QGuiApplication.instance() or QGuiApplication([])
        cls.temp = tempfile.TemporaryDirectory()
        cls.imports = Path(cls.temp.name)
        theme_dir = cls.imports / "qs/theme"
        theme_dir.mkdir(parents=True)
        (theme_dir / "qmldir").write_text("module qs.theme\nsingleton Theme 1.0 Theme.qml\n")
        theme = (ROOT / "shell/theme/Theme.qml").read_text()
        theme = theme.replace("import Quickshell\n", "").replace("import Quickshell.Io\n", "").replace("Singleton {", "QtObject {")
        start = theme.index("    FileView {")
        theme = theme[:start] + theme[theme.index("    readonly property var _c", start):]
        theme = "\n".join('    readonly property string lumenRoot: ""' if "readonly property string lumenRoot:" in line else line for line in theme.splitlines())
        (theme_dir / "Theme.qml").write_text(theme)
        services = cls.imports / "qs/services"
        services.mkdir()
        (services / "qmldir").write_text("module qs.services\nsingleton SettingsState 1.0 SettingsState.qml\n")
        (services / "SettingsState.qml").write_text('pragma Singleton\nimport QtQuick\nQtObject { property var lastArgs: []; function lumen(args) { lastArgs = args; } }')
        components = cls.imports / "qs/components"
        components.mkdir()
        declarations = ["module qs.components"]
        for source in (ROOT / "shell/components").iterdir():
            if source.suffix in (".qml", ".js"):
                (components / source.name).symlink_to(source)
            if source.suffix == ".qml":
                declarations.append(f"{source.stem} 1.0 {source.name}")
        (components / "qmldir").write_text("\n".join(declarations))

    @classmethod
    def tearDownClass(cls):
        cls.temp.cleanup()

    def setUp(self):
        self.engine = QQmlEngine()
        self.engine.addImportPath(str(self.imports))
        self.component = QQmlComponent(self.engine)
        qml = '''import QtQuick
import qs.theme
import qs.services
import qs.components as C
import "SETTINGS" as Settings
Window {
    width: 500; height: 500; visible: true
    property int moreCount: 0
    readonly property var lastPreference: SettingsState.lastArgs
    Settings.SetRow {
        objectName: "row"; width: 450; height: implicitHeight
        title: "Night light"; description: "Warmer colours at night"
        C.LSwitch { objectName: "switch"; onToggled: checked = !checked }
    }
    C.LSlider { objectName: "slider"; y:100; width:250; value:0.5; accessibleLabel:"Volume"; onMoved:v=>value=v }
    C.RoundToggle { objectName: "toggle"; y:180; label:"Wi-Fi"; onToggled: active = !active; onMore: moreCount++ }
    Settings.Button { objectName: "button"; y:280; text:"Save" }
    C.LField { objectName: "field"; y:340; width:250; placeholder:"Search files"; Component.onCompleted: input.objectName = "fieldInput" }
    C.MotionSurface { objectName: "motion"; y:400; width:200; height:50 }
    Settings.PrefSlider { objectName: "pref"; y:450; key:"test_preference"; current:50 }
}'''.replace("SETTINGS", (ROOT / "shell/modules/settings").as_uri())
        self.component.setData(qml.encode(), QUrl())
        self.assertFalse(self.component.isError(), "\n".join(e.toString() for e in self.component.errors()))
        self.window = self.component.create()
        self.assertIsNotNone(self.window)
        self.app.processEvents()

    def tearDown(self):
        self.window.close()
        self.window.deleteLater()
        self.app.processEvents()
        self.engine.deleteLater()
        self.app.processEvents()

    def item(self, name):
        return self.window.findChild(QObject, name)

    def test_switch_announces_its_row_label_and_checked_state(self):
        switch = self.item("switch")
        interface = QAccessible.queryAccessibleInterface(switch)
        self.assertEqual(interface.role(), QAccessible.Role.Switch)
        self.assertEqual(interface.text(QAccessible.Text.Name), "Night light")
        self.assertEqual(interface.text(QAccessible.Text.Description), "Warmer colours at night")
        interface.actionInterface().doAction(QAccessibleActionInterface.toggleAction())
        self.assertTrue(switch.property("checked"))
        self.assertTrue(interface.state().checked)

    def test_keyboard_switch_and_slider_endpoints(self):
        switch = self.item("switch")
        switch.forceActiveFocus()
        QTest.keyClick(self.window, Qt.Key_Space)
        self.assertTrue(switch.property("checked"))
        slider = self.item("slider")
        slider.forceActiveFocus()
        QTest.keyClick(self.window, Qt.Key_End)
        self.assertEqual(slider.property("value"), 1)
        QTest.keyClick(self.window, Qt.Key_Right)
        self.assertEqual(slider.property("value"), 1)
        QTest.keyClick(self.window, Qt.Key_Home)
        self.assertEqual(slider.property("value"), 0)

    def test_slider_accessible_range_and_actions(self):
        slider = self.item("slider")
        interface = QAccessible.queryAccessibleInterface(slider)
        self.assertEqual(interface.text(QAccessible.Text.Name), "Volume")
        value = interface.valueInterface()
        self.assertEqual((value.minimumValue(), value.maximumValue(), value.minimumStepSize()), (0, 1, 0.05))
        interface.actionInterface().doAction(QAccessibleActionInterface.increaseAction())
        self.assertAlmostEqual(slider.property("value"), 0.55)
        interface.actionInterface().doAction(QAccessibleActionInterface.decreaseAction())
        self.assertAlmostEqual(slider.property("value"), 0.5)

    def test_preference_slider_saves_keyboard_and_accessibility_changes(self):
        slider = self.item("pref")
        slider.forceActiveFocus()
        QTest.keyClick(self.window, Qt.Key_Right)
        self.assertEqual(self.window.property("lastPreference").toVariant(), ["set", "test_preference", "55"])
        QAccessible.queryAccessibleInterface(slider).actionInterface().doAction(QAccessibleActionInterface.increaseAction())
        self.assertEqual(self.window.property("lastPreference").toVariant(), ["set", "test_preference", "60"])

    def test_preference_drag_saves_only_on_release(self):
        slider = self.item("pref")
        start = slider.mapToScene(QPointF(65, 16)).toPoint()
        finish = slider.mapToScene(QPointF(195, 16)).toPoint()
        QTest.mousePress(self.window, Qt.LeftButton, pos=start)
        QTest.mouseMove(self.window, finish)
        self.assertEqual(self.window.property("lastPreference").toVariant(), [])
        QTest.mouseRelease(self.window, Qt.LeftButton, pos=finish)
        self.assertEqual(self.window.property("lastPreference").toVariant(), ["set", "test_preference", "75"])

    def test_disabled_controls_ignore_accessibility_actions(self):
        for name, action, prop, expected in (("switch", QAccessibleActionInterface.pressAction(), "checked", False),
                                              ("slider", QAccessibleActionInterface.increaseAction(), "value", 0.5)):
            item = self.item(name)
            item.setEnabled(False)
            QAccessible.queryAccessibleInterface(item).actionInterface().doAction(action)
            self.assertEqual(item.property(prop), expected)

    def test_right_click_does_not_toggle_and_more_keeps_state(self):
        toggle = self.item("toggle")
        point = toggle.mapToScene(QPointF(toggle.width() / 2, 26)).toPoint()
        QTest.mouseClick(self.window, Qt.RightButton, pos=point)
        self.assertFalse(toggle.property("active"))
        toggle.setProperty("hasMore", True)
        QTest.mouseClick(self.window, Qt.RightButton, pos=point)
        self.assertEqual(self.window.property("moreCount"), 1)
        self.assertFalse(toggle.property("active"))

    def test_busy_toggle_ignores_activation(self):
        toggle = self.item("toggle")
        toggle.setProperty("busy", True)
        QAccessible.queryAccessibleInterface(toggle).actionInterface().doAction(QAccessibleActionInterface.pressAction())
        self.assertFalse(toggle.property("active"))

    def test_text_field_and_button_have_names(self):
        field = self.item("fieldInput")
        self.assertEqual(QAccessible.queryAccessibleInterface(field).text(QAccessible.Text.Name), "Search files")
        self.assertEqual(QAccessible.queryAccessibleInterface(self.item("button")).text(QAccessible.Text.Name), "Save")

    def test_interrupted_motion_finishes_open_and_then_closes(self):
        motion = self.item("motion")
        motion.setProperty("shown", True)
        QTest.qWait(60)
        motion.setProperty("shown", False)
        QTest.qWait(20)
        motion.setProperty("shown", True)
        QTest.qWait(400)
        self.assertTrue(motion.property("retained"))
        self.assertAlmostEqual(motion.property("progress"), 1)
        motion.setProperty("shown", False)
        QTest.qWait(300)
        self.assertFalse(motion.property("retained"))


if __name__ == "__main__":
    unittest.main()
