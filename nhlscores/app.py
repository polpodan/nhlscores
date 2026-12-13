"""Qt application entry point; layer-shell is selected before Qt creates a window."""

from __future__ import annotations

import os
import sys
from pathlib import Path

from PySide6.QtCore import QTimer, QUrl
from PySide6.QtGui import QGuiApplication, QIcon
from PySide6.QtQml import QQmlApplicationEngine, QQmlEngine
from PySide6.QtQuickControls2 import QQuickStyle

from . import i18n
from .engine import NhlEngine
from .network import ImageNetworkFactory


def main() -> int:
    if not os.environ.get("WAYLAND_DISPLAY"):
        print("NHL Scores nécessite une session Wayland (Plasma ou COSMIC).", file=sys.stderr)
        return 1

    os.environ["QT_QPA_PLATFORM"] = "wayland"
    # Do not force QT_WAYLAND_SHELL_INTEGRATION=layer-shell: that turns every
    # window, pop-ups included, into a layer surface, and LayerShellQt then
    # cannot attach the pop-ups to the bar ("Cannot attach popup of unknown
    # type"). The LayerShell.Window properties in Main.qml make only the bar a
    # layer surface; pop-ups stay xdg pop-ups placed next to it.
    os.environ.pop("QT_WAYLAND_SHELL_INTEGRATION", None)
    app = QGuiApplication([sys.argv[0]])
    # Fusion follows the palette set by Main.qml, so controls match the
    # NHL-style light and dark themes instead of the desktop style.
    if not os.environ.get("QT_QUICK_CONTROLS_STYLE"):
        QQuickStyle.setStyle("Fusion")
    app.setApplicationName("nhlscores")
    app.setApplicationDisplayName("NHL Scores")
    app.setOrganizationName("dany")
    app.setOrganizationDomain("org.dany")
    app.setQuitOnLastWindowClosed(False)
    # Matches org.dany.nhlscores.desktop: Wayland uses it as the app id, so
    # the desktop shows the NHL icon and the name from that file.
    app.setDesktopFileName("org.dany.nhlscores")
    # The icon is the NHL shield, downloaded with the logos on first launch.
    app.setWindowIcon(QIcon.fromTheme("org.dany.nhlscores"))

    # The engine reads the chosen language from the settings (i18n.load);
    # this translator then serves it to qsTr() in QML.
    translator = i18n.Translator(app)
    app.installTranslator(translator)
    engine = QQmlApplicationEngine()
    image_network = ImageNetworkFactory()
    engine.setNetworkAccessManagerFactory(image_network)
    backend = NhlEngine()
    # Keep the Python QObject alive for the full QML engine lifetime. QML
    # bindings and the screen-recreation path both retain references to it.
    backend.setParent(app)
    QQmlEngine.setObjectOwnership(backend, QQmlEngine.ObjectOwnership.CppOwnership)
    app.aboutToQuit.connect(backend.close)
    qml_path = Path(__file__).parent / "ui" / "Main.qml"

    def load_window() -> None:
        # Reinstall the context property for each root window. Recreating the
        # layer-shell surface on another output must not leave QML bindings
        # attached to the context of the deleted root.
        engine.rootContext().setContextProperty("nhlEngine", backend)
        selected_name = backend.screenName
        selected_screen = next(
            (screen for screen in app.screens() if screen.name() == selected_name),
            None,
        ) if selected_name else None
        # LayerShellQt's attached `screen` property is QScreen*, while
        # Qt.application.screens exposes QQuickScreenInfo wrappers. Supply the
        # native screen to QML as a context object before creating the layer.
        engine.rootContext().setContextProperty("targetQScreen", selected_screen)
        engine.load(QUrl.fromLocalFile(str(qml_path)))
        roots = engine.rootObjects()
        if not roots:
            app.exit(1)
            return

        window = roots[-1]
        if selected_screen is not None:
            window.setScreen(selected_screen)
        window.setProperty("visible", True)

    def recreate_window_for_screen() -> None:
        for window in engine.rootObjects():
            window.setProperty("visible", False)
            window.deleteLater()
        QTimer.singleShot(100, load_window)

    backend.screenChangeRequested.connect(recreate_window_for_screen)
    # A new language rebuilds the window: every text, date and number format
    # is evaluated again.
    backend.languageChanged.connect(recreate_window_for_screen)
    load_window()
    if not engine.rootObjects():
        return 1
    return app.exec()
