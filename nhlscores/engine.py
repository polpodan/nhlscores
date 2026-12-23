"""NHL scores client exposed to the QML interface."""

from __future__ import annotations

import json
import time
from datetime import datetime, timezone
from pathlib import Path
from typing import Any
from urllib.parse import quote

from PySide6.QtCore import (
    QDate,
    QDateTime,
    QObject,
    Property,
    QStandardPaths,
    QSettings,
    QStringListModel,
    QProcess,
    QTimer,
    QUrl,
    Signal,
    Slot,
    Qt,
)
from PySide6.QtGui import QFontDatabase
from PySide6.QtNetwork import QNetworkAccessManager, QNetworkReply, QNetworkRequest

try:
    from PySide6.QtMultimedia import QAudioOutput, QMediaPlayer
except ImportError:  # Keep score tracking usable on minimal Qt installations.
    QAudioOutput = None
    QMediaPlayer = None

from . import i18n
from .cache import JsonCache
from .i18n import current as current_language, tr
from .logos import LogoStore
from .models import (FINAL_STATES, LIVE_STATES, GameListModel, intermission_end, normalize_game, period_label,
                     period_title)


# The window is a score bar stuck to one screen edge: horizontal on the top
# or bottom edge, vertical on the left or right edge.
RIBBON_EDGES = {"top", "bottom", "left", "right"}
RIBBON_ALIGNMENTS = {"start", "center", "end"}
RIBBON_STYLES = {"original", "rds", "nhl", "espn", "sportsnet"}  # palettes in BarStyle.qml
RIBBON_LENGTH_RANGE = (30, 100)      # percent of the screen edge
RIBBON_THICKNESS_RANGE = (24, 144)   # pixels
RIBBON_GAME_WIDTH_RANGE = (80, 320)  # pixels per game, horizontal bar
RIBBON_GAME_HEIGHT_RANGE = (40, 200) # pixels per game, vertical bar

FRANCHISE_IDS = {"MTL": 1, "TOR": 5, "BOS": 6, "NYR": 10, "CHI": 11, "DET": 12, "LAK": 14, "DAL": 15, "PHI": 16,
                 "PIT": 17, "STL": 18, "BUF": 19, "VAN": 20, "CGY": 21, "NYI": 22, "NJD": 23, "WSH": 24, "EDM": 25,
                 "CAR": 26, "COL": 27, "ARI": 28, "SJS": 29, "OTT": 30, "TBL": 31, "ANA": 32, "FLA": 33, "NSH": 34,
                 "WPG": 35, "CBJ": 36, "MIN": 37, "VGK": 38, "SEA": 39, "UTA": 40}


def _number(value: Any, default: float = 0) -> float:
    try:
        return float(value) if value is not None else default
    except (TypeError, ValueError):
        return default


def skater_stats_row(stats: dict[str, Any], realtime: dict[str, Any]) -> dict[str, Any]:
    """Season statistics of a skater, from club-stats plus the realtime report."""
    return {
        "games": stats.get("gamesPlayed", 0), "goals": stats.get("goals", 0),
        "assists": stats.get("assists", 0), "points": stats.get("points", 0),
        "plusMinus": stats.get("plusMinus", 0), "pim": stats.get("penaltyMinutes", 0),
        "ppGoals": stats.get("powerPlayGoals", 0), "shGoals": stats.get("shorthandedGoals", 0),
        "gwGoals": stats.get("gameWinningGoals", 0), "shots": stats.get("shots", 0),
        "shootingPct": _number(stats.get("shootingPctg")),
        "toi": _number(stats.get("avgTimeOnIcePerGame")),
        "faceoffPct": _number(stats.get("faceoffWinPctg")),
        # Not in club-stats; None until the realtime report arrives.
        "hits": realtime.get("hits"), "blocks": realtime.get("blockedShots"),
        "giveaways": realtime.get("giveaways"), "takeaways": realtime.get("takeaways"),
    }


def goalie_stats_row(stats: dict[str, Any]) -> dict[str, Any]:
    return {
        "games": stats.get("gamesPlayed", 0), "starts": stats.get("gamesStarted", 0),
        "wins": stats.get("wins", 0), "losses": stats.get("losses", 0),
        "otLosses": stats.get("overtimeLosses", 0),
        "gaa": _number(stats.get("goalsAgainstAverage")),
        "savePct": _number(stats.get("savePercentage", stats.get("savePctg"))),
        "shutouts": stats.get("shutouts", 0), "shotsAgainst": stats.get("shotsAgainst", 0),
        "saves": stats.get("saves", 0), "goalsAgainst": stats.get("goalsAgainst", 0),
        "toi": _number(stats.get("timeOnIce")),
    }


