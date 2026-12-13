"""Interface languages.

French is the source language: every text in the code is written in French
and marked with ``qsTr()`` (QML) or ``tr()`` (Python). Each other language
is a JSON file in ``i18n/`` mapping the French text to its translation.
Texts that need a hint to be translated (abbreviations with several
meanings) are marked ``qsTr("TB", "tirs bloqués")`` and stored under the key
``"TB|tirs bloqués"``. Placeholders are ``%1``, ``%2``… in every language.
"""

from __future__ import annotations

import json
from pathlib import Path

from PySide6.QtCore import QLocale, QTranslator

# Code → name of the language in that language. "" follows the system.
LANGUAGES = {
    "fr": "Français",
    "en": "English",
    "es": "Español",
    "de": "Deutsch",
    "pt": "Português",
}
_DIRECTORY = Path(__file__).parent / "i18n"
_table: dict[str, str] = {}
_current = "fr"


def resolve(code: str) -> str:
    """The language actually used for a setting ("" means the system's)."""
    if code in LANGUAGES:
        return code
    system = QLocale.system().name().split("_")[0]
    return system if system in LANGUAGES else "en"


def load(code: str) -> str:
    """Make ``code`` (or the system language for "") the current language."""
    global _table, _current
    _current = resolve(code)
    _table = {}
    if _current != "fr":
        path = _DIRECTORY / f"{_current}.json"
        try:
            _table = json.loads(path.read_text(encoding="utf-8"))
        except (OSError, ValueError):
            _table = {}
    QLocale.setDefault(QLocale(_current))
    return _current


def current() -> str:
    return _current


def lookup(text: str, hint: str | None = None) -> str | None:
    if not _table:
        return None
    if hint:
        found = _table.get(f"{text}|{hint}")
        if found:
            return found
    return _table.get(text) or None


def tr(text: str, *args: object, hint: str | None = None) -> str:
    """Translate a French text, then fill %1, %2… with ``args``."""
    result = lookup(text, hint) or text
    for number in range(len(args), 0, -1):
        result = result.replace(f"%{number}", str(args[number - 1]))
    return result


class Translator(QTranslator):
    """Serves the current table to Qt and QML (qsTr)."""

    def translate(self, context, source, disambiguation=None, n=-1):  # noqa: ARG002
        found = lookup(source, disambiguation)
        if found and n is not None and n >= 0:
            found = found.replace("%n", str(n))
        return found  # None keeps the French source text

    def isEmpty(self) -> bool:  # noqa: N802
        return False
