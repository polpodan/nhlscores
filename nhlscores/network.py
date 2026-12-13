"""Network access for QML images (logos, player headshots)."""

from __future__ import annotations

from PySide6.QtCore import QStandardPaths
from PySide6.QtNetwork import QNetworkAccessManager, QNetworkDiskCache, QNetworkRequest
from PySide6.QtQml import QQmlNetworkAccessManagerFactory


class _ImageNetworkAccessManager(QNetworkAccessManager):
    """HTTP/1.1 only, with a disk cache.

    Typing in the player search replaces the results several times a second,
    and QML cancels the headshots that were still loading. The NHL image
    server keeps sending data for those cancelled HTTP/2 streams, which Qt
    6.12 treats as a protocol error: it drops the whole connection and every
    image on it fails ("DATA on invalid stream", "Server dislikes our
    behavior"). Over HTTP/1.1 a cancelled image only closes its own
    connection.
    """

    def createRequest(self, operation, request, data=None):  # noqa: N802
        request = QNetworkRequest(request)
        request.setAttribute(QNetworkRequest.Attribute.Http2AllowedAttribute, False)
        request.setAttribute(
            QNetworkRequest.Attribute.CacheLoadControlAttribute,
            QNetworkRequest.CacheLoadControl.PreferCache,
        )
        return super().createRequest(operation, request, data)


class ImageNetworkFactory(QQmlNetworkAccessManagerFactory):
    """Called by QML, possibly from its image-loading threads."""

    def __init__(self) -> None:
        super().__init__()
        cache_root = QStandardPaths.writableLocation(QStandardPaths.StandardLocation.CacheLocation)
        self._cache_dir = f"{cache_root}/images" if cache_root else ""
        self._managers: list[QNetworkAccessManager] = []

    def create(self, parent):
        manager = _ImageNetworkAccessManager(parent)
        if self._cache_dir:
            cache = QNetworkDiskCache(manager)
            cache.setCacheDirectory(self._cache_dir)
            cache.setMaximumCacheSize(100 * 1024 * 1024)
            manager.setCache(cache)
        # Keep the Python wrapper alive as long as QML uses the manager.
        self._managers.append(manager)
        manager.destroyed.connect(lambda *_: self._forget(manager))
        return manager

    def _forget(self, manager) -> None:
        try:
            self._managers.remove(manager)
        except ValueError:
            pass
