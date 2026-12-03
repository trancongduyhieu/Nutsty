#!/usr/bin/env python3
"""Tests for the Stats page extras in backend/database.py (_period_extras via get_period_stats):
comparison with the period before, the song on repeat, new finds and listening habits."""

import os
import sys
import tempfile
import time
from datetime import date
from pathlib import Path
from unittest.mock import patch

# local time == UTC, so the stored timestamps below read back as written
os.environ["TZ"] = "UTC"
if hasattr(time, "tzset"):
    time.tzset()

ROOT_DIR = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(ROOT_DIR))

from backend import database  # noqa: E402

MIN = 60_000


def play(conn, at, title, artist="A", ms=3 * MIN, dur=3 * MIN, cover=""):
    conn.execute("""INSERT INTO playback_events (track_id, title, artist, cover_url, duration_ms, listened_ms, timestamp)
                    VALUES (?, ?, ?, ?, ?, ?, ?);""", ("id-" + title, title, artist, cover, dur, ms, at))


def fresh_db(tmp):
    path = Path(tmp) / "vault.db"
    if path.exists():
        path.unlink()
    return path


def run(tmp, fill, year, month, today):
    with patch.object(database, "get_vault_db_path", return_value=fresh_db(tmp)):
        database.init_db()
        conn = database.get_connection()
        with conn:
            fill(conn)
        conn.close()
        return database.get_period_stats(year, month, today=today)


def test_comparison(tmp):
    def fill(conn):
        play(conn, "2026-10-05 10:00:00", "old", ms=60 * MIN)   # whole October: 60 + 40
        play(conn, "2026-10-25 10:00:00", "old2", ms=40 * MIN)
        play(conn, "2026-11-03 10:00:00", "now", ms=80 * MIN)
    done = run(tmp, fill, 2026, 11, date(2026, 12, 4))
    c = done["comparison"]
    assert c["percent"] == -20 and c["partial"] is False, c
    assert (c["previous_year"], c["previous_month"]) == (2026, 10), c

    # November still running on the 10th: only Oct 1..10 counts (60 min), so 80 is +33%
    running = run(tmp, fill, 2026, 11, date(2026, 11, 10))
    assert running["comparison"]["percent"] == 33 and running["comparison"]["partial"] is True, running["comparison"]

    def thin(conn):
        play(conn, "2026-10-05 10:00:00", "old", ms=9 * MIN)
        play(conn, "2026-11-03 10:00:00", "now", ms=80 * MIN)
    assert run(tmp, thin, 2026, 11, date(2026, 12, 4))["comparison"] is None

    # a year against the one before
    def years(conn):
        play(conn, "2025-03-01 10:00:00", "a", ms=100 * MIN)
        play(conn, "2026-03-01 10:00:00", "b", ms=150 * MIN)
    y = run(tmp, years, 2026, 0, date(2027, 2, 1))["comparison"]
    assert y["percent"] == 50 and y["previous_year"] == 2025 and y["previous_month"] == 0, y


def test_repeat(tmp):
    def fill(conn):
        for h in range(3):
            play(conn, f"2026-11-02 1{h}:00:00", "twice-ish")
        for h in range(4):
            play(conn, f"2026-11-05 1{h}:00:00", "loop", cover="c.jpg")
        for h in range(4):
            play(conn, f"2026-11-08 1{h}:00:00", "loop2")    # same count, later day: loses
    r = run(tmp, fill, 2026, 11, date(2026, 12, 4))["repeat"]
    assert r["title"] == "loop" and r["date"] == "2026-11-05" and r["day_plays"] == 4, r
    assert r["cover_url"] == "c.jpg", r

    def none(conn):
        play(conn, "2026-11-02 10:00:00", "x")
        play(conn, "2026-11-02 11:00:00", "x")
        play(conn, "2026-11-03 11:00:00", "x")
    assert run(tmp, none, 2026, 11, date(2026, 12, 4))["repeat"] is None


def test_new_finds(tmp):
    def fill(conn):
        play(conn, "2026-10-01 10:00:00", "known")
        play(conn, "2026-11-01 10:00:00", "known", ms=6 * MIN)
        play(conn, "2026-11-02 10:00:00", "new1", ms=2 * MIN)
        play(conn, "2026-11-03 10:00:00", "new2", ms=2 * MIN)
        play(conn, "2026-11-04 10:00:00", "new2", ms=2 * MIN)
    n = run(tmp, fill, 2026, 11, date(2026, 12, 4))["new_finds"]
    assert n["count"] == 2 and n["share_percent"] == 50, n
    assert n["songs"][0]["title"] == "new2", n

    def first_month(conn):
        play(conn, "2026-11-02 10:00:00", "a")
        play(conn, "2026-11-03 10:00:00", "b")
    assert run(tmp, first_month, 2026, 11, date(2026, 12, 4))["new_finds"] is None


def test_habits(tmp):
    def fill(conn):
        # one sitting of three songs on the 2nd (gaps under song + 10 min), then a break
        play(conn, "2026-11-02 20:00:00", "a", ms=4 * MIN, dur=4 * MIN)
        play(conn, "2026-11-02 20:12:00", "b", ms=4 * MIN, dur=4 * MIN)
        play(conn, "2026-11-02 20:25:00", "c", ms=4 * MIN, dur=4 * MIN)
        play(conn, "2026-11-02 23:00:00", "d", ms=5 * MIN, dur=5 * MIN)
        play(conn, "2026-11-03 09:00:00", "a", ms=3 * MIN)
        play(conn, "2026-11-04 09:00:00", "a", ms=3 * MIN)
        play(conn, "2026-11-10 09:00:00", "a", ms=3 * MIN)
    h = run(tmp, fill, 2026, 11, date(2026, 11, 20))["habits"]
    assert h["active_days"] == 4 and h["elapsed_days"] == 20, h
    assert h["longest_streak"] == 3, h
    assert h["longest_session_minutes"] == 12 and h["longest_session_start"] == "2026-11-02 20:00", h
    assert h["biggest_day"] == "2026-11-02" and h["biggest_day_minutes"] == 17, h
    assert h["minutes_per_day"] == (26 // 4), h

    # a finished month counts all its days
    done = run(tmp, fill, 2026, 11, date(2026, 12, 4))["habits"]
    assert done["elapsed_days"] == 30, done


def test_empty(tmp):
    s = run(tmp, lambda conn: None, 2026, 11, date(2026, 12, 4))
    assert s["habits"] is None and s["repeat"] is None and s["new_finds"] is None and s["comparison"] is None, s


def main():
    with tempfile.TemporaryDirectory() as tmp:
        for t in (test_comparison, test_repeat, test_new_finds, test_habits, test_empty):
            t(tmp)
            print("ok", t.__name__)
    print("All stats extras tests passed.")


if __name__ == "__main__":
    main()
