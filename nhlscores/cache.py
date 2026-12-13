"""Small persistent JSON cache backed by SQLite."""

from __future__ import annotations

import json
import sqlite3
from pathlib import Path
from typing import Any


class JsonCache:
    def __init__(self, database_path: Path) -> None:
        database_path.parent.mkdir(parents=True, exist_ok=True)
        self._db = sqlite3.connect(database_path)
        self._db.execute(
            """CREATE TABLE IF NOT EXISTS api_cache (
                   cache_key TEXT PRIMARY KEY,
                   payload TEXT NOT NULL,
                   stored_at INTEGER NOT NULL,
                   expires_at INTEGER NOT NULL
               )"""
        )
        self._db.commit()

    def get(self, key: str, now: int) -> Any | None:
        row = self._db.execute(
            "SELECT payload FROM api_cache WHERE cache_key = ? AND expires_at > ?",
            (key, now),
        ).fetchone()
        return json.loads(row[0]) if row else None

    def get_any(self, key: str) -> tuple[Any, int, int] | None:
        """Return payload, storage time and expiry even when the entry is stale."""
        row = self._db.execute(
            "SELECT payload, stored_at, expires_at FROM api_cache WHERE cache_key = ?",
            (key,),
        ).fetchone()
        return (json.loads(row[0]), row[1], row[2]) if row else None

    def put(self, key: str, value: Any, now: int, ttl_seconds: int) -> None:
        self._db.execute(
            """INSERT INTO api_cache(cache_key, payload, stored_at, expires_at)
               VALUES (?, ?, ?, ?)
               ON CONFLICT(cache_key) DO UPDATE SET
                   payload = excluded.payload,
                   stored_at = excluded.stored_at,
                   expires_at = excluded.expires_at""",
            (key, json.dumps(value, separators=(",", ":")), now, now + ttl_seconds),
        )
        self._db.commit()

    def prune(self, expired_before: int) -> None:
        """Drop entries that expired before the given time to keep the file small."""
        self._db.execute("DELETE FROM api_cache WHERE expires_at < ?", (expired_before,))
        self._db.commit()

    def close(self) -> None:
        self._db.close()