class NhlEngine(QObject):
    """Fetch daily NHL scoreboards, keep an offline cache and publish game rows."""

    gamesChanged = Signal()
    selectedDateChanged = Signal()
    loadingChanged = Signal()
    offlineChanged = Signal()
    updatedTextChanged = Signal()
    noticeChanged = Signal()
    viewDataChanged = Signal()
    detailChanged = Signal()
    preferencesChanged = Signal()
    screenChangeRequested = Signal()
    languageChanged = Signal()
    logosChanged = Signal()
    goalScored = Signal(int, str, str, int, int, str)

    API_BASE = "https://api-web.nhle.com/v1"

    def __init__(self) -> None:
        super().__init__()
        data_dir = Path(QStandardPaths.writableLocation(QStandardPaths.StandardLocation.AppLocalDataLocation))
        self._cache = JsonCache(data_dir / "nhlscores.sqlite3")
        # Stale entries remain useful offline for a while, then are discarded.
        self._cache.prune(int(time.time()) - 14 * 86400)
        self._settings = QSettings()
        # "" follows the system language.
        self._language = self._settings.value("language", "", type=str)
        i18n.load(self._language)
        self._views: dict[str, Any] = {
            "standings": [], "leaderGroups": {}, "players": [], "playoffSeries": [],
            "playoffProjection": [],
            "teamSchedule": [], "teamSkaters": [], "teamGoalies": [],
            "teamScheduleFull": [],
            "calendarCounts": {}, "dayGames": [], "franchiseLeaders": [], "teamSummary": {},
            "franchiseLoading": False, "franchiseError": False,
            "teamHeritage": {"foundingYear": 1917, "stanleyCups": 0},
            "teamSeasonSkaters": [], "teamSeasonGoalies": [], "teamSeasonCode": "",
        }
        self._in_flight: dict[str, list[Any]] = {}
        self._theme_mode = self._settings.value("themeMode", "dark", type=str)
        if self._theme_mode not in {"dark", "light"}:
            self._theme_mode = "dark"
        self._follow_today = True
        self._search_loading = False
        self._search_error = ""
        self._leader_generation = 0
        self._franchise_generation = 0
        self._leaders_loading = False
        self._leaders_error = ""
        self._team_rosters: dict[str, dict[str, list[dict[str, Any]]]] = {}
        self._team_player_stats: dict[str, dict[int, dict[str, Any]]] = {}
        # Hits, blocked shots… by (team, season, game type), then player id.
        self._team_realtime: dict[tuple[str, str, int], dict[int, dict[str, Any]]] = {}
        self._team_current_season: dict[str, tuple[str, int]] = {}
        self._team_season_data: tuple[Any, Any, bool] | None = None
        self._team_stats_generation = 0
        self._detail: dict[str, Any] = {}
        self._player_detail: dict[str, Any] = {}
        self._favorite_teams = [str(code) for code in self._settings.value("favoriteTeams", ["MTL"], type=list) if code]
        self._selected_team = self._favorite_teams[0] if self._favorite_teams else "MTL"
        self._favorites_only = self._settings.value("favoritesOnly", False, type=bool)
        self._max_games = max(1, min(32, self._settings.value("maxGames", 10, type=int)))
        self._desktop_font_size = max(8, min(24, self._settings.value("desktopFontSize", 12, type=int)))
        self._popup_info_scale = max(60, min(120, self._settings.value("popupInfoScale", 85, type=int)))
        self._score_font_family = self._settings.value("scoreFontFamily", "", type=str)
        # Font list for the settings (thousands of families on some systems):
        # built on first use and handed to QML as a model, never as a JS array.
        self._font_model: QStringListModel | None = None
        self._font_family_set: set[str] | None = None
        self._poll_interval = max(20, min(300, self._settings.value("pollInterval", 30, type=int)))
        self._past_hours = max(0, min(60, self._settings.value("pastHours", 12, type=int)))
        self._upcoming_hours = max(0, min(120, self._settings.value("upcomingHours", 12, type=int)))
        self._goal_notifications = self._settings.value("goalNotifications", True, type=bool)
        self._notifications_all_teams = self._settings.value("notificationsAllTeams", False, type=bool)
        self._sound_teams = self._settings.value("soundTeams", [], type=list)
        self._sound_volume = max(0.0, min(1.0, self._settings.value("soundVolume", 1.0, type=float)))
        self._blink_duration = max(0, min(30, self._settings.value("blinkDuration", 10, type=int)))
        self._last_goal_scores: dict[int, tuple[int, int]] | None = None
        self._audio_output = QAudioOutput(self) if QAudioOutput else None
        self._audio_player = QMediaPlayer(self) if QMediaPlayer else None
        if self._audio_player and self._audio_output:
            self._audio_output.setVolume(self._sound_volume)
            self._audio_player.setAudioOutput(self._audio_output)
        self._leaders_limit = max(5, min(50, self._settings.value("leadersLimit", 30, type=int)))
        self._franchise_limit = max(5, min(50, self._settings.value("franchiseLeadersLimit", 10, type=int)))
        self._show_logos = self._settings.value("showTeamLogos", True, type=bool)
        self._show_upcoming_time = self._settings.value("showUpcomingTime", True, type=bool)
        self._show_overtime_suffix = self._settings.value("showOvertimeSuffix", True, type=bool)
        # Empty upcoming/final colours follow the light or dark theme.
        self._live_color = self._settings.value("liveColor", "#ef3340", type=str)
        self._upcoming_color = self._settings.value("upcomingColor", "", type=str)
        self._final_color = self._settings.value("finalColor", "", type=str)
        self._date_mode = self._settings.value("dateMode", "local", type=str)
        if self._date_mode not in {"local", "home"}:
            self._date_mode = "local"
        self._screen_name = self._settings.value("screenName", "", type=str)
        self._last_payload: dict[str, Any] | None = None
        self._load_ribbon_settings()
        self._teams = [
            {"code": code, "name": name, "logo": f"https://assets.nhle.com/logos/nhl/svg/{code}_light.svg"}
            for code, name in [
                ("ANA", "Anaheim"), ("BOS", "Boston"), ("BUF", "Buffalo"), ("CAR", "Carolina"),
                ("CBJ", "Columbus"), ("CGY", "Calgary"), ("CHI", "Chicago"), ("COL", "Colorado"),
                ("DAL", "Dallas"), ("DET", "Detroit"), ("EDM", "Edmonton"), ("FLA", "Florida"),
                ("LAK", "Los Angeles"), ("MIN", "Minnesota"), ("MTL", "Montréal"), ("NJD", "New Jersey"),
                ("NSH", "Nashville"), ("NYI", "New York Islanders"), ("NYR", "New York Rangers"),
                ("OTT", "Ottawa"), ("PHI", "Philadelphia"), ("PIT", "Pittsburgh"), ("SEA", "Seattle"),
                ("SJS", "San Jose"), ("STL", "St. Louis"), ("TBL", "Tampa Bay"), ("TOR", "Toronto"),
                ("UTA", "Utah"), ("VAN", "Vancouver"), ("VGK", "Vegas"), ("WPG", "Winnipeg"), ("WSH", "Washington"),
            ]
        ]
        self._team_heritage = {
            "ANA": (1993, 1), "ARI": (1979, 0), "BOS": (1924, 6), "BUF": (1970, 0),
            "CAR": (1979, 1), "CBJ": (2000, 0), "CGY": (1972, 1), "CHI": (1926, 6),
            "COL": (1979, 3), "DAL": (1967, 1), "DET": (1926, 11), "EDM": (1979, 5),
            "FLA": (1993, 1), "LAK": (1967, 2), "MIN": (2000, 0), "MTL": (1917, 24),
            "NJD": (1974, 3), "NSH": (1998, 0), "NYI": (1972, 4), "NYR": (1926, 4),
            "OTT": (1992, 0), "PHI": (1967, 2), "PIT": (1967, 5), "SEA": (2021, 0),
            "SJS": (1991, 0), "STL": (1967, 1), "TBL": (1992, 3), "TOR": (1917, 13),
            "UTA": (2024, 0), "VAN": (1970, 0), "VGK": (2017, 1), "WPG": (1999, 0),
            "WSH": (1974, 1),
        }
        self._games = GameListModel()
        self._network = QNetworkAccessManager(self)
        # Team logos are downloaded on first launch, not shipped.
        self._logos = LogoStore(self._network, self)
        self._logo_revision = 0
        self._logos.changed.connect(self._logos_downloaded)
        QTimer.singleShot(0, self._logos.ensure)
        self._date = QDate.currentDate()
        self._loading = False
        self._offline = False
        self._updated_text = ""
        self._notice = tr("Connexion au service NHL…")
        self._generation = 0
        self._poll = QTimer(self)
        self._poll.setSingleShot(True)
        self._poll.timeout.connect(self.refresh)
        self._detail_poll = QTimer(self)
        self._detail_poll.setInterval(20000)
        self._detail_poll.timeout.connect(self._refresh_live_game_detail)
        self._detail_visible = False
        self.refresh()

    def _get_games(self) -> QObject:
        return self._games

    games = Property(QObject, _get_games, constant=True)

    def _get_date(self) -> str:
        return self._date.toString(Qt.DateFormat.ISODate)

    selectedDate = Property(str, _get_date, notify=selectedDateChanged)

    def _get_loading(self) -> bool:
        return self._loading

    loading = Property(bool, _get_loading, notify=loadingChanged)

    def _get_offline(self) -> bool:
        return self._offline

    offline = Property(bool, _get_offline, notify=offlineChanged)

    def _get_updated_text(self) -> str:
        return self._updated_text

    updatedText = Property(str, _get_updated_text, notify=updatedTextChanged)

    def _get_notice(self) -> str:
        return self._notice

    notice = Property(str, _get_notice, notify=noticeChanged)

    @Property("QVariantList", notify=viewDataChanged)
    def standings(self) -> list[dict[str, Any]]:
        return self._views["standings"]

    @Property("QVariantMap", notify=viewDataChanged)
    def leaderGroups(self) -> dict[str, list[dict[str, Any]]]:  # noqa: N802
        return self._views["leaderGroups"]

    @Property(bool, notify=viewDataChanged)
    def leadersLoading(self) -> bool:  # noqa: N802
        return self._leaders_loading

    @Property(str, notify=viewDataChanged)
    def leadersError(self) -> str:  # noqa: N802
        return self._leaders_error

    @Property("QVariantList", notify=viewDataChanged)
    def players(self) -> list[dict[str, Any]]:
        return self._views["players"]

    @Property(bool, notify=viewDataChanged)
    def searchLoading(self) -> bool:  # noqa: N802
        return self._search_loading

    @Property(str, notify=viewDataChanged)
    def searchError(self) -> str:  # noqa: N802
        return self._search_error

    @Property("QVariantList", notify=viewDataChanged)
    def playoffSeries(self) -> list[dict[str, Any]]:  # noqa: N802
        return self._views["playoffSeries"]

    @Property("QVariantList", notify=viewDataChanged)
    def playoffProjection(self) -> list[dict[str, Any]]:  # noqa: N802
        return self._views["playoffProjection"]

    @Property("QVariantList", notify=viewDataChanged)
    def teamSchedule(self) -> list[dict[str, Any]]:  # noqa: N802
        return self._views["teamSchedule"]

    @Property("QVariantList", notify=viewDataChanged)
    def teamScheduleFull(self) -> list[dict[str, Any]]:  # noqa: N802
        return self._views["teamScheduleFull"]

    @Property("QVariantList", notify=viewDataChanged)
    def teamSkaters(self) -> list[dict[str, Any]]:  # noqa: N802
        return self._views["teamSkaters"]

    @Property("QVariantList", notify=viewDataChanged)
    def teamGoalies(self) -> list[dict[str, Any]]:  # noqa: N802
        return self._views["teamGoalies"]

    @Property("QVariantMap", notify=viewDataChanged)
    def calendarCounts(self) -> dict[str, int]:  # noqa: N802
        return self._views["calendarCounts"]

    @Property("QVariantList", notify=viewDataChanged)
    def dayGames(self) -> list[dict[str, Any]]:  # noqa: N802
        return self._views["dayGames"]

    @Property("QVariantList", notify=viewDataChanged)
    def franchiseLeaders(self) -> list[dict[str, Any]]:  # noqa: N802
        return self._views["franchiseLeaders"]

    @Property(bool, notify=viewDataChanged)
    def franchiseLoading(self) -> bool:  # noqa: N802
        return self._views["franchiseLoading"]

    @Property(bool, notify=viewDataChanged)
    def franchiseError(self) -> bool:  # noqa: N802
        return self._views["franchiseError"]

    @Property("QVariantMap", notify=viewDataChanged)
    def teamSummary(self) -> dict[str, Any]:  # noqa: N802
        return self._views["teamSummary"]

    @Property("QVariantMap", notify=viewDataChanged)
    def teamHeritage(self) -> dict[str, int]:  # noqa: N802
        return self._views["teamHeritage"]

    @Property("QVariantList", notify=viewDataChanged)
    def teamSeasonSkaters(self) -> list[dict[str, Any]]:  # noqa: N802
        return self._views["teamSeasonSkaters"]

    @Property("QVariantList", notify=viewDataChanged)
    def teamSeasonGoalies(self) -> list[dict[str, Any]]:  # noqa: N802
        return self._views["teamSeasonGoalies"]

    @Property(str, notify=viewDataChanged)
    def teamSeasonCode(self) -> str:  # noqa: N802
        return self._views["teamSeasonCode"]

    @Property("QVariantMap", notify=detailChanged)
    def detail(self) -> dict[str, Any]:
        return self._detail

    @Property("QVariantMap", notify=detailChanged)
    def playerDetail(self) -> dict[str, Any]:  # noqa: N802
        return self._player_detail

    @Property(str, notify=preferencesChanged)
    def selectedTeam(self) -> str:  # noqa: N802
        return self._selected_team

    @Property("QVariantList", notify=preferencesChanged)
    def favoriteTeams(self) -> list[str]:  # noqa: N802
        return self._favorite_teams

    @Property(bool, notify=preferencesChanged)
    def showLogos(self) -> bool:  # noqa: N802
        return self._show_logos

    @Property(bool, notify=preferencesChanged)
    def showUpcomingTime(self) -> bool:  # noqa: N802
        return self._show_upcoming_time

    @Property(bool, notify=preferencesChanged)
    def showOvertimeSuffix(self) -> bool:  # noqa: N802
        return self._show_overtime_suffix

    @Property(str, notify=preferencesChanged)
    def liveColor(self) -> str:  # noqa: N802
        return self._live_color

    @Property(str, notify=preferencesChanged)
    def upcomingColor(self) -> str:  # noqa: N802
        return self._upcoming_color

    @Property(str, notify=preferencesChanged)
    def finalColor(self) -> str:  # noqa: N802
        return self._final_color

    @Property(str, notify=preferencesChanged)
    def dateMode(self) -> str:  # noqa: N802
        return self._date_mode

    @Property(bool, notify=preferencesChanged)
    def favoritesOnly(self) -> bool:  # noqa: N802
        return self._favorites_only

    @Property(int, notify=preferencesChanged)
    def maxGames(self) -> int:  # noqa: N802
        return self._max_games

    @Property(int, notify=preferencesChanged)
    def desktopFontSize(self) -> int:  # noqa: N802
        return self._desktop_font_size

    @Property(int, notify=preferencesChanged)
    def popupInfoScale(self) -> int:  # noqa: N802
        return self._popup_info_scale

    @Property(str, notify=preferencesChanged)
    def scoreFontFamily(self) -> str:  # noqa: N802
        return self._score_font_family

    def _ensure_fonts(self) -> None:
        if self._font_model is not None:
            return
        families = sorted(QFontDatabase.families(), key=str.casefold)
        self._font_family_set = set(families)
        self._font_model = QStringListModel([tr("Système")] + families, self)

    @Property(QObject, constant=True)
    def fontFamilyModel(self) -> QObject:  # noqa: N802
        """Row 0 is the system font, then every installed family."""
        self._ensure_fonts()
        return self._font_model

    @Property(int, notify=preferencesChanged)
    def scoreFontIndex(self) -> int:  # noqa: N802
        if not self._score_font_family or self._font_model is None:
            return 0
        rows = self._font_model.match(self._font_model.index(0, 0), Qt.ItemDataRole.DisplayRole,
                                      self._score_font_family, 1, Qt.MatchFlag.MatchExactly)
        return rows[0].row() if rows else 0

    @Property(int, notify=preferencesChanged)
    def pollInterval(self) -> int:  # noqa: N802
        return self._poll_interval

    @Property(int, notify=preferencesChanged)
    def pastHours(self) -> int:  # noqa: N802
        return self._past_hours

    @Property(int, notify=preferencesChanged)
    def upcomingHours(self) -> int:  # noqa: N802
        return self._upcoming_hours

    @Property(int, notify=preferencesChanged)
    def leadersLimit(self) -> int:  # noqa: N802
        return self._leaders_limit

    @Property(int, notify=preferencesChanged)
    def franchiseLeadersLimit(self) -> int:  # noqa: N802
        return self._franchise_limit

    @Property(bool, notify=preferencesChanged)
    def goalNotifications(self) -> bool:  # noqa: N802
        return self._goal_notifications

    @Property(bool, notify=preferencesChanged)
    def notificationsAllTeams(self) -> bool:  # noqa: N802
        return self._notifications_all_teams

    @Property("QVariantList", notify=preferencesChanged)
    def soundTeams(self) -> list[str]:  # noqa: N802
        return self._sound_teams

    @Property(float, notify=preferencesChanged)
    def soundVolume(self) -> float:  # noqa: N802
        return self._sound_volume

    @Property(int, notify=preferencesChanged)
    def blinkDuration(self) -> int:  # noqa: N802
        return self._blink_duration

    @Property("QVariantList", constant=True)
    def teams(self) -> list[dict[str, Any]]:
        return self._teams

    @Property(str, constant=True)
    def logoDirectory(self) -> str:  # noqa: N802
        """Folder of the downloaded logos, as a URL ending with "/"."""
        return QUrl.fromLocalFile(str(self._logos.directory) + "/").toString()

    @Property(int, notify=logosChanged)
    def logoRevision(self) -> int:  # noqa: N802
        return self._logo_revision

    @Property(bool, notify=logosChanged)
    def logosReady(self) -> bool:  # noqa: N802
        """False during the first download: the views use the NHL CDN meanwhile."""
        return self._logos.ready

    def _logos_downloaded(self) -> None:
        self._logo_revision += 1
        self.logosChanged.emit()

    @Property(str, notify=preferencesChanged)
    def language(self) -> str:  # noqa: N802
        """Chosen language code, "" for the system language."""
        return self._language

    @Property("QVariantList", constant=True)
    def languages(self) -> list[dict[str, str]]:
        system = i18n.LANGUAGES[i18n.resolve("")]
        return [{"code": "", "name": tr("Langue du système (%1)", system)}] + [
            {"code": code, "name": name} for code, name in i18n.LANGUAGES.items()
        ]

    @Slot(str)
    def setLanguage(self, code: str) -> None:  # noqa: N802
        code = code if code in i18n.LANGUAGES else ""
        if code == self._language:
            return
        self._language = code
        self._settings.setValue("language", code)
        i18n.load(code)
        if self._font_model is not None:
            self._font_model.setData(self._font_model.index(0), tr(tr("Système")))
        # Texts built in Python (statuses, notices, details) are rebuilt.
        self._detail = {}
        self._player_detail = {}
        if self._last_payload is not None:
            self._show_payload(self._last_payload)
        self.preferencesChanged.emit()
        self.detailChanged.emit()
        self.languageChanged.emit()
        self.refresh()

    @Property(str, notify=preferencesChanged)
    def screenName(self) -> str:  # noqa: N802
        return self._screen_name

    @Property(str, notify=preferencesChanged)
    def themeMode(self) -> str:  # noqa: N802
        return self._theme_mode

    @Property(int, notify=gamesChanged)
    def gameCount(self) -> int:  # noqa: N802 - exposed QML property
        return self._games.rowCount()

    @Property(int, notify=gamesChanged)
    def liveCount(self) -> int:  # noqa: N802
        return sum(1 for game in self._games._games if game["live"])

    def _set_loading(self, value: bool) -> None:
        if self._loading != value:
            self._loading = value
            self.loadingChanged.emit()

    def _set_offline(self, value: bool) -> None:
        if self._offline != value:
            self._offline = value
            self.offlineChanged.emit()

    def _set_notice(self, value: str) -> None:
        if self._notice != value:
            self._notice = value
            self.noticeChanged.emit()

    def _set_updated_text(self, value: str) -> None:
        if self._updated_text != value:
            self._updated_text = value
            self.updatedTextChanged.emit()

    def _show_payload(self, payload: dict[str, Any]) -> None:
        raw_games = payload.get("games")
        if not isinstance(raw_games, list):
            raise ValueError(tr("La réponse NHL ne contient pas de liste de matchs."))
        self._last_payload = payload
        ordered = sorted(
            (game for game in raw_games if isinstance(game, dict)),
            key=lambda game: (game.get("startTimeUTC", ""), int(game.get("id", 0))),
        )
        games = [normalize_game(game) for game in ordered]
        if self._date == QDate.currentDate():
            now = datetime.now(timezone.utc).timestamp()
            start_limit = now - self._past_hours * 3600
            end_limit = now + self._upcoming_hours * 3600
            filtered = []
            for game in games:
                if not game["startTime"]:
                    filtered.append(game)
                    continue
                try:
                    timestamp = datetime.fromisoformat(game["startTime"].replace("Z", "+00:00")).timestamp()
                    if start_limit <= timestamp <= end_limit or game["live"]:
                        filtered.append(game)
                except ValueError:
                    continue
            games = filtered
        if not self._show_overtime_suffix:
            for game in games:
                if game["gameState"] in FINAL_STATES:
                    game["periodText"] = ""
        favorites = set(self._favorite_teams)
        for game in games:
            game["favorite"] = game["awayCode"] in favorites or game["homeCode"] in favorites
        if self._favorites_only and favorites:
            games = [g for g in games if g["favorite"]]
        # Day by day, games of favourite teams come first; each group keeps
        # its start-time order (the sort is stable).
        games.sort(key=lambda game: (self._local_day(game), not game["favorite"]))
        self._games.replace(games[:self._max_games])
        self.gamesChanged.emit()

    @staticmethod
    def _local_day(game: dict[str, Any]) -> str:
        try:
            start = datetime.fromisoformat(str(game.get("startTime", "")).replace("Z", "+00:00"))
            return start.astimezone().date().isoformat()
        except ValueError:
            return ""

    def _cache_key(self) -> str:
        return f"scoreboard:{self._date.toString(Qt.DateFormat.ISODate)}"

    def _restore_cache(self, now: int) -> tuple[dict[str, Any] | None, bool]:
        entry = self._cache.get_any(self._cache_key())
        if not entry:
            return None, False
        payload, stored_at, expires_at = entry
        self._show_payload(payload)
        self._remember_goal_scores(payload)
        self._set_updated_text(QDateTime.fromSecsSinceEpoch(stored_at).toLocalTime().toString("HH:mm"))
        fresh = expires_at > now
        if fresh:
            self._set_notice(tr("Données en cache · actualisation…"))
        else:
            self._set_notice(tr("Dernières données enregistrées · actualisation…"))
        return payload, fresh

    @Slot()
    def refresh(self) -> None:
        # Keep following the current day when the widget stays open past midnight.
        if self._follow_today and self._date != QDate.currentDate():
            self._date = QDate.currentDate()
            self.selectedDateChanged.emit()
        self._generation += 1
        generation = self._generation
        now = int(time.time())
        payload, fresh = self._restore_cache(now)
        if fresh:
            self._set_offline(False)
        if payload is None:
            self._set_notice(tr("Chargement des matchs…"))
        self._set_loading(True)
        self._poll.stop()

        if self._date == QDate.currentDate():
            self._refresh_time_window(generation)
            return

        url = QUrl(f"{self.API_BASE}/score/{self._date.toString(Qt.DateFormat.ISODate)}")
        request = QNetworkRequest(url)
        request.setHeader(QNetworkRequest.KnownHeaders.UserAgentHeader, "NHL Scores desktop widget")
        request.setRawHeader(b"Accept", b"application/json")
        request.setTransferTimeout(15000)
        reply = self._network.get(request)
        reply.setProperty("requestGeneration", generation)
        reply.finished.connect(lambda r=reply, g=generation: self._handle_reply(r, g))

    def _refresh_time_window(self, generation: int) -> None:
        now_local = QDateTime.currentDateTime()
        start_local = now_local.addSecs(-self._past_hours * 3600)
        end_local = now_local.addSecs(self._upcoming_hours * 3600)
        dates = []
        date = start_local.date()
        while date <= end_local.date():
            dates.append(date.toString(Qt.DateFormat.ISODate))
            date = date.addDays(1)
        requested_dates = set(dates)
        payloads: dict[str, dict[str, Any]] = {}
        failed: set[str] = set()
        start_epoch = datetime.now(timezone.utc).timestamp() - self._past_hours * 3600
        end_epoch = datetime.now(timezone.utc).timestamp() + self._upcoming_hours * 3600

        def completed(iso_date, data, error, stale):
            if generation != self._generation:
                return
            if data:
                if iso_date == QDate.currentDate().toString(Qt.DateFormat.ISODate):
                    games = data.get("games") or []
                elif "gameWeek" in data:
                    games = next((item.get("games", []) for item in data.get("gameWeek", []) if item.get("date") == iso_date), [])
                else:
                    games = data.get("games") or []
                payloads[iso_date] = {"games": games}
            if error:
                failed.add(iso_date)
            # A stale cached response precedes the network reply.
            if not (stale and error is None):
                requested_dates.discard(iso_date)
            if requested_dates:
                return

            games_by_id = {}
            for payload in payloads.values():
                for game in payload.get("games", []):
                    try:
                        timestamp = datetime.fromisoformat((game.get("startTimeUTC") or "").replace("Z", "+00:00")).timestamp()
                    except (TypeError, ValueError):
                        continue
                    state = str(game.get("gameState") or "").upper()
                    if start_epoch <= timestamp <= end_epoch or state in LIVE_STATES:
                        games_by_id[str(game.get("id", ""))] = game
            aggregate = {"games": list(games_by_id.values())}
            self._process_goal_changes(aggregate)
            self._show_payload(aggregate)
            current_time = int(time.time())
            live = any(g.get("gameState", "").upper() in LIVE_STATES for g in aggregate["games"])
            self._cache.put(self._cache_key(), aggregate, current_time, 25 if live else 90)
            self._set_loading(False)
            self._set_offline(bool(failed))
            self._set_updated_text(QDateTime.currentDateTime().toString("HH:mm"))
            self._set_notice(tr("Hors ligne · dernières données en cache") if failed else (tr("Scores en direct") if live else tr("Matchs dans la fenêtre choisie")))
            self._schedule_poll(min(self._poll_interval, 30) if live else self._poll_interval)

        today = QDate.currentDate().toString(Qt.DateFormat.ISODate)
        for iso_date in dates:
            endpoint = "score" if iso_date <= today else "schedule"
            ttl = 25 if iso_date == today else 1800
            self._request_json(f"{self.API_BASE}/{endpoint}/{iso_date}", f"window:{endpoint}:{iso_date}", ttl,
                               lambda data, error, stale, date_key=iso_date: completed(date_key, data, error, stale))

    def _handle_reply(self, reply: QNetworkReply, generation: int) -> None:
        reply.deleteLater()
        if generation != self._generation:
            return
        self._set_loading(False)

        try:
            status_code = reply.attribute(QNetworkRequest.Attribute.HttpStatusCodeAttribute)
            if reply.error() != QNetworkReply.NetworkError.NoError:
                raise RuntimeError(reply.errorString())
            if status_code and int(status_code) >= 400:
                raise RuntimeError(f"HTTP {status_code}")
            payload = json.loads(bytes(reply.readAll()))
            self._process_goal_changes(payload)
            self._show_payload(payload)
        except (RuntimeError, ValueError, TypeError, json.JSONDecodeError) as error:
            entry = self._cache.get_any(self._cache_key())
            if entry:
                payload, stored_at, _expires_at = entry
                try:
                    self._show_payload(payload)
                    self._set_updated_text(QDateTime.fromSecsSinceEpoch(stored_at).toLocalTime().toString("HH:mm"))
                    self._set_offline(True)
                    self._set_notice(tr("Hors ligne · affichage des dernières données sauvegardées"))
                except (ValueError, TypeError):
                    self._show_payload({"games": []})
                    self._set_offline(True)
                    self._set_notice(tr("Données en cache illisibles"))
            else:
                self._show_payload({"games": []})
                self._set_offline(True)
                self._set_notice(tr("Impossible de charger les matchs · %1", error))
            self._schedule_poll(90)
            return

        now = int(time.time())
        live = any(game["live"] for game in self._games._games)
        ttl = 25 if live else 180
        self._cache.put(self._cache_key(), payload, now, ttl)
        self._set_offline(False)
        self._set_updated_text(QDateTime.currentDateTime().toString("HH:mm"))
        self._set_notice(tr("Scores en direct") if live else tr("Calendrier et résultats du jour"))
        self._schedule_poll(min(self._poll_interval, 30) if live else self._poll_interval)

    def _schedule_poll(self, seconds: int) -> None:
        self._poll.start(seconds * 1000)

    @staticmethod
    def _score_snapshot(payload: dict[str, Any]) -> dict[int, tuple[int, int, str, str, str, str]]:
        result = {}
        for game in payload.get("games", []) if isinstance(payload.get("games"), list) else []:
            if not isinstance(game, dict):
                continue
            try:
                game_id = int(game.get("id") or 0)
                away, home = game.get("awayTeam") or {}, game.get("homeTeam") or {}
                result[game_id] = (int(away.get("score") or 0), int(home.get("score") or 0),
                                   str(away.get("abbrev") or ""), str(home.get("abbrev") or ""),
                                   str(game.get("gameState") or "").upper(),
                                   normalize_game(game).get("lastScorer", ""))
            except (TypeError, ValueError):
                continue
        return result

    def _remember_goal_scores(self, payload: dict[str, Any]) -> None:
        self._last_goal_scores = {gid: (row[0], row[1]) for gid, row in self._score_snapshot(payload).items()}

    def _process_goal_changes(self, payload: dict[str, Any]) -> None:
        current = self._score_snapshot(payload)
        previous = self._last_goal_scores
        self._last_goal_scores = {gid: (row[0], row[1]) for gid, row in current.items()}
        if previous is None:
            return
        for game_id, (away_score, home_score, away, home, state, scorer) in current.items():
            old_away, old_home = previous.get(game_id, (away_score, home_score))
            if state not in LIVE_STATES:
                continue
            if away_score > old_away:
                self._report_goal(game_id, away, home, away_score, home_score, scorer)
            if home_score > old_home:
                self._report_goal(game_id, home, away, home_score, away_score, scorer)

    def _report_goal(self, game_id: int, team: str, opponent: str, team_score: int, opponent_score: int,
                     scorer: str = "") -> None:
        self.goalScored.emit(game_id, team, opponent, team_score, opponent_score, scorer)
        favorites = set(self._favorite_teams)
        involved = team in favorites or opponent in favorites
        notify = self._goal_notifications and (self._notifications_all_teams or involved)
        if notify:
            logo = self._logos.path(team, "light")
            body = f"{team} {team_score} – {opponent_score} {opponent}"
            if scorer:
                body = f"{scorer}\n{body}"
            arguments = ["--app-name=NHL Scores", "--expire-time=6000", "--hint=string:desktop-entry:org.dany.nhlscores"]
            if logo.exists():
                arguments.append(f"--icon={logo}")
            QProcess.startDetached("notify-send", arguments + [tr("🚨 But de %1!", team), body])
        if team in self._sound_teams:
            self._play_goal_sound(team)

    def _play_goal_sound(self, team: str) -> None:
        if not self._audio_player or not self._audio_output:
            return
        sound_path = Path(__file__).parent / "sounds" / f"{team.lower()}.mp3"
        if not sound_path.exists():
            sound_path = Path(__file__).parent / "sounds" / "siren.wav"
        self._audio_output.setVolume(self._sound_volume)
        self._audio_player.setSource(QUrl.fromLocalFile(str(sound_path)))
        self._audio_player.play()

    @Slot()
    def previewGoalSound(self) -> None:  # noqa: N802
        self._play_goal_sound(self._sound_teams[0] if self._sound_teams else "")

    def _request_json(self, url: str, cache_key: str, ttl: int, callback) -> None:
        now = int(time.time())
        entry = self._cache.get_any(cache_key)
        stale_payload = None
        if entry:
            stale_payload, stored_at, expires_at = entry
            if expires_at > now:
                callback(stale_payload, None, False)
                return
            callback(stale_payload, None, True)

        # Several views often ask for the same resource at once (standings,
        # team schedule…): share one network reply between them.
        waiting = self._in_flight.get(url)
        if waiting is not None:
            waiting.append((callback, stale_payload, cache_key, ttl))
            return
        self._in_flight[url] = [(callback, stale_payload, cache_key, ttl)]

        request = QNetworkRequest(QUrl(url))
        request.setHeader(QNetworkRequest.KnownHeaders.UserAgentHeader, "NHL Scores desktop widget")
        request.setRawHeader(b"Accept", b"application/json")
        request.setTransferTimeout(15000)
        reply = self._network.get(request)

        def finish() -> None:
            reply.deleteLater()
            listeners = self._in_flight.pop(url, [])
            try:
                if reply.error() != QNetworkReply.NetworkError.NoError:
                    raise RuntimeError(reply.errorString())
                code = reply.attribute(QNetworkRequest.Attribute.HttpStatusCodeAttribute)
                if code and int(code) >= 400:
                    raise RuntimeError(f"HTTP {code}")
                payload = json.loads(bytes(reply.readAll()))
            except (RuntimeError, ValueError, TypeError, json.JSONDecodeError) as error:
                for listener, stale, _key, _ttl in listeners:
                    listener(stale, error, True)
                return
            stored = set()
            for listener, _stale, key, lifetime in listeners:
                if key not in stored:
                    self._cache.put(key, payload, int(time.time()), lifetime)
                    stored.add(key)
                listener(payload, None, False)

        reply.finished.connect(finish)

    def _set_view(self, key: str, rows: Any) -> None:
        self._views[key] = rows
        self.viewDataChanged.emit()

    @Slot()
    def loadStandings(self) -> None:  # noqa: N802
        self._request_json(
            f"{self.API_BASE}/standings/now", "standings:now", 600,
            lambda data, error, stale: self._standings_result(data, error, stale),
        )

    def _standings_result(self, data, error, stale) -> None:
        if data and isinstance(data.get("standings"), list):
            rows = []
            for row in data["standings"]:
                code = self._abbrev(row.get("teamAbbrev"))
                rows.append({
                    "code": code,
                    "name": self._name(row.get("teamCommonName")) or self._name(row.get("placeName")) or code,
                    "logo": f"https://assets.nhle.com/logos/nhl/svg/{code}_light.svg",
                    "games": row.get("gamesPlayed", 0), "wins": row.get("wins", 0),
                    "losses": row.get("losses", 0), "ot": row.get("otLosses", 0),
                    "fullName": self._name(row.get("teamName")) or code,
                    "pointPctg": row.get("pointPctg", 0),
                    "points": row.get("points", 0), "division": self._name(row.get("divisionName", "")).replace(" Division", ""),
                    "conference": self._name(row.get("conferenceName", "")),
                    "streak": f"{row.get('streakCode') or ''}{row.get('streakCount') or ''}",
                    "city": self._name(row.get("placeName")) or self._name(row.get("teamCommonName")) or code,
                    "goalFor": row.get("goalFor", 0), "goalAgainst": row.get("goalAgainst", 0),
                    "shootoutWins": row.get("shootoutWins", 0), "shootoutLosses": row.get("shootoutLosses", 0),
                    "homeWins": row.get("homeWins", 0), "homeLosses": row.get("homeLosses", 0),
                    "homeOtLosses": row.get("homeOtLosses", 0), "roadWins": row.get("roadWins", 0),
                    "roadLosses": row.get("roadLosses", 0), "roadOtLosses": row.get("roadOtLosses", 0),
                    "l10Wins": row.get("l10Wins", 0), "l10Losses": row.get("l10Losses", 0),
                    "l10OtLosses": row.get("l10OtLosses", 0), "clinch": row.get("clinchIndicator", ""),
                    "divisionRank": row.get("divisionSequence", 0) or 0, "wildcardRank": row.get("wildcardSequence", 0) or 0,
                    "regulationWins": row.get("regulationWins", 0),
                    "regulationPlusOtWins": row.get("regulationPlusOtWins", 0),
                })
            rows.sort(key=self._standings_sort_key)
            for rank, row in enumerate(rows, start=1):
                row["rank"] = rank
            self._set_view("standings", rows)
            self._compute_playoff_projection(rows)
            selected = next((row for row in rows if row["code"] == self._selected_team), {})
            self._set_view("teamSummary", selected)
            self._set_notice(tr("Classement en cache") if stale else tr("Classement actualisé"))
        elif error:
            self._set_notice(tr("Classement indisponible · %1", error))

    @staticmethod
    def _standings_sort_key(row: dict[str, Any]) -> tuple[Any, ...]:
        goal_diff = int(row.get("goalFor", 0) or 0) - int(row.get("goalAgainst", 0) or 0)
        return (
            -int(row.get("points", 0) or 0), int(row.get("games", 0) or 0),
            -int(row.get("regulationWins", 0) or 0),
            -int(row.get("regulationPlusOtWins", 0) or 0),
            -int(row.get("wins", 0) or 0), -goal_diff, str(row.get("code", "")),
        )

    def _compute_playoff_projection(self, rows: list[dict[str, Any]]) -> None:
        divisions = {
            "Atlantic": "Eastern", "Metropolitan": "Eastern",
            "Central": "Western", "Pacific": "Western",
        }
        conferences: dict[str, dict[str, list[dict[str, Any]]]] = {"Eastern": {}, "Western": {}}
        for row in rows:
            division = str(row.get("division") or "")
            conference = divisions.get(division, str(row.get("conference") or ""))
            if conference not in conferences or not division:
                continue
            conferences[conference].setdefault(division, []).append(row)
        projection = []
        for conference, grouped in conferences.items():
            ordered_divisions = sorted(grouped.values(), key=lambda items: items[0]["division"])
            if len(ordered_divisions) != 2 or any(len(group) < 3 for group in ordered_divisions):
                continue
            ranked = [sorted(group, key=self._standings_sort_key) for group in ordered_divisions]
            winners = [group[0] for group in ranked]
            wildcard_candidates = [row for row in rows
                                   if divisions.get(str(row.get("division") or ""), row.get("conference")) == conference
                                   and row not in [team for group in ranked for team in group[:3]]]
            wildcards = sorted(wildcard_candidates, key=self._standings_sort_key)[:2]
            if len(wildcards) < 2:
                continue
            better_winner, other_winner = sorted(winners, key=self._standings_sort_key)
            matchups = [
                (better_winner, wildcards[1], "1", "WC2"),
                (other_winner, wildcards[0], "1", "WC1"),
                (ranked[0][1], ranked[0][2], "2", "3"),
                (ranked[1][1], ranked[1][2], "2", "3"),
            ]
            for index, (top, bottom, top_seed, bottom_seed) in enumerate(matchups):
                projection.append({
                    "letter": f"{conference[0]}P{index + 1}", "round": 1,
                    "conference": conference, "topTeam": top["code"], "topWins": 0,
                    "bottomTeam": bottom["code"], "bottomWins": 0,
                    "topSeed": top_seed, "bottomSeed": bottom_seed,
                    "state": "Projection",
                })
        for conference in ("Western", "Eastern"):
            for index in range(4):
                projection.append({"letter": f"{conference[0]}P{index + 1}", "round": 2,
                                   "conference": conference, "topTeam": "", "topWins": 0,
                                   "bottomTeam": "", "bottomWins": 0, "state": "Projection"})
            projection.append({"letter": f"{conference[0]}P", "round": 3, "conference": conference,
                               "topTeam": "", "topWins": 0, "bottomTeam": "", "bottomWins": 0,
                               "state": "Projection"})
        projection.append({"letter": "SC", "round": 4, "conference": "Coupe Stanley",
                           "topTeam": "", "topWins": 0, "bottomTeam": "", "bottomWins": 0,
                           "state": "Projection"})
        self._set_view("playoffProjection", projection)

    @Slot()
    def loadPlayoffProjection(self) -> None:  # noqa: N802
        if not self._views["standings"]:
            self.loadStandings()
        else:
            self._compute_playoff_projection(self._views["standings"])

    @Slot(str, int, bool, str)
    def loadAllLeaders(self, season: str, season_type: int, rookies: bool, position: str) -> None:  # noqa: N802
        self._leader_generation += 1
        generation = self._leader_generation
        self._leaders_loading = True
        self._leaders_error = ""
        keys = {
            "skaterPoints": ("skater", "points"), "skaterGoals": ("skater", "goals"),
            "skaterAssists": ("skater", "assists"), "skaterPim": ("skater", "penaltyMins"),
            "goalieWins": ("goalie", "wins"), "goalieShutouts": ("goalie", "shutouts"),
            "goalieGaa": ("goalie", "goalsAgainstAverage"), "goalieSavePct": ("goalie", "savePctg"),
        }
        self._views["leaderGroups"] = {key: [] for key in keys}
        self.viewDataChanged.emit()
        pending = len(keys)
        any_position = position in {"F", "D"}
        limit = min(250, self._leaders_limit * 5) if any_position else self._leaders_limit
        if season == "current":
            today = QDate.currentDate()
            start = today.year() if today.month() >= 10 else today.year() - 1
            season_path = f"{start}{start + 1}"
            path = "current" if season_type == 2 and not rookies else f"{season_path}/{season_type}"
        else:
            season_path = season
            path = f"{season}/{season_type}"

        def complete(key, rows, error, stale=False):
            nonlocal pending
            if generation != self._leader_generation:
                return
            groups = dict(self._views["leaderGroups"])
            groups[key] = rows
            self._views["leaderGroups"] = groups
            if error and not self._leaders_error:
                self._leaders_error = str(error)
            # An expired cache entry is published before its network refresh;
            # count that request only when its network response is final.
            if not stale or error:
                pending -= 1
            if pending <= 0:
                self._leaders_loading = False
                self._set_notice(self._leaders_error or tr("Meneurs actualisés"))
            self.viewDataChanged.emit()

        for key, (kind, category) in keys.items():
            if (kind == "skater" and position == "G") or (kind == "goalie" and position in {"F", "D"}):
                complete(key, [], None)
                continue
            cache_key = f"leaders:{kind}:{season}:{season_type}:{category}:{rookies}:{position}:{limit}"
            if rookies:
                # The leaders endpoint ignores isRookie: ask the stats service.
                self._request_rookie_leaders(kind, category, season_path, season_type, position, cache_key,
                                             lambda rows, error, stale, group=key: complete(group, rows, error, stale))
                continue
            url = f"{self.API_BASE}/{kind}-stats-leaders/{path}?limit={limit}&categories={quote(category)}"

            def done(data, error, stale, *, group=key, stat=category, player_kind=kind):
                rows = []
                if data:
                    values = data.get(stat) or data.get("leaders") or []
                    for row in values:
                        position_code = row.get("positionCode") or row.get("position") or ""
                        if player_kind == "skater" and position == "D" and position_code != "D":
                            continue
                        if player_kind == "skater" and position == "F" and position_code not in {"C", "L", "R"}:
                            continue
                        first = self._name(row.get("firstName"))
                        last = self._name(row.get("lastName"))
                        rows.append({
                            "id": row.get("id") or row.get("playerId", 0),
                            "name": (first + " " + last).strip(),
                            "team": self._abbrev(row.get("teamAbbrev")),
                            "position": position_code,
                            "value": row.get("value", row.get(stat, 0)),
                            "active": bool(row.get("active", row.get("isActive", False))),
                            "headshot": row.get("headshot", ""),
                            "number": row.get("sweaterNumber", ""),
                            "category": stat,
                        })
                complete(group, rows[:self._leaders_limit], error, stale)

            self._request_json(url, cache_key, 900, done)

    # Leaders-endpoint category → (stats-service field, sort direction).
    _ROOKIE_FIELDS = {
        "points": ("points", "DESC"), "goals": ("goals", "DESC"), "assists": ("assists", "DESC"),
        "penaltyMins": ("penaltyMinutes", "DESC"), "wins": ("wins", "DESC"), "shutouts": ("shutouts", "DESC"),
        "goalsAgainstAverage": ("goalsAgainstAverage", "ASC"), "savePctg": ("savePct", "DESC"),
    }

    def _request_rookie_leaders(self, kind, category, season_id, season_type, position, cache_key, finish) -> None:
        field, direction = self._ROOKIE_FIELDS[category]
        # The stats service only accepts this exact shape: conditions in
        # alphabetical order, quoted values, a season range and a sort ending on
        # playerId. It refuses "not a defenseman" and a minimum of games, so
        # those are applied below, on a longer list.
        conditions = [f"gameTypeId={season_type}", 'isRookie="1"']
        if position == "D":
            conditions.append('positionCode="D"')
        conditions += [f"seasonId<={season_id}", f"seasonId>={season_id}"]
        minimum_games = 5 if category in {"goalsAgainstAverage", "savePctg"} else 0
        sort = json.dumps([{"property": field, "direction": direction}, {"property": "playerId", "direction": "ASC"}],
                          separators=(",", ":"))
        url = (f"https://api.nhle.com/stats/rest/en/{kind}/summary?isAggregate=false&isGame=false"
               f"&sort={quote(sort)}&start=0&limit=100&cayenneExp={quote(' and '.join(conditions))}")

        def done(data, error, stale):
            rows = []
            for row in (data or {}).get("data", []) or []:
                if position == "F" and row.get("positionCode") == "D":
                    continue
                if int(row.get("gamesPlayed") or 0) < minimum_games:
                    continue
                player_id = row.get("playerId", 0)
                teams = str(row.get("teamAbbrevs") or "").split(",")
                rows.append({
                    "id": player_id,
                    "name": row.get("skaterFullName") or row.get("goalieFullName") or "",
                    "team": teams[-1].strip(),
                    "position": row.get("positionCode") or ("G" if kind == "goalie" else ""),
                    "value": row.get(field, 0),
                    "active": True,
                    "headshot": f"https://assets.nhle.com/mugs/nhl/latest/{player_id}.png" if player_id else "",
                    "number": "",
                    "category": category,
                })
            finish(rows[:self._leaders_limit], error, stale)

        self._request_json(url, cache_key + ":stats", 900, done)

    @Slot(str)
    def searchPlayers(self, query: str) -> None:  # noqa: N802
        query = query.strip()
        generation = getattr(self, "_search_generation", 0) + 1
        self._search_generation = generation
        self._search_loading = len(query) >= 2
        self._search_error = ""
        if len(query) < 2:
            self._set_view("players", [])
            return
        self.viewDataChanged.emit()
        url = f"https://search.d3.nhle.com/api/v1/search/player?q={quote(query)}&culture=en-US&limit=20"
        key = "players:search:" + query.casefold()

        def done(data, error, stale):
            if generation != self._search_generation:
                return
            source = data if isinstance(data, list) else (data or {}).get("players", [])
            rows = []
            for row in source or []:
                name = row.get("name") or row.get("fullName") or row.get("skaterFullName") or row.get("goalieFullName")
                if not name:
                    name = (self._name(row.get("firstName")) + " " + self._name(row.get("lastName"))).strip()
                code = self._abbrev(row.get("teamAbbrev") or row.get("currentTeamAbbrev") or row.get("teamAbbrevs"))
                try:
                    player_id = int(row.get("playerId") or row.get("id") or 0)
                except (TypeError, ValueError):
                    player_id = 0
                rows.append({
                    "id": player_id, "name": name,
                    "team": code or self._abbrev(row.get("lastTeamAbbrev")),
                    "position": row.get("positionCode") or row.get("position", ""),
                    # The search service has no photo; NHL.com serves the latest one by id.
                    "headshot": row.get("headshot") or row.get("playerImage")
                    or (f"https://assets.nhle.com/mugs/nhl/latest/{player_id}.png" if player_id else ""),
                    "active": bool(row.get("active", row.get("isActive", True))),
                    "number": row.get("sweaterNumber") or "",
                    "birthCountry": row.get("birthCountry") or "",
                })
            if rows:
                self._publish_player_search(rows, error, stale)
                return
            # The public search index occasionally omits active roster members.
            # Fall back to the NHL stats catalogue for skaters and goalies.
            catalog_rows: dict[str, list[dict[str, Any]]] = {}
            pending_endpoints = {"skater", "goalie"}
            def fallback_done(endpoint, payload, fallback_error, fallback_stale):
                if generation != self._search_generation:
                    return
                if payload and isinstance(payload.get("data"), list):
                    catalog_rows[endpoint] = payload["data"]
                if not (fallback_stale and fallback_error is None):
                    pending_endpoints.discard(endpoint)
                if pending_endpoints:
                    return
                results = []
                seen = set()
                for player in (row for group in catalog_rows.values() for row in group):
                    pid = player.get("playerId", 0)
                    if not pid or str(pid) in seen:
                        continue
                    seen.add(str(pid))
                    is_goalie = bool(player.get("goalieFullName"))
                    name = player.get("goalieFullName") if is_goalie else player.get("skaterFullName")
                    name = self._name(name) or (self._name(player.get("firstName")) + " " + self._name(player.get("lastName"))).strip()
                    results.append({
                        "number": "", "birthCountry": "",
                        "id": int(pid), "name": name,
                        "team": self._abbrev(player.get("teamAbbrev") or player.get("teamAbbrevs")),
                        "position": "G" if is_goalie else player.get("positionCode", ""),
                        "headshot": player.get("headshot") or player.get("playerImage", ""),
                        "active": bool(player.get("active", True)),
                    })
                self._publish_player_search(results, fallback_error or error, stale or fallback_stale)
            for endpoint, name_key in (("skater", "skaterFullName"), ("goalie", "goalieFullName")):
                cayenne = quote(f"{name_key} like '%{query}%'", safe="")
                fallback_url = f"https://api.nhle.com/stats/rest/en/{endpoint}/summary?isAggregate=true&isGame=false&limit=20&cayenneExp={cayenne}"
                self._request_json(fallback_url, f"players:catalog:{endpoint}:{query.casefold()}", 3600,
                                   lambda payload, fallback_error, fallback_stale, source=endpoint:
                                   fallback_done(source, payload, fallback_error, fallback_stale))

        self._request_json(url, key, 3600, done)

    def _publish_player_search(self, rows, error, stale) -> None:
        self._search_loading = False
        self._search_error = str(error or "") if not rows else ""
        self._set_view("players", rows)
        if rows:
            self._set_notice((tr("Recherche chargée depuis le cache") + " · " if stale else "") + tr("%1 joueurs trouvés", len(rows)))
        else:
            self._set_notice(str(error) if error else tr("Aucun joueur trouvé"))

    @Slot()
    def loadPlayoffs(self) -> None:  # noqa: N802
        # The bracket endpoint is keyed by the calendar year of the playoffs,
        # i.e. the year the season ends. Before they start, show last spring's.
        today = QDate.currentDate()
        season_end = today.year() + 1 if today.month() >= 9 else today.year()
        self._load_playoff_year(season_end, allow_fallback=True)

    @Property(int, notify=viewDataChanged)
    def playoffYear(self) -> int:  # noqa: N802
        return int(self._views.get("playoffYear", 0) or 0)

    def _load_playoff_year(self, year: int, allow_fallback: bool) -> None:
        conference_by_letter = {**{letter: "E" for letter in "ABCDIJM"}, **{letter: "W" for letter in "EFGHKLN"}, "O": "F"}

        def done(data, error, stale):
            rows = []
            if data and isinstance(data.get("series"), list):
                for row in data["series"]:
                    top = row.get("topSeedTeam") or {}
                    bottom = row.get("bottomSeedTeam") or {}
                    letter = str(row.get("seriesLetter", ""))
                    top_wins = int(row.get("topSeedWins") or 0)
                    bottom_wins = int(row.get("bottomSeedWins") or 0)
                    rows.append({
                        "letter": letter, "round": int(row.get("playoffRound") or 0),
                        "conference": conference_by_letter.get(letter, ""),
                        "title": self._name(row.get("seriesTitle")),
                        "topTeam": self._abbrev(top.get("abbrev")), "topWins": top_wins,
                        "topName": self._name(top.get("commonName")) or self._name(top.get("name")),
                        "topSeed": str(row.get("topSeedRankAbbrev") or ""),
                        "bottomTeam": self._abbrev(bottom.get("abbrev")), "bottomWins": bottom_wins,
                        "bottomName": self._name(bottom.get("commonName")) or self._name(bottom.get("name")),
                        "bottomSeed": str(row.get("bottomSeedRankAbbrev") or ""),
                        "state": tr("Terminée") if max(top_wins, bottom_wins) >= 4 else "",
                    })
            if not rows and allow_fallback and not (stale and error is None):
                self._load_playoff_year(year - 1, allow_fallback=False)
                return
            if rows or not (stale and error is None):
                self._views["playoffYear"] = year if rows else 0
                self._set_view("playoffSeries", rows)
                self._set_notice(tr("Séries chargées depuis le cache") if stale and rows else
                                 (tr("Séries actualisées") if rows else tr("Le tableau des séries n’est pas encore publié")))

        self._request_json(f"{self.API_BASE}/playoff-bracket/{year}", f"playoffs:{year}", 3600, done)

    @Slot(int, int)
    def loadCalendarMonth(self, year: int, month: int) -> None:  # noqa: N802
        """Load the NHL schedule week data covering a calendar month (month is 1-based)."""
        first = QDate(year, month, 1)
        if not first.isValid():
            return
        generation = getattr(self, "_calendar_generation", 0) + 1
        self._calendar_generation = generation
        days = first.daysInMonth()
        requests = [first.addDays(offset).toString(Qt.DateFormat.ISODate)
                    for offset in range(0, days, 7)]
        counts: dict[str, int] = {}
        pending = set(requests)
        def done(request_date, data, error, stale):
            if generation != self._calendar_generation:
                return
            if data and isinstance(data.get("gameWeek"), list):
                for day in data["gameWeek"]:
                    day_iso = day.get("date", "")
                    try:
                        day_date = QDate.fromString(day_iso, Qt.DateFormat.ISODate)
                        if day_date.year() == first.year() and day_date.month() == first.month():
                            counts[day_iso] = int(day.get("numberOfGames", len(day.get("games") or [])))
                    except (TypeError, ValueError):
                        pass
            # Expired cache data arrives before the network reply. Keep each
            # date pending until a fresh response or a final request error.
            if not (stale and error is None):
                pending.discard(request_date)
            if not pending and generation == self._calendar_generation:
                self._set_view("calendarCounts", counts)
        for iso in requests:
            self._request_json(f"{self.API_BASE}/schedule/{iso}", f"schedule:{iso}", 1800,
                               lambda data, error, stale, date=iso: done(date, data, error, stale))

    @Slot(str)
    def loadDay(self, iso_date: str) -> None:  # noqa: N802
        date = QDate.fromString(iso_date, Qt.DateFormat.ISODate)
        if not date.isValid():
            return
        endpoint = "schedule" if date > QDate.currentDate() else "score"
        def done(data, error, stale):
            games = []
            if data:
                if endpoint == "score":
                    games = data.get("games") or []
                else:
                    games = next((d.get("games", []) for d in data.get("gameWeek", []) if d.get("date") == iso_date), [])
            rows = [normalize_game(g) for g in games if isinstance(g, dict)]
            self._set_view("dayGames", rows)
            self._set_notice(tr("Matchs du jour chargés") if rows else (str(error) if error else tr("Aucun match à cette date")))
        self._request_json(f"{self.API_BASE}/{endpoint}/{iso_date}", f"{endpoint}:{iso_date}", 180, done)

    @Slot(str, str, bool, int, int, bool, str)
    def loadFranchiseLeaders(self, team: str, category: str = "points", goalies: bool = False, season_type: int = 2, limit: int = 10, active_only: bool = False, position: str = "all") -> None:  # noqa: N802
        # "NHL": career totals with every team, kept by the records site in
        # rows without a franchise.
        fid = "null" if team.upper() == "NHL" else FRANCHISE_IDS.get(team.upper())
        if not fid:
            self._set_view("franchiseLeaders", [])
            return
        # The stats service no longer answers all-time queries (HTTP 400); the
        # NHL records site does, with a table for each kind of player.
        filters = [f"franchiseId={fid}"]
        if goalies:
            table = "goalie-career-stats"
            filters.append(f"gameTypeId={season_type}")
        else:
            table = "skater-career-scoring-" + ("playoffs" if season_type == 3 else "regular-season")
        if active_only:
            filters.append("activePlayer=true")
        if position == "D":
            filters.append("positionCode='D'")
        elif position == "F":
            filters.append("positionCode in ('C','L','R')")
        url = (f"https://records.nhl.com/site/api/{table}?cayenneExp={quote(' and '.join(filters))}"
               f"&sort={quote(category)}&dir=DESC&limit={max(1, min(limit, 100))}")
        key = f"records:{team}:{table}:{category}:{season_type}:{limit}:{active_only}:{position}"
        self._franchise_generation += 1
        generation = self._franchise_generation
        self._views["franchiseError"] = False
        self._views["franchiseLoading"] = True
        self._set_view("franchiseLeaders", [])

        def done(data, error, stale):
            if generation != self._franchise_generation:
                return
            rows = []
            for row in (data or {}).get("data") or []:
                name = f"{row.get('firstName') or ''} {row.get('lastName') or ''}".strip()
                rows.append({"id": row.get("playerId") or 0, "name": name, "position": row.get("positionCode") or "",
                             "value": row.get(category) or 0, "team": team,
                             "teams": [code.strip() for code in str(row.get("teamAbbrevs") or "").split(",") if code.strip()],
                             "active": bool(row.get("activePlayer"))})
            # An expired cache entry comes first (stale, no error), then the network reply.
            self._views["franchiseLoading"] = bool(stale and not error)
            self._views["franchiseError"] = bool(error)
            self._set_view("franchiseLeaders", rows)
            self._set_notice(tr("Records de franchise chargés depuis le cache") if stale else (tr("Records de franchise actualisés") if rows else str(error or tr("Aucun record disponible"))))
        self._request_json(url, key, 3600, done)

    @Slot(str)
    def openTeam(self, code: str) -> None:  # noqa: N802
        code = code.strip().upper()
        if len(code) != 3:
            return
        self._selected_team = code
        self._team_stats_generation += 1
        founding_year, cups = self._team_heritage.get(code, (1917, 0))
        self._set_view("teamHeritage", {"foundingYear": founding_year, "stanleyCups": cups})
        self.preferencesChanged.emit()
        self.loadStandings()
        self._request_json(
            f"{self.API_BASE}/club-schedule-season/{code}/now", f"team-schedule:{code}", 900,
            lambda data, error, stale: self._team_schedule_result(code, data, error, stale),
        )
        self._request_json(
            f"{self.API_BASE}/club-stats/{code}/now", f"team-stats:{code}", 3600,
            lambda data, error, stale: self._team_stats_result(code, data, error, stale),
        )
        self._request_json(
            f"{self.API_BASE}/roster/{code}/current", f"team-roster:{code}", 3600,
            lambda data, error, stale: self._team_roster_result(code, data, error, stale),
        )

    @Slot(str, int, int)
    def loadTeamStats(self, team: str, start_year: int, season_type: int) -> None:  # noqa: N802
        code = team.strip().upper()
        self._team_stats_generation += 1
        generation = self._team_stats_generation
        self._set_view("teamSeasonSkaters", [])
        self._set_view("teamSeasonGoalies", [])
        season = f"{start_year}{start_year + 1}"
        # NHL endpoint expects the historic franchise abbreviation for relocations.
        historic = code
        transitions = {"CAR": [(1997, "HFD")], "COL": [(1995, "QUE")], "ARI": [(1996, "WIN")],
                       "DAL": [(1993, "MNS")], "WPG": [(2011, "ATL")], "CGY": [(1980, "AFM")],
                       "NJD": [(1982, "CLR"), (1976, "KCS")]}
        transition = transitions.get(code)
        if transition:
            for transition_year, old_code in transition:
                if start_year < transition_year:
                    historic = old_code
        self._views["teamSeasonCode"] = historic
        key = (code, season, season_type)
        self._team_season_data = None

        def stats_result(data, error, stale):
            if generation != self._team_stats_generation:
                return
            self._team_season_data = (data, error, stale)
            self._team_historical_stats_result(key, generation)

        self._request_json(
            f"{self.API_BASE}/club-stats/{historic}/{season}/{season_type}",
            f"team-stats:{historic}:{season}:{season_type}", 86400, stats_result,
        )
        self._request_team_realtime(code, season, season_type,
                                    lambda: self._team_historical_stats_result(key, generation))

    def _team_historical_stats_result(self, key: tuple[str, str, int], generation: int) -> None:
        if generation != self._team_stats_generation or not self._team_season_data:
            return
        data, error, stale = self._team_season_data
        realtime = self._team_realtime.get(key, {})
        skaters, goalies = [], []
        if data:
            for row in data.get("skaters", []):
                first, last = self._name(row.get("firstName")), self._name(row.get("lastName"))
                player_id = int(row.get("playerId") or 0)
                skaters.append({"id": player_id, "name": f"{first} {last}".strip(),
                                "position": row.get("positionCode", "?"), "headshot": row.get("headshot", ""),
                                **skater_stats_row(row, realtime.get(player_id, {}))})
            for row in data.get("goalies", []):
                first, last = self._name(row.get("firstName")), self._name(row.get("lastName"))
                goalies.append({"id": int(row.get("playerId") or 0), "name": f"{first} {last}".strip(),
                                "headshot": row.get("headshot", ""), **goalie_stats_row(row)})
        skaters.sort(key=lambda p: (-p["points"], -p["goals"], p["name"]))
        goalies.sort(key=lambda p: (-p["wins"], p["name"]))
        self._set_view("teamSeasonSkaters", skaters)
        self._set_view("teamSeasonGoalies", goalies)
        if error:
            self._set_notice(tr("Statistiques de saison indisponibles · %1", error))
        elif stale:
            self._set_notice(tr("Statistiques de saison chargées depuis le cache"))

    def _team_schedule_result(self, code, data, error, stale) -> None:
        rows = []
        if data and isinstance(data.get("games"), list):
            rows = [normalize_game(game) for game in data["games"] if isinstance(game, dict)]
            rows.sort(key=lambda game: game["startTime"])
            self._set_view("teamScheduleFull", rows)
            previous = [game for game in rows if game["gameState"] in FINAL_STATES]
            upcoming = [game for game in rows if game["gameState"] in {"FUT", "PRE"}]
            rows = previous[-5:] + upcoming[:1]
        self._set_view("teamSchedule", rows)

    def _team_roster_result(self, code, data, error, stale) -> None:
        if not data or code != self._selected_team:
            return
        self._team_rosters[code] = {
            "skaters": (data.get("forwards") or []) + (data.get("defensemen") or []),
            "goalies": data.get("goalies") or [],
        }
        self._publish_team_players(code)

    def _team_stats_result(self, code, data, error, stale) -> None:
        if code != self._selected_team:
            return
        self._team_player_stats[code] = {}
        for group in (data or {}).get("skaters", []), (data or {}).get("goalies", []):
            for row in group:
                try:
                    player_id = int(row.get("playerId") or 0)
                except (TypeError, ValueError):
                    continue
                if player_id:
                    self._team_player_stats[code][player_id] = row
        season, game_type = str((data or {}).get("season") or ""), int((data or {}).get("gameType") or 2)
        if season:
            self._team_current_season[code] = (season, game_type)
            self._request_team_realtime(code, season, game_type, lambda: (
                code == self._selected_team and self._publish_team_players(code)))
        self._publish_team_players(code)

    def _request_team_realtime(self, code: str, season: str, game_type: int, done) -> None:
        """Hits, blocked shots, giveaways and takeaways, missing from club-stats."""
        franchise = FRANCHISE_IDS.get(code)
        if not franchise or not season:
            return
        # The stats API only accepts this exact shape: a season range and a
        # sort ending on playerId.
        sort = json.dumps([{"property": "hits", "direction": "DESC"}, {"property": "playerId", "direction": "ASC"}],
                          separators=(",", ":"))
        cayenne = f"franchiseId={franchise} and gameTypeId={game_type} and seasonId<={season} and seasonId>={season}"
        url = (f"https://api.nhle.com/stats/rest/en/skater/realtime?isAggregate=false&isGame=false"
               f"&sort={quote(sort)}&start=0&limit=100&cayenneExp={quote(cayenne)}")

        def result(data, error, stale):
            rows = {}
            for row in (data or {}).get("data") or []:
                try:
                    player_id = int(row.get("playerId") or 0)
                except (TypeError, ValueError):
                    continue
                if player_id:
                    rows[player_id] = row
            if rows or not error:
                self._team_realtime[(code, season, game_type)] = rows
                done()

        self._request_json(url, f"team-realtime:{code}:{season}:{game_type}", 3600, result)

    def _publish_team_players(self, code: str) -> None:
        roster = self._team_rosters.get(code, {"skaters": [], "goalies": []})
        stats_by_id = self._team_player_stats.get(code, {})
        season = self._team_current_season.get(code)
        realtime = self._team_realtime.get((code, *season), {}) if season else {}

        def identity(player):
            try:
                player_id = int(player.get("id") or player.get("playerId") or 0)
            except (TypeError, ValueError):
                player_id = 0
            first = self._name(player.get("firstName"))
            last = self._name(player.get("lastName"))
            return player_id, (first + " " + last).strip()

        skaters = []
        for player in roster["skaters"]:
            player_id, name = identity(player)
            stats = stats_by_id.get(player_id, {})
            skaters.append({
                "id": player_id, "name": name,
                "position": player.get("positionCode", ""),
                "number": player.get("sweaterNumber", ""), "headshot": player.get("headshot", ""),
                **skater_stats_row(stats, realtime.get(player_id, {})),
            })
        skaters.sort(key=lambda p: (-int(p["points"] or 0), -int(p["goals"] or 0), p["name"]))

        goalies = []
        for player in roster["goalies"]:
            player_id, name = identity(player)
            stats = stats_by_id.get(player_id, {})
            goalies.append({
                "id": player_id, "name": name,
                "number": player.get("sweaterNumber", ""), "headshot": player.get("headshot", ""),
                **goalie_stats_row(stats),
            })
        goalies.sort(key=lambda p: (-int(p["games"] or 0), p["name"]))

        self._set_view("teamSkaters", skaters)
        self._set_view("teamGoalies", goalies)

    @Slot(int)
    def openGame(self, game_id: int) -> None:  # noqa: N802
        self._detail_poll.stop()
        self._detail = {"loading": True, "gameId": game_id}
        self.detailChanged.emit()
        self._request_game_detail(game_id)

    def _request_game_detail(self, game_id: int) -> None:
        url = f"{self.API_BASE}/gamecenter/{game_id}/landing"
        self._request_json(
            url, f"game-landing:{game_id}", 20,
            lambda data, error, stale: self._game_detail_result(data, error, stale, game_id),
        )
        self._request_json(
            f"{self.API_BASE}/gamecenter/{game_id}/boxscore", f"game-boxscore:{game_id}", 20,
            lambda data, error, stale: self._game_boxscore_result(data, error, stale, game_id),
        )
        self._request_json(
            f"{self.API_BASE}/gamecenter/{game_id}/right-rail", f"game-right-rail:{game_id}", 300,
            lambda data, error, stale: self._game_right_rail_result(data, error, stale, game_id),
        )

    def _refresh_live_game_detail(self) -> None:
        game_id = int(self._detail.get("gameId", 0) or 0)
        if game_id and self._detail.get("gameState") in LIVE_STATES:
            self._request_game_detail(game_id)

    @Slot(bool)
    def setGameDetailVisible(self, visible: bool) -> None:  # noqa: N802
        self._detail_visible = bool(visible)
        if self._detail_visible and self._detail.get("gameState") in LIVE_STATES:
            self._detail_poll.start()
        else:
            self._detail_poll.stop()

    def _game_detail_result(self, data, error, stale, requested_id: int) -> None:
        if self._detail.get("gameId") != requested_id:
            return
        if data:
            previous = self._detail
            away = data.get("awayTeam") or {}
            home = data.get("homeTeam") or {}
            goals = data.get("summary", {}).get("scoring", []) or data.get("scoring", []) or []
            events = []
            for period in goals:
                for goal in period.get("goals", []) if isinstance(period, dict) else []:
                    scorer = self._name(goal.get("name")) or self._name(goal.get("lastName"))
                    descriptor = goal.get("periodDescriptor") or period.get("periodDescriptor") or {}
                    event_period = period_label(descriptor.get("number"), descriptor.get("periodType"))
                    event_period_title = period_title(descriptor.get("number"), descriptor.get("periodType"))
                    assist_players = []
                    for assist in goal.get("assists", []) or []:
                        if not isinstance(assist, dict):
                            continue
                        assist_name = self._name(assist.get("name")) or (self._name(assist.get("firstName")) + " " + self._name(assist.get("lastName"))).strip()
                        assist_players.append({"id": assist.get("playerId", 0), "name": assist_name,
                                               "assistsToDate": assist.get("assistsToDate", -1)})
                    events.append({
                        "id": goal.get("playerId") or goal.get("scorerId", 0),
                        "period": event_period, "periodTitle": event_period_title,
                        "time": goal.get("timeInPeriod", ""), "team": self._abbrev(goal.get("teamAbbrev")),
                        "scorer": scorer, "strength": goal.get("strength", ""),
                        "ppg": str(goal.get("strength", "")).lower() == "pp",
                        "shg": str(goal.get("strength", "")).lower() == "sh",
                        "en": goal.get("goalModifier") == "empty-net" or goal.get("emptyNet") is True,
                        "goalsToDate": goal.get("goalsToDate", -1),
                        "assistPlayers": assist_players,
                        "assists": ", ".join(row["name"] for row in assist_players if row["name"]),
                        "highlightId": goal.get("highlightClip", goal.get("highlightId", 0)),
                        "highlightUrl": goal.get("highlightClipSharingUrlFr") or goal.get("highlightClipSharingUrl") or "",
                        "shotType": self._shot_type(goal.get("shotType")),
                        "headshot": goal.get("headshot", ""),
                        "awayScore": goal.get("awayScore", ""), "homeScore": goal.get("homeScore", ""),
                    })
            summary = data.get("summary") or {}
            penalties = []
            for period in summary.get("penalties", []) or []:
                for penalty in period.get("penalties", []) if isinstance(period, dict) else []:
                    descriptor = penalty.get("periodDescriptor") or period.get("periodDescriptor") or {}
                    event_period = period_label(descriptor.get("number"), descriptor.get("periodType"))
                    event_period_title = period_title(descriptor.get("number"), descriptor.get("periodType"))
                    committed = penalty.get("committedByPlayer") or {}
                    player_name = self._name(committed.get("name")) or (self._name(committed.get("firstName")) + " " + self._name(committed.get("lastName"))).strip()
                    drawn = penalty.get("drawnBy") or {}
                    drawn_name = self._name(drawn.get("name")) or (self._name(drawn.get("firstName")) + " " + self._name(drawn.get("lastName"))).strip()
                    penalties.append({
                        "period": event_period, "periodTitle": event_period_title,
                        "time": penalty.get("timeInPeriod", ""),
                        "team": self._abbrev(penalty.get("teamAbbrev")),
                        "id": committed.get("playerId", 0), "number": committed.get("sweaterNumber", 0),
                        "player": player_name or self._name(penalty.get("committedBy") or penalty.get("playerName") or penalty.get("name")),
                        "drawnBy": drawn_name,
                        "minutes": penalty.get("duration", penalty.get("minutes", 0)),
                        "reason": self._penalty_description(penalty.get("descKey", penalty.get("type", tr("Pénalité")))),
                        "type": penalty.get("type", ""),
                    })
            stars = []
            for star in summary.get("threeStars", []) or []:
                stars.append({
                    "rank": star.get("star", star.get("rank", len(stars) + 1)),
                    "id": star.get("playerId", 0),
                    "name": self._name(star.get("name")) or (self._name(star.get("firstName")) + " " + self._name(star.get("lastName"))).strip(),
                    "team": self._abbrev(star.get("teamAbbrev")),
                    "position": star.get("position", ""), "toi": star.get("toi", ""),
                    "goals": star.get("goals", 0), "assists": star.get("assists", 0), "points": star.get("points", 0),
                })
            matchup = data.get("matchup") or {}
            comparison = []
            raw_comparison = matchup.get("teamComparison") or []
            if isinstance(raw_comparison, list):
                comparison = [{
                    "label": row.get("label", ""),
                    "away": row.get("awayValue", 0),
                    "home": row.get("homeValue", 0),
                } for row in raw_comparison if isinstance(row, dict)]

            leaders_by_side = {"away": [], "home": []}
            skater_comparison = matchup.get("skaterComparison") or {}
            leaders_context = str(skater_comparison.get("contextLabel") or "")
            raw_leaders = skater_comparison.get("leaders") or []
            for row in raw_leaders:
                if not isinstance(row, dict):
                    continue
                category = str(row.get("category", "")).lower()
                for side in ("away", "home"):
                    entry = row.get(side + "Leader") or {}
                    if not entry:
                        continue
                    leaders_by_side[side].append({
                        "id": entry.get("playerId", 0),
                        "name": self._name(entry.get("name")),
                        "category": category,
                        "value": entry.get("value", "—"),
                    })

            goalie_comparison = matchup.get("goalieComparison") or {}
            probable_goalies = {}
            for side in ("away", "home"):
                team_data = goalie_comparison.get(side + "Team") or {}
                entries = team_data.get("leaders") or []
                goalie = entries[0] if entries else {}
                record = goalie.get("record", "—") if goalie else "—"
                if isinstance(record, dict):
                    record = "-".join(str(record.get(key, 0)) for key in ("wins", "losses", "otLosses")
                                      if key in record)
                probable_goalies[side] = ({
                    "id": goalie.get("playerId", 0),
                    "name": self._name(goalie.get("name")),
                    "record": record or "—",
                    "gaa": goalie.get("gaa", goalie.get("goalsAgainstAverage", "—")),
                    "savePct": goalie.get("savePctg", goalie.get("savePercentage", "—")),
                } if goalie else {})
            descriptor = data.get("periodDescriptor") or {}
            clock = data.get("clock") or {}
            state = str(data.get("gameState", "")).upper()
            # Right-rail and boxscore replies may arrive first: keep what they added.
            preserved = {key: value for key, value in previous.items()
                         if key in {"linescore", "linescoreTotals", "playoffSeries", "playoffWins",
                                    "rightRailError"}} if previous.get("gameId") == requested_id else {}
            penalty_box = {}
            ice = (summary.get("iceSurface") or {}) if isinstance(summary, dict) else {}
            for side in ("away", "home"):
                box = []
                for item in ((ice.get(side + "Team") or {}).get("penaltyBox") or []):
                    if not isinstance(item, dict):
                        continue
                    box.append({
                        "name": self._name(item.get("name")) or (self._name(item.get("firstName")) + " " + self._name(item.get("lastName"))).strip(),
                        "number": item.get("sweaterNumber", ""),
                        "time": item.get("timeRemaining") or item.get("timeLeft") or "",
                    })
                penalty_box[side] = box
            self._detail = {
                **preserved,
                "loading": False, "gameId": data.get("id", self._detail.get("gameId", 0)),
                "away": self._abbrev(away.get("abbrev")), "home": self._abbrev(home.get("abbrev")),
                "awayName": self._name(away.get("commonName")) or self._name(away.get("name")),
                "homeName": self._name(home.get("commonName")) or self._name(home.get("name")),
                "awayPlace": self._name(away.get("placeName")), "homePlace": self._name(home.get("placeName")),
                "awayRecord": str(away.get("record") or ""), "homeRecord": str(home.get("record") or ""),
                "awayLogo": away.get("logo", ""), "homeLogo": home.get("logo", ""),
                "awayScore": away.get("score", 0), "homeScore": home.get("score", 0),
                "venue": self._name(data.get("venue")), "gameState": state,
                "venueLocation": self._name(data.get("venueLocation")),
                "startTime": data.get("startTimeUTC", ""),
                "gameType": int(data.get("gameType") or 2),
                "situationCode": str(data.get("situationCode", "1551")),
                "period": descriptor.get("number", 0),
                "periodType": descriptor.get("periodType", "REG"),
                "periodLabel": period_label(descriptor.get("number"), descriptor.get("periodType")),
                "periodTitle": period_title(descriptor.get("number"), descriptor.get("periodType")),
                "lastPeriodType": str((data.get("gameOutcome") or {}).get("lastPeriodType") or ""),
                "clock": clock.get("timeRemaining", ""),
                "intermission": bool(clock.get("inIntermission")),
                "intermissionEnd": intermission_end(clock) if clock.get("inIntermission") else 0.0,
                "penaltyBoxAway": penalty_box.get("away", []), "penaltyBoxHome": penalty_box.get("home", []),
                "events": events, "penalties": penalties, "stars": stars,
                "seasonSeries": [normalize_game(g) for g in matchup.get("seasonSeries", []) if isinstance(g, dict)]
                                or previous.get("seasonSeries", []),
                "teamSeasonStats": matchup.get("teamSeasonStats", {}),
                "teamComparison": comparison or previous.get("teamComparison", []),
                "awayLeaders": leaders_by_side["away"], "homeLeaders": leaders_by_side["home"],
                "leadersContext": leaders_context,
                "awayGoalie": probable_goalies["away"], "homeGoalie": probable_goalies["home"],
                "matchStats": previous.get("matchStats", []) or [{
                    "key": "sog", "label": tr("Tirs au but"), "away": away.get("sog", 0), "home": home.get("sog", 0),
                }],
                "seriesWins": previous.get("seriesWins", {}),
                "awaySog": away.get("sog", 0), "homeSog": home.get("sog", 0),
                "boxscore": previous.get("boxscore", []),
                "boxscoreError": previous.get("boxscoreError", ""),
                "offline": stale,
            }
            if self._detail_visible and self._detail.get("gameState") in LIVE_STATES:
                self._detail_poll.start()
            else:
                self._detail_poll.stop()
        else:
            self._detail = {"loading": False, "error": str(error or tr("Détails indisponibles"))}
        self.detailChanged.emit()

    def _game_right_rail_result(self, data, error, stale, requested_id: int) -> None:
        if self._detail.get("gameId") != requested_id:
            return
        comparison = []
        stats = (data or {}).get("teamSeasonStats") or {}
        away_stats = stats.get("awayTeam") or {}
        home_stats = stats.get("homeTeam") or {}
        for key, label in (("ppPctg", tr("Avantage numérique")), ("pkPctg", tr("Infériorité numérique")),
                           ("faceoffWinningPctg", tr("Mises au jeu")),
                           ("goalsForPerGamePlayed", tr("Buts marqués / match")),
                           ("goalsAgainstPerGamePlayed", tr("Buts alloués / match"))):
            left = away_stats.get(key, 0)
            right = home_stats.get(key, 0)
            if key == "faceoffWinningPctg":
                left = away_stats.get("faceoffWinningPctg", away_stats.get("faceoffWinPctg", left))
                right = home_stats.get("faceoffWinningPctg", home_stats.get("faceoffWinPctg", right))
            comparison.append({"key": key, "label": label, "away": left, "home": right})
        if not away_stats and not home_stats:
            comparison = self._detail.get("teamComparison", [])
        series_wins = (data or {}).get("seasonSeriesWins") or {}
        update: dict[str, Any] = {"teamComparison": comparison, "seriesWins": series_wins,
                                  "rightRailError": str(error or ""),
                                  "offline": bool(self._detail.get("offline") or stale)}
        if data:
            # Period-by-period goals and shots, as in NHL.com's Gamecenter.
            linescore = data.get("linescore") or {}
            shots = {self._period_key(row): row for row in data.get("shotsByPeriod") or [] if isinstance(row, dict)}
            periods = []
            for row in linescore.get("byPeriod") or []:
                if not isinstance(row, dict):
                    continue
                descriptor = row.get("periodDescriptor") or {}
                shot_row = shots.get(self._period_key(row), {})
                periods.append({
                    "label": period_label(descriptor.get("number"), descriptor.get("periodType")),
                    "away": row.get("away", 0), "home": row.get("home", 0),
                    "awayShots": shot_row.get("away", ""), "homeShots": shot_row.get("home", ""),
                })
            totals = linescore.get("totals") or {}
            update["linescore"] = periods
            update["linescoreTotals"] = {"away": totals.get("away", ""), "home": totals.get("home", "")}

            # Team game stats live in right-rail (the boxscore no longer has them).
            stat_labels = {
                "sog": tr("Tirs au but"), "faceoffWinningPctg": tr("Mises au jeu"), "powerPlay": tr("Avantages numériques"),
                "pim": tr("Minutes de pénalité"), "hits": tr("Mises en échec"), "blockedShots": tr("Tirs bloqués"),
                "giveaways": tr("Revirements"), "takeaways": tr("Récupérations"),
            }
            team_stats = []
            for stat in data.get("teamGameStats") or []:
                key = stat.get("category", "") if isinstance(stat, dict) else ""
                if key in stat_labels:
                    team_stats.append({"key": key, "label": stat_labels[key],
                                       "away": stat.get("awayValue", "—"), "home": stat.get("homeValue", "—")})
            if team_stats:
                update["matchStats"] = team_stats

            # Head-to-head this season, split between regular season and playoffs.
            h2h = [normalize_game(game) for game in data.get("seasonSeries") or [] if isinstance(game, dict)]
            away_code, home_code = self._detail.get("away", ""), self._detail.get("home", "")
            playoff_wins = {away_code: 0, home_code: 0}
            for game in h2h:
                if game["gameType"] == 3 and game["gameState"] in FINAL_STATES:
                    winner = game["awayCode"] if game["awayScore"] > game["homeScore"] else game["homeCode"]
                    if winner in playoff_wins:
                        playoff_wins[winner] += 1
            update["seasonSeries"] = [game for game in h2h if game["gameType"] != 3]
            update["playoffSeries"] = [game for game in h2h if game["gameType"] == 3]
            update["playoffWins"] = {"away": playoff_wins.get(away_code, 0), "home": playoff_wins.get(home_code, 0)}
        self._detail = {**self._detail, **update}
        self.detailChanged.emit()

    @staticmethod
    def _period_key(row: dict[str, Any]) -> tuple[Any, Any]:
        descriptor = row.get("periodDescriptor") or {}
        return descriptor.get("number"), descriptor.get("periodType")

    def _game_boxscore_result(self, data, error, stale, requested_id: int) -> None:
        if self._detail.get("gameId") != requested_id:
            return
        if not data:
            self._detail = {**self._detail, "boxscore": self._detail.get("boxscore", []), "boxscoreError": str(error or "")}
            self.detailChanged.emit()
            return
        box = data.get("playerByGameStats") or {}
        rows = []
        raw_totals = {"away": {}, "home": {}}
        for side, team_key in (("away", "awayTeam"), ("home", "homeTeam")):
            team = box.get(team_key) or {}
            code = self._abbrev((data.get(team_key) or {}).get("abbrev")) or self._detail.get(side, "")
            for group_name in ("forwards", "defense", "goalies"):
                for player in team.get(group_name, []) or []:
                    name = self._name(player.get("name")) or (self._name(player.get("firstName")) + " " + self._name(player.get("lastName")))
                    goalie = group_name == "goalies"
                    if not goalie:
                        for key in ("hits", "blockedShots", "giveaways", "takeaways", "pim"):
                            raw_totals[side][key] = raw_totals[side].get(key, 0) + int(player.get(key) or 0)
                    rows.append({
                        "id": player.get("playerId", 0), "team": code, "side": side, "group": group_name,
                        "name": name.strip(), "number": player.get("sweaterNumber", ""),
                        "position": player.get("position", player.get("positionCode", "")),
                        "goals": player.get("goals", 0), "assists": player.get("assists", 0),
                        "points": player.get("points", 0), "shots": player.get("sog", player.get("shots", 0)),
                        "plusMinus": player.get("plusMinus", 0), "pim": player.get("pim", 0),
                        "hits": player.get("hits", 0), "blockedShots": player.get("blockedShots", 0),
                        "faceoffPct": player.get("faceoffWinningPctg", 0),
                        "toi": player.get("toi", ""),
                        "saves": player.get("saves", 0), "shotsAgainst": player.get("shotsAgainst", 0),
                        "goalsAgainst": player.get("goalsAgainst", 0),
                        "savePct": player.get("savePctg", 0), "starter": bool(player.get("starter", False)),
                        "decision": player.get("decision", ""),
                    })
        update = {"boxscore": rows, "boxscoreError": "", "offline": bool(self._detail.get("offline") or stale)}
        current = list(self._detail.get("matchStats", []))
        # Without right-rail data, derive a few team totals from player lines.
        if len(current) <= 1:
            labels = (("hits", tr("Mises en échec")), ("blockedShots", tr("Tirs bloqués")),
                      ("giveaways", tr("Revirements")), ("takeaways", tr("Récupérations")), ("pim", tr("Minutes de pénalité")))
            for key, label in labels:
                if not any(item.get("key") == key for item in current):
                    current.append({"key": key, "label": label, "away": raw_totals["away"].get(key, 0),
                                    "home": raw_totals["home"].get(key, 0)})
            update["matchStats"] = current
        self._detail = {**self._detail, **update}
        self.detailChanged.emit()

    @Slot(int)
    def openPlayer(self, player_id: int) -> None:  # noqa: N802
        self._player_detail = {"id": player_id, "loading": True}
        self.detailChanged.emit()
        url = f"{self.API_BASE}/player/{player_id}/landing"
        self._request_json(
            url, f"player:{player_id}", 3600,
            lambda data, error, stale: self._player_result(data, error, stale, player_id),
        )

    def _player_result(self, data, error, stale, requested_id: int) -> None:
        if self._player_detail.get("id") != requested_id:
            return
        if data:
            info = data.get("playerInfo") or data.get("player") or data
            featured = data.get("featuredStats", {}).get("regularSeason", {})
            stats = featured.get("subSeason", {})
            playoff_featured = data.get("featuredStats", {}).get("playoffs", {})
            playoff_stats = playoff_featured.get("subSeason", {})
            career = data.get("careerTotals", {}).get("regularSeason") or featured.get("career", {})
            playoff_career = data.get("careerTotals", {}).get("playoffs", {})
            draft = info.get("draftDetails") or {}
            birth_city = self._name(info.get("birthCity"))
            birth_state = self._name(info.get("birthStateProvince"))
            birth_country = self._name(info.get("birthCountry"))
            self._player_detail = {
                "id": info.get("playerId", data.get("playerId", requested_id)),
                "name": (self._name(info.get("firstName")) + " " + self._name(info.get("lastName"))).strip(),
                "team": self._abbrev(info.get("currentTeamAbbrev")),
                "position": info.get("position", ""), "headshot": info.get("headshot", ""),
                "number": info.get("sweaterNumber", ""),
                "birthDate": info.get("birthDate", ""), "birthCity": birth_city,
                "birthState": birth_state, "birthCountry": birth_country,
                "deathDate": info.get("deathDate", ""), "height": info.get("heightInCentimeters", 0),
                "weight": info.get("weightInKilograms", 0), "shootsCatches": info.get("shootsCatches", ""),
                "active": info.get("isActive", False), "draftYear": draft.get("year", ""),
                "draftTeam": self._abbrev(draft.get("teamAbbrev")), "draftRound": draft.get("round", ""),
                "draftPick": draft.get("pickInRound", ""),
                "seasonTotals": data.get("seasonTotals", []),
                "season": data.get("featuredStats", {}).get("season", stats.get("season", "")),
                "games": stats.get("gamesPlayed", 0), "goals": stats.get("goals", 0),
                "assists": stats.get("assists", 0), "points": stats.get("points", 0),
                "plusMinus": stats.get("plusMinus", 0),
                "careerGames": career.get("gamesPlayed", 0), "careerGoals": career.get("goals", 0),
                "careerAssists": career.get("assists", 0), "careerPoints": career.get("points", 0),
                "careerPlusMinus": career.get("plusMinus", 0), "careerPim": career.get("pim", 0), "careerWins": career.get("wins", 0),
                "careerGaa": career.get("goalsAgainstAverage", career.get("goalsAgainstAvg", 0)), "careerSavePct": career.get("savePctg", 0),
                "careerShutouts": career.get("shutouts", 0), "careerLosses": career.get("losses", 0),
                "playoffGames": playoff_career.get("gamesPlayed", 0), "playoffGoals": playoff_career.get("goals", 0),
                "playoffAssists": playoff_career.get("assists", 0), "playoffPoints": playoff_career.get("points", 0),
                "playoffPlusMinus": playoff_career.get("plusMinus", 0), "playoffPim": playoff_career.get("pim", 0),
                "playoffWins": playoff_career.get("wins", 0), "playoffLosses": playoff_career.get("losses", 0), "playoffGaa": playoff_career.get("goalsAgainstAverage", playoff_career.get("goalsAgainstAvg", 0)),
                "playoffSavePct": playoff_career.get("savePctg", 0), "playoffShutouts": playoff_career.get("shutouts", 0),
                "seasonPim": stats.get("pim", 0), "seasonShutouts": stats.get("shutouts", 0),
                "seasonWins": stats.get("wins", 0), "seasonLosses": stats.get("losses", 0), "seasonGaa": stats.get("goalsAgainstAverage", stats.get("goalsAgainstAvg", 0)),
                "seasonSavePct": stats.get("savePctg", 0),
                "playoffSeasonGames": playoff_stats.get("gamesPlayed", 0),
                "playoffSeasonGoals": playoff_stats.get("goals", 0),
                "playoffSeasonAssists": playoff_stats.get("assists", 0),
                "playoffSeasonPoints": playoff_stats.get("points", 0),
                "playoffSeasonPlusMinus": playoff_stats.get("plusMinus", 0),
                "playoffSeasonPim": playoff_stats.get("pim", 0),
                "playoffSeasonWins": playoff_stats.get("wins", 0), "playoffSeasonLosses": playoff_stats.get("losses", 0),
                "playoffSeasonGaa": playoff_stats.get("goalsAgainstAverage", playoff_stats.get("goalsAgainstAvg", 0)),
                "playoffSeasonSavePct": playoff_stats.get("savePctg", 0),
                "playoffSeasonShutouts": playoff_stats.get("shutouts", 0),
                "teamName": self._name(data.get("fullTeamName")),
                "hallOfFame": bool(data.get("inHHOF")),
                "last5Games": [{
                    "date": game.get("gameDate", ""), "gameId": game.get("gameId", 0),
                    "opponent": self._abbrev(game.get("opponentAbbrev")),
                    "home": game.get("homeRoadFlag") == "H",
                    "goals": game.get("goals", 0), "assists": game.get("assists", 0),
                    "points": game.get("points", 0), "plusMinus": game.get("plusMinus", 0),
                    "shots": game.get("shots", 0), "toi": game.get("toi", ""),
                    "decision": game.get("decision", ""), "savePct": game.get("savePctg", 0),
                    "goalsAgainst": game.get("goalsAgainst", 0),
                } for game in data.get("last5Games") or [] if isinstance(game, dict)],
                "offline": stale,
            }
        else:
            self._player_detail = {"error": str(error or tr("Profil indisponible"))}
        self.detailChanged.emit()

    @Slot(str, bool)
    def setFavorite(self, code: str, favorite: bool) -> None:  # noqa: N802
        code = code.upper()
        favorites = set(self._favorite_teams)
        if favorite:
            favorites.add(code)
        else:
            favorites.discard(code)
        self._favorite_teams = sorted(favorites)
        self._settings.setValue("favoriteTeams", self._favorite_teams)
        self.preferencesChanged.emit()
        if self._favorites_only:
            self.refresh()
        elif self._last_payload is not None:
            self._show_payload(self._last_payload)  # re-order with the new favourites

    @Slot(bool)
    def setShowLogos(self, enabled: bool) -> None:  # noqa: N802
        self._show_logos = enabled
        self._settings.setValue("showTeamLogos", enabled)
        self.preferencesChanged.emit()

    @Slot(bool)
    def setShowUpcomingTime(self, enabled: bool) -> None:  # noqa: N802
        self._show_upcoming_time = bool(enabled)
        self._settings.setValue("showUpcomingTime", self._show_upcoming_time)
        self.preferencesChanged.emit()

    @Slot(bool)
    def setShowOvertimeSuffix(self, enabled: bool) -> None:  # noqa: N802
        self._show_overtime_suffix = bool(enabled)
        self._settings.setValue("showOvertimeSuffix", self._show_overtime_suffix)
        self.preferencesChanged.emit()
        self.refresh()

    @Slot(str, str, str)
    def setGameColors(self, live: str, upcoming: str, final: str) -> None:  # noqa: N802
        import re
        values = [live, upcoming, final]
        if not re.fullmatch(r"#[0-9a-fA-F]{6}", live or "") or \
                not all(value == "" or re.fullmatch(r"#[0-9a-fA-F]{6}", value) for value in values[1:]):
            return
        self._live_color, self._upcoming_color, self._final_color = values
        self._settings.setValue("liveColor", live)
        self._settings.setValue("upcomingColor", upcoming)
        self._settings.setValue("finalColor", final)
        self.preferencesChanged.emit()

    @Slot(str)
    def setDateMode(self, mode: str) -> None:  # noqa: N802
        if mode not in {"local", "home"}:
            return
        self._date_mode = mode
        self._settings.setValue("dateMode", mode)
        self.preferencesChanged.emit()

    @Slot(bool)
    def setFavoritesOnly(self, enabled: bool) -> None:  # noqa: N802
        self._favorites_only = bool(enabled)
        self._settings.setValue("favoritesOnly", self._favorites_only)
        self.preferencesChanged.emit()
        self.refresh()

    @Slot(int)
    def setMaxGames(self, count: int) -> None:  # noqa: N802
        self._max_games = max(1, min(32, int(count)))
        self._settings.setValue("maxGames", self._max_games)
        self.preferencesChanged.emit()
        self.refresh()

    @Slot(int)
    def setDesktopFontSize(self, size: int) -> None:  # noqa: N802
        self._desktop_font_size = max(8, min(24, int(size)))
        self._settings.setValue("desktopFontSize", self._desktop_font_size)
        self.preferencesChanged.emit()

    @Slot(int)
    def setPopupInfoScale(self, scale: int) -> None:  # noqa: N802
        self._popup_info_scale = max(60, min(120, int(scale)))
        self._settings.setValue("popupInfoScale", self._popup_info_scale)
        self.preferencesChanged.emit()

    @Slot(str)
    def setScoreFontFamily(self, family: str) -> None:  # noqa: N802
        family = family.strip()
        self._ensure_fonts()
        if family and family not in (self._font_family_set or set()):
            return
        self._score_font_family = family
        self._settings.setValue("scoreFontFamily", family)
        self.preferencesChanged.emit()

    @Slot(int)
    def setPollInterval(self, seconds: int) -> None:  # noqa: N802
        self._poll_interval = max(20, min(300, int(seconds)))
        self._settings.setValue("pollInterval", self._poll_interval)
        self.preferencesChanged.emit()
        self._poll.stop()
        self._schedule_poll(self._poll_interval)

    @Slot(int)
    def setPastHours(self, hours: int) -> None:  # noqa: N802
        self._past_hours = max(0, min(60, int(hours)))
        self._settings.setValue("pastHours", self._past_hours)
        self.preferencesChanged.emit()
        self.refresh()

    @Slot(int)
    def setUpcomingHours(self, hours: int) -> None:  # noqa: N802
        self._upcoming_hours = max(0, min(120, int(hours)))
        self._settings.setValue("upcomingHours", self._upcoming_hours)
        self.preferencesChanged.emit()
        self.refresh()

    @Slot(int)
    def setLeadersLimit(self, count: int) -> None:  # noqa: N802
        self._leaders_limit = max(5, min(50, int(count)))
        self._settings.setValue("leadersLimit", self._leaders_limit)
        self.preferencesChanged.emit()

    @Slot(int)
    def setFranchiseLeadersLimit(self, count: int) -> None:  # noqa: N802
        self._franchise_limit = max(5, min(50, int(count)))
        self._settings.setValue("franchiseLeadersLimit", self._franchise_limit)
        self.preferencesChanged.emit()

    @Slot(bool)
    def setGoalNotifications(self, enabled: bool) -> None:  # noqa: N802
        self._goal_notifications = bool(enabled)
        self._settings.setValue("goalNotifications", self._goal_notifications)
        self.preferencesChanged.emit()

    @Slot(bool)
    def setNotificationsAllTeams(self, enabled: bool) -> None:  # noqa: N802
        self._notifications_all_teams = bool(enabled)
        self._settings.setValue("notificationsAllTeams", self._notifications_all_teams)
        self.preferencesChanged.emit()

    @Slot("QVariantList")
    def setSoundTeams(self, teams: list[str]) -> None:  # noqa: N802
        self._sound_teams = sorted({str(team).upper() for team in teams if str(team).upper() in {t["code"] for t in self._teams}})
        self._settings.setValue("soundTeams", self._sound_teams)
        self.preferencesChanged.emit()

    @Slot(float)
    def setSoundVolume(self, volume: float) -> None:  # noqa: N802
        self._sound_volume = max(0.0, min(1.0, float(volume)))
        self._settings.setValue("soundVolume", self._sound_volume)
        if self._audio_output:
            self._audio_output.setVolume(self._sound_volume)
        self.preferencesChanged.emit()

    @Slot(int)
    def setBlinkDuration(self, seconds: int) -> None:  # noqa: N802
        self._blink_duration = max(0, min(30, int(seconds)))
        self._settings.setValue("blinkDuration", self._blink_duration)
        self.preferencesChanged.emit()

    @Slot(str)
    def setScreenName(self, name: str) -> None:  # noqa: N802
        name = name.strip()
        if self._screen_name == name:
            return
        self._screen_name = name
        self._settings.setValue("screenName", name)
        self.preferencesChanged.emit()
        self.screenChangeRequested.emit()

    @Slot(str)
    def setThemeMode(self, mode: str) -> None:  # noqa: N802
        if mode not in {"dark", "light"} or mode == self._theme_mode:
            return
        self._theme_mode = mode
        self._settings.setValue("themeMode", mode)
        self.preferencesChanged.emit()

    # ── Score bar geometry ──────────────────────────────────────────────
    def _load_ribbon_settings(self) -> None:
        settings = self._settings
        if settings.contains("ribbonEdge"):
            edge = settings.value("ribbonEdge", "top", type=str)
            align = settings.value("ribbonAlign", "center", type=str)
            length = settings.value("ribbonLength", 100, type=int)
            thickness = settings.value("ribbonThickness", 104, type=int)
        else:
            # Carry over the preferences of the former widget/ribbon modes.
            position = settings.value("windowPosition", "top-left", type=str)
            edge = "bottom" if position.startswith("bottom") else "top"
            align = "start" if position.endswith("left") else "end" if position.endswith("right") else "center"
            length = 100 if settings.value("ribbonFullWidth", True, type=bool) else 60
            thickness = settings.value("ribbonHeight", 104, type=int)
        self._ribbon_edge = edge if edge in RIBBON_EDGES else "top"
        self._ribbon_align = align if align in RIBBON_ALIGNMENTS else "center"
        self._ribbon_length = max(RIBBON_LENGTH_RANGE[0], min(RIBBON_LENGTH_RANGE[1], int(length)))
        self._ribbon_thickness = max(RIBBON_THICKNESS_RANGE[0], min(RIBBON_THICKNESS_RANGE[1], int(thickness)))
        style = settings.value("ribbonStyle", "original", type=str)
        self._ribbon_style = style if style in RIBBON_STYLES else "original"
        self._ribbon_reserve = settings.value("ribbonReserveSpace", False, type=bool)
        try:
            sizes = json.loads(settings.value("popupSizes", "{}", type=str) or "{}")
        except ValueError:
            sizes = {}
        self._popup_sizes = {
            str(name): {"width": int(size.get("width", 0)), "height": int(size.get("height", 0))}
            for name, size in (sizes.items() if isinstance(sizes, dict) else []) if isinstance(size, dict)
        }
        self._ribbon_game_width = max(RIBBON_GAME_WIDTH_RANGE[0], min(RIBBON_GAME_WIDTH_RANGE[1],
                                      settings.value("ribbonGameWidth", 150, type=int)))
        self._ribbon_game_height = max(RIBBON_GAME_HEIGHT_RANGE[0], min(RIBBON_GAME_HEIGHT_RANGE[1],
                                       settings.value("ribbonGameHeight", 84, type=int)))

    def _store_ribbon(self, key: str, value: Any) -> None:
        self._settings.setValue(key, value)
        # Save the whole set once, so the legacy migration never runs again.
        self._settings.setValue("ribbonEdge", self._ribbon_edge)
        self.preferencesChanged.emit()

    @Property(str, notify=preferencesChanged)
    def ribbonOrientation(self) -> str:  # noqa: N802
        return "horizontal" if self._ribbon_edge in {"top", "bottom"} else "vertical"

    @Property(str, notify=preferencesChanged)
    def ribbonEdge(self) -> str:  # noqa: N802
        return self._ribbon_edge

    @Property(str, notify=preferencesChanged)
    def ribbonAlign(self) -> str:  # noqa: N802
        return self._ribbon_align

    @Property(int, notify=preferencesChanged)
    def ribbonLength(self) -> int:  # noqa: N802
        """Length along the screen edge, in percent of that edge."""
        return self._ribbon_length

    @Property(int, notify=preferencesChanged)
    def ribbonThickness(self) -> int:  # noqa: N802
        """Height of a horizontal bar or width of a vertical bar, in pixels."""
        return self._ribbon_thickness

    @Property("QVariantMap", notify=preferencesChanged)
    def popupSizes(self) -> dict[str, Any]:  # noqa: N802
        """Size chosen by the user for each pop-up: {name: {width, height}}."""
        return self._popup_sizes

    @Slot(str, int, int)
    def setPopupSize(self, name: str, width: int, height: int) -> None:  # noqa: N802
        size = {"width": max(320, min(4000, int(width))), "height": max(280, min(4000, int(height)))}
        if self._popup_sizes.get(name) == size:
            return
        self._popup_sizes = {**self._popup_sizes, name: size}
        self._settings.setValue("popupSizes", json.dumps(self._popup_sizes))
        self.preferencesChanged.emit()

    @Slot()
    def resetPopupSizes(self) -> None:  # noqa: N802
        self._popup_sizes = {}
        self._settings.remove("popupSizes")
        self.preferencesChanged.emit()

    @Property(bool, notify=preferencesChanged)
    def ribbonReserveSpace(self) -> bool:  # noqa: N802
        """Keep application windows from covering the bar."""
        return self._ribbon_reserve

    @Slot(bool)
    def setRibbonReserveSpace(self, enabled: bool) -> None:  # noqa: N802
        enabled = bool(enabled)
        if enabled == self._ribbon_reserve:
            return
        self._ribbon_reserve = enabled
        self._store_ribbon("ribbonReserveSpace", enabled)

    @Property(int, notify=preferencesChanged)
    def ribbonGameWidth(self) -> int:  # noqa: N802
        """Width of one game in a horizontal bar, in pixels."""
        return self._ribbon_game_width

    @Property(int, notify=preferencesChanged)
    def ribbonGameHeight(self) -> int:  # noqa: N802
        """Height of one game in a vertical bar, in pixels."""
        return self._ribbon_game_height

    @Slot(int)
    def setRibbonGameWidth(self, pixels: int) -> None:  # noqa: N802
        pixels = max(RIBBON_GAME_WIDTH_RANGE[0], min(RIBBON_GAME_WIDTH_RANGE[1], int(pixels)))
        if pixels == self._ribbon_game_width:
            return
        self._ribbon_game_width = pixels
        self._store_ribbon("ribbonGameWidth", pixels)

    @Slot(int)
    def setRibbonGameHeight(self, pixels: int) -> None:  # noqa: N802
        pixels = max(RIBBON_GAME_HEIGHT_RANGE[0], min(RIBBON_GAME_HEIGHT_RANGE[1], int(pixels)))
        if pixels == self._ribbon_game_height:
            return
        self._ribbon_game_height = pixels
        self._store_ribbon("ribbonGameHeight", pixels)

    @Slot(str)
    def setRibbonOrientation(self, orientation: str) -> None:  # noqa: N802
        if orientation == "horizontal" and self._ribbon_edge not in {"top", "bottom"}:
            self.setRibbonEdge("top")
        elif orientation == "vertical" and self._ribbon_edge not in {"left", "right"}:
            self.setRibbonEdge("left")

    @Slot(str)
    def setRibbonEdge(self, edge: str) -> None:  # noqa: N802
        if edge not in RIBBON_EDGES or edge == self._ribbon_edge:
            return
        self._ribbon_edge = edge
        self._store_ribbon("ribbonEdge", edge)

    @Slot(str)
    def setRibbonAlign(self, align: str) -> None:  # noqa: N802
        if align not in RIBBON_ALIGNMENTS or align == self._ribbon_align:
            return
        self._ribbon_align = align
        self._store_ribbon("ribbonAlign", align)

    @Property(str, notify=preferencesChanged)
    def ribbonStyle(self) -> str:  # noqa: N802
        """Look of the bar: "original" or a sports site it is inspired by."""
        return self._ribbon_style

    @Slot(str)
    def setRibbonStyle(self, style: str) -> None:  # noqa: N802
        if style not in RIBBON_STYLES or style == self._ribbon_style:
            return
        self._ribbon_style = style
        self._store_ribbon("ribbonStyle", style)

    @Slot(int)
    def setRibbonLength(self, percent: int) -> None:  # noqa: N802
        percent = max(RIBBON_LENGTH_RANGE[0], min(RIBBON_LENGTH_RANGE[1], int(percent)))
        if percent == self._ribbon_length:
            return
        self._ribbon_length = percent
        self._store_ribbon("ribbonLength", percent)

    @Slot(int)
    def setRibbonThickness(self, pixels: int) -> None:  # noqa: N802
        pixels = max(RIBBON_THICKNESS_RANGE[0], min(RIBBON_THICKNESS_RANGE[1], int(pixels)))
        if pixels == self._ribbon_thickness:
            return
        self._ribbon_thickness = pixels
        self._store_ribbon("ribbonThickness", pixels)

    @Slot(str)
    def setTeam(self, code: str) -> None:  # noqa: N802
        self.openTeam(code)

    @staticmethod
    def _name(value: Any) -> str:
        if isinstance(value, dict):
            return str(value.get(current_language()) or value.get("default") or next(iter(value.values()), ""))
        return str(value or "")

    @staticmethod
    def _shot_type(value: Any) -> str:
        label = {
            "wrist": "Tir des poignets", "snap": "Tir frappé court", "slap": "Lancer frappé",
            "backhand": "Revers", "tip-in": "Déviation", "deflected": "Déviation", "wrap-around": "Tour du filet",
            "poke": "Poussée", "bat": "Au vol", "between-legs": "Entre les jambes", "cradle": "Michigan",
        }.get(str(value or ""))
        return tr(label) if label else str(value or "")

    @staticmethod
    def _penalty_description(value: Any) -> str:
        key = str(value or "")
        descriptions = {
            "slashing": "Cinglage", "hooking": "Accrochage", "roughing": "Rudesse",
            "high-sticking": "Bâton élevé", "tripping": "Faire trébucher", "interference": "Obstruction",
            "holding": "Retenir", "holding-the-stick": "Retenir le bâton", "elbowing": "Coup de coude",
            "charging": "Charge", "boarding": "Mise en échec contre la bande", "cross-checking": "Double-échec",
            "delay-of-game": "Retard de match", "unsportsmanlike-conduct": "Conduite antisportive",
            "too-many-men": "Trop de joueurs", "goalie-interference": "Obstruction sur le gardien",
            "misconduct": "Inconduite", "game-misconduct": "Inconduite de match", "fighting": "Bataille",
            "instigating": "Instigateur", "diving": "Plongeon", "embellishment": "Simulation",
            "kneeing": "Coup de genou", "spearing": "Darder", "butt-ending": "Coup de bout de bâton",
            "checking-from-behind": "Mise en échec par derrière", "head-contact": "Contact à la tête",
            "match-penalty": "Pénalité de match",
        }
        return tr(descriptions[key]) if key in descriptions else key.replace("-", " ").capitalize()

    @staticmethod
    def _abbrev(value: Any) -> str:
        if isinstance(value, dict):
            return str(value.get("default") or next(iter(value.values()), ""))
        return str(value or "")

    @Slot()
    def previousDay(self) -> None:  # noqa: N802
        self._set_date(self._date.addDays(-1))

    @Slot()
    def nextDay(self) -> None:  # noqa: N802
        self._set_date(self._date.addDays(1))

    @Slot()
    def today(self) -> None:
        self._set_date(QDate.currentDate())

    @Slot(str)
    def setDate(self, iso_date: str) -> None:  # noqa: N802
        date = QDate.fromString(iso_date, Qt.DateFormat.ISODate)
        if date.isValid():
            self._set_date(date)

    def _set_date(self, date: QDate) -> None:
        self._follow_today = date == QDate.currentDate()
        if self._date == date:
            return
        self._date = date
        self.selectedDateChanged.emit()
        self._set_updated_text("")
        self._set_offline(False)
        self.refresh()

    @Slot()
    def close(self) -> None:
        self._poll.stop()
        self._cache.close()
