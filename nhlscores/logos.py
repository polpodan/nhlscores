"""NHL logos, downloaded on first launch instead of being shipped.

The logos belong to the NHL and its teams, so neither the source nor the
package contains them: the application fetches the missing ones from the NHL
CDN into its data folder, the way the plasmoid's install script did. The
NHL shield also becomes the application icon, installed in the user's icon
folder.
"""

from __future__ import annotations

import os
from pathlib import Path

from PySide6.QtCore import QObject, QStandardPaths, QUrl, Signal
from PySide6.QtNetwork import QNetworkAccessManager, QNetworkReply, QNetworkRequest

CDN = "https://assets.nhle.com/logos/nhl/svg/"
ICON_NAME = "org.dany.nhlscores"

CURRENT_TEAMS = (
    "ANA", "ARI", "BOS", "BUF", "CAR", "CBJ", "CGY", "CHI", "COL", "DAL", "DET", "EDM", "FLA",
    "LAK", "MIN", "MTL", "NJD", "NSH", "NYI", "NYR", "OTT", "PHI", "PIT", "SEA", "SJS", "STL",
    "TBL", "TOR", "UTA", "VAN", "VGK", "WPG", "WSH", "NHL",
)
# Former teams: the CDN files carry the seasons of the logo.
HISTORICAL_TEAMS = {
    "HFD": "19921993-19961997", "QUE": "19791980-19941995", "WIN": "19901991-19951996",
    "MNS": "19911992-19921993", "ATL": "19992000-20102011", "CLR": "19761977-19811982",
    "KCS": "19741975-19751976", "AFM": "19721973-19791980", "CLE": "19761977-19771978",
    "CGS": "19741975-19751976", "OAK": "19671968-19691970", "MMR": "19241925-19371938",
    "NYA": "19251926-19401941", "BRK": "19411942-19411942", "TSP": "19191920-19261927",
    "TAN": "19171918-19181919", "HAM": "19201921-19241925", "SLE": "19341935-19341935",
}
_PARALLEL = 6


def logo_directory() -> Path:
    base = QStandardPaths.writableLocation(QStandardPaths.StandardLocation.AppLocalDataLocation)
    return Path(base) / "logos"


def icon_path() -> Path:
    base = QStandardPaths.writableLocation(QStandardPaths.StandardLocation.GenericDataLocation)
    return Path(base) / "icons" / "hicolor" / "scalable" / "apps" / f"{ICON_NAME}.svg"


def _is_svg(data: bytes) -> bool:
    return b"<svg" in data[:2048] and b"<html" not in data[:2048].lower()


class LogoStore(QObject):
    """Downloads the missing logos; ``changed`` fires once new ones are saved."""

    changed = Signal()

    def __init__(self, network: QNetworkAccessManager, parent: QObject | None = None) -> None:
        super().__init__(parent)
        self._network = network
        self.directory = logo_directory()
        self._queue: list[tuple[str, str, str]] = []   # (url, file name, light copy for a missing dark)
        self._running = 0
        self._saved = 0
        # True once every logo that can be downloaded is on disk.
        self.ready = False

    def path(self, code: str, variant: str = "light") -> Path:
        return self.directory / f"{code.upper()}_{variant}.svg"

    def ensure(self) -> None:
        """Queue every logo that is not on disk yet, then the icon."""
        self.directory.mkdir(parents=True, exist_ok=True)
        for code in CURRENT_TEAMS:
            for variant in ("light", "dark"):
                if not self.path(code, variant).exists():
                    self._queue.append((f"{CDN}{code}_{variant}.svg", f"{code}_{variant}.svg", ""))
        for code, seasons in HISTORICAL_TEAMS.items():
            for variant in ("light", "dark"):
                if not self.path(code, variant).exists():
                    fallback = f"{code}_light.svg" if variant == "dark" else ""
                    self._queue.append((f"{CDN}{code}_{seasons}_{variant}.svg", f"{code}_{variant}.svg", fallback))
        self._install_icon()
        self._next()

    def _next(self) -> None:
        while self._queue and self._running < _PARALLEL:
            url, name, fallback = self._queue.pop(0)
            request = QNetworkRequest(QUrl(url))
            request.setAttribute(QNetworkRequest.Attribute.Http2AllowedAttribute, False)
            request.setTransferTimeout(30000)
            reply = self._network.get(request)
            self._running += 1
            reply.finished.connect(lambda reply=reply, name=name, fallback=fallback: self._done(reply, name, fallback))
        if not self._queue and self._running == 0:
            self._install_icon()
            if self._saved or not self.ready:
                self._saved = 0
                self.ready = True
                self.changed.emit()

    def _done(self, reply: QNetworkReply, name: str, fallback: str) -> None:
        self._running -= 1
        data = bytes(reply.readAll().data()) if reply.error() == QNetworkReply.NetworkError.NoError else b""
        reply.deleteLater()
        target = self.directory / name
        if not _is_svg(data) and fallback and (self.directory / fallback).exists():
            # Some former teams have no dark variant: reuse the light one.
            data = (self.directory / fallback).read_bytes()
        if _is_svg(data):
            self._write(target, data)
            self._saved += 1
        self._next()

    @staticmethod
    def _write(target: Path, data: bytes) -> None:
        temporary = target.with_suffix(f".tmp{os.getpid()}")
        temporary.write_bytes(data)
        temporary.replace(target)

    def _install_icon(self) -> None:
        """The NHL shield, cropped to a square, as the application icon."""
        source = self.path("NHL", "light")
        target = icon_path()
        if target.exists() or not source.exists():
            return
        svg = source.read_text(encoding="utf-8", errors="replace")
        # The shield sits in the middle of a 960 × 640 drawing.
        svg = svg.replace('viewBox="0 0 960 640"', 'viewBox="160 0 640 640"', 1)
        try:
            target.parent.mkdir(parents=True, exist_ok=True)
            self._write(target, svg.encode("utf-8"))
        except OSError:
            pass
