"""Qt list models for NHL data displayed by QML."""

from __future__ import annotations

from datetime import datetime, timezone
from typing import Any
from zoneinfo import ZoneInfo

from PySide6.QtCore import QByteArray, QAbstractListModel, QLocale, QModelIndex, Qt

from .i18n import current as current_language, tr

FINAL_STATES = {"FINAL", "OFF", "OVER", "OFFICIAL"}
LIVE_STATES = {"LIVE", "CRIT"}
UPCOMING_STATES = {"PRE", "FUT"}

TEAM_ZONES = {
    "ANA": "America/Los_Angeles", "BOS": "America/New_York", "BUF": "America/New_York",
    "CAR": "America/New_York", "CBJ": "America/New_York", "CGY": "America/Edmonton",
    "CHI": "America/Chicago", "COL": "America/Denver", "DAL": "America/Chicago",
    "DET": "America/Detroit", "EDM": "America/Edmonton", "FLA": "America/New_York",
    "LAK": "America/Los_Angeles", "MIN": "America/Chicago", "MTL": "America/Toronto",
    "NJD": "America/New_York", "NSH": "America/Chicago", "NYI": "America/New_York",
    "NYR": "America/New_York", "OTT": "America/Toronto", "PHI": "America/New_York",
    "PIT": "America/New_York", "SEA": "America/Los_Angeles", "SJS": "America/Los_Angeles",
    "STL": "America/Chicago", "TBL": "America/New_York", "TOR": "America/Toronto",
    "UTA": "America/Denver", "VAN": "America/Vancouver", "VGK": "America/Los_Angeles",
    "WPG": "America/Winnipeg", "WSH": "America/New_York",
}

ROLE_NAMES = (
    "gameId", "awayCode", "awayName", "awayLogo", "awayScore", "awaySog", "awayRecord",
    "homeCode", "homeName", "homeLogo", "homeScore", "homeSog", "homeRecord",
    "gameState", "statusText", "periodText", "startTime", "venue", "gameUrl", "live",
    "localTime", "homeTime", "localDate", "homeDate", "gameType", "seriesText",
    "situationText", "intermission", "intermissionEnd", "lastScorer", "favorite",
    "periodLabel", "periodNumber", "periodType", "clockText", "secondsLeft", "clockStopped", "networks",
)


class GameListModel(QAbstractListModel):
    _roles = {name: Qt.ItemDataRole.UserRole + index + 1 for index, name in enumerate(ROLE_NAMES)}
    _names_by_role = {role: name for name, role in _roles.items()}

    def __init__(self) -> None:
        super().__init__()
        self._games: list[dict[str, Any]] = []

    def roleNames(self) -> dict[int, QByteArray]:  # noqa: N802 - Qt API name
        return {role: QByteArray(name.encode()) for name, role in self._roles.items()}

    def rowCount(self, parent: QModelIndex = QModelIndex()) -> int:  # noqa: N802
        return 0 if parent.isValid() else len(self._games)

    def data(self, index: QModelIndex, role: int = Qt.ItemDataRole.DisplayRole) -> Any:
        if not index.isValid() or not 0 <= index.row() < len(self._games):
            return None
        role_name = self._names_by_role.get(role)
        return self._games[index.row()].get(role_name) if role_name else None

    def games(self) -> list[dict[str, Any]]:
        return self._games

    def replace(self, games: list[dict[str, Any]]) -> None:
        """Show `games`. When the same games are listed in the same order (the
        usual case for a refresh), only the changed values are signalled, so
        views keep their delegates and scroll position."""
        same_games = [g.get("gameId") for g in games] == [g.get("gameId") for g in self._games]
        if not same_games:
            self.beginResetModel()
            self._games = games
            self.endResetModel()
            return
        for row, (old, new) in enumerate(zip(self._games, games)):
            changed = [self._roles[name] for name in ROLE_NAMES if old.get(name) != new.get(name)]
            self._games[row] = new
            if changed:
                index = self.index(row, 0)
                self.dataChanged.emit(index, index, changed)


def _text(value: Any) -> str:
    if isinstance(value, dict):
        return str(value.get(current_language()) or value.get("default") or next(iter(value.values()), ""))
    return str(value or "")


def _period_number(number: Any) -> int:
    try:
        return int(number or 0)
    except (TypeError, ValueError):
        return 0


def period_label(number: Any, period_type: str = "REG") -> str:
    """Short period label, NHL.com style: 1re, 2e, 3e, PROL., 2e PROL., TB."""
    period_type = str(period_type or "REG").upper()
    number = _period_number(number)
    if period_type == "SO":
        return tr("TB", hint="tirs de barrage")
    if period_type == "OT" or number > 3:
        extra = number - 3
        return tr("PROL.") if extra <= 1 else tr("%1e PROL.", extra)
    if number in (1, 2, 3):
        return tr(("1re", "2e", "3e")[number - 1])
    return str(number) if number else ""


def period_title(number: Any, period_type: str = "REG") -> str:
    """Full period name, for headings: 1re période, Prolongation, Tirs de barrage."""
    period_type = str(period_type or "REG").upper()
    number = _period_number(number)
    if period_type == "SO":
        return tr("Tirs de barrage")
    if period_type == "OT" or number > 3:
        extra = number - 3
        return tr("Prolongation") if extra <= 1 else tr("%1e prolongation", extra)
    if number in (1, 2, 3):
        return tr(("1re période", "2e période", "3e période")[number - 1])
    return ""


def _series_text(raw: dict[str, Any]) -> str:
    series = raw.get("seriesStatus") or {}
    if not series:
        return ""
    top = str(series.get("topSeedTeamAbbrev") or "")
    bottom = str(series.get("bottomSeedTeamAbbrev") or "")
    top_wins = int(series.get("topSeedWins") or 0)
    bottom_wins = int(series.get("bottomSeedWins") or 0)
    game_number = series.get("gameNumberOfSeries")
    if top_wins == bottom_wins:
        state = tr("Égalité %1-%2", top_wins, bottom_wins)
    else:
        leader, wins, losses = (top, top_wins, bottom_wins) if top_wins > bottom_wins else (bottom, bottom_wins, top_wins)
        state = tr("%1 gagne %2-%3" if wins >= 4 else "%1 mène %2-%3", leader, wins, losses)
    prefix = tr("Match %1 · ", game_number) if game_number else ""
    return prefix + state


def _situation_text(raw: dict[str, Any]) -> str:
    """Describe power plays and empty nets from the scoreboard situation block."""
    situation = raw.get("situation") or {}
    if not situation:
        return ""
    parts = []
    for side in ("awayTeam", "homeTeam"):
        team = situation.get(side) or {}
        descriptions = [str(item).upper() for item in team.get("situationDescriptions") or []]
        abbrev = str(team.get("abbrev") or "")
        if "PP" in descriptions:
            parts.append(tr("AN %1", abbrev))
        if "EN" in descriptions:
            parts.append(tr("FILET DÉSERT %1", abbrev))
    remaining = situation.get("timeRemaining")
    if parts and remaining:
        parts[-1] += f" {remaining}"
    return " · ".join(parts)


def _last_scorer(raw: dict[str, Any]) -> str:
    goals = raw.get("goals") or []
    if not isinstance(goals, list) or not goals:
        return ""
    goal = goals[-1] if isinstance(goals[-1], dict) else {}
    name = _text(goal.get("name"))
    if not name:
        name = (_text(goal.get("firstName")) + " " + _text(goal.get("lastName"))).strip()
    return name


def intermission_end(clock: dict[str, Any]) -> float:
    """Wall-clock time (ms since epoch) when the intermission ends, 0 if unknown."""
    try:
        seconds = int(clock.get("secondsRemaining") or 0)
    except (TypeError, ValueError):
        seconds = 0
    if seconds <= 0:
        return 0.0
    return datetime.now(timezone.utc).timestamp() * 1000 + seconds * 1000


def _networks(raw: dict[str, Any]) -> str:
    """TV networks of a game: those of the user's country, or all of them when
    the system region is neither Canada nor the United States."""
    country = {QLocale.Country.Canada: "CA", QLocale.Country.UnitedStates: "US"}.get(QLocale.system().country())
    names: list[str] = []
    for item in raw.get("tvBroadcasts") or []:
        if not isinstance(item, dict) or (country and item.get("countryCode") != country):
            continue
        name = str(item.get("network") or "")
        if name and name not in names:
            names.append(name)
    return ", ".join(names)


def normalize_game(raw: dict[str, Any]) -> dict[str, Any]:
    away = raw.get("awayTeam") or {}
    home = raw.get("homeTeam") or {}
    clock = raw.get("clock") or {}
    descriptor = raw.get("periodDescriptor") or {}
    state = str(raw.get("gameState") or "").upper()
    live = state in LIVE_STATES
    period = descriptor.get("number", raw.get("period"))
    period_type = str(descriptor.get("periodType") or "REG").upper()
    intermission = bool(live and clock.get("inIntermission"))

    if live:
        status = tr("ENTRACTE") if intermission else tr("EN DIRECT")
        label = period_label(period, period_type)
        if intermission:
            period_text = tr("Fin %1", label) if label else tr("Entracte")
        elif period_type == "SO":
            period_text = tr("Tirs de barrage")
        else:
            period_text = tr("%1 pér.", label) if label and period_type == "REG" else label
        remaining = clock.get("timeRemaining")
        # The intermission countdown is shown by the views from intermissionEnd.
        if remaining and period_type != "SO" and not intermission:
            period_text = (period_text + " · " if period_text else "") + str(remaining)
    elif state in FINAL_STATES:
        last_type = str((raw.get("gameOutcome") or {}).get("lastPeriodType") or period_type).upper()
        status = tr("FINAL")
        if last_type == "OT":
            period_text = period_label(int(period or 4), "OT")
        elif last_type == "SO":
            period_text = period_label(0, "SO")
        else:
            period_text = ""
    elif state in UPCOMING_STATES:
        status = tr("À VENIR")
        period_text = ""
    elif state == "PPD":
        status = tr("REPORTÉ")
        period_text = ""
    else:
        status = state or tr("À VENIR")
        period_text = ""

    start_time = raw.get("startTimeUTC") or ""
    local_time = home_time = local_date = home_date = ""
    if start_time:
        try:
            moment = datetime.fromisoformat(start_time.replace("Z", "+00:00"))
            if moment.tzinfo is None:
                moment = moment.replace(tzinfo=timezone.utc)
            local = moment.astimezone()
            local_time = local.strftime("%H:%M")
            local_date = local.date().isoformat()
            zone = raw.get("venueTimezone") or TEAM_ZONES.get(home.get("abbrev", ""), "America/New_York")
            home_moment = moment.astimezone(ZoneInfo(zone))
            home_time = home_moment.strftime("%H:%M")
            home_date = home_moment.date().isoformat()
        except (ValueError, KeyError):
            pass
    return {
        "gameId": str(raw.get("id", "")),
        "awayCode": away.get("abbrev", "???"),
        "awayName": _text(away.get("commonName")) or _text(away.get("name")) or away.get("abbrev", ""),
        "awayLogo": away.get("logo", ""),
        "awayScore": int(away.get("score") or 0),
        "awaySog": int(away.get("sog") or 0),
        "awayRecord": str(away.get("record") or ""),
        "homeCode": home.get("abbrev", "???"),
        "homeName": _text(home.get("commonName")) or _text(home.get("name")) or home.get("abbrev", ""),
        "homeLogo": home.get("logo", ""),
        "homeScore": int(home.get("score") or 0),
        "homeSog": int(home.get("sog") or 0),
        "homeRecord": str(home.get("record") or ""),
        "gameState": state,
        "statusText": status,
        "periodText": period_text,
        "startTime": start_time,
        "localTime": local_time,
        "homeTime": home_time,
        "localDate": local_date,
        "homeDate": home_date,
        "venue": _text(raw.get("venue")),
        "gameUrl": raw.get("gameCenterLink", ""),
        "live": live,
        "gameType": int(raw.get("gameType") or 2),
        "seriesText": _series_text(raw),
        "situationText": _situation_text(raw) if live else "",
        "intermission": intermission,
        "intermissionEnd": intermission_end(clock) if intermission else 0.0,
        "lastScorer": _last_scorer(raw),
        "periodLabel": period_label(period, period_type) if live else "",
        "periodNumber": _period_number(period),
        "periodType": period_type,
        "clockText": str(clock.get("timeRemaining") or "") if live else "",
        "secondsLeft": _period_number(clock.get("secondsRemaining")),
        # Play is stopped (whistle, TV timeout…), not between two periods.
        "clockStopped": bool(live and not intermission and period_type != "SO"
                             and clock.get("running") is False and _period_number(clock.get("secondsRemaining")) > 0),
        "networks": _networks(raw),
    }
