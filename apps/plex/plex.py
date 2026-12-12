"""List what is playing on the local Plex server, with small poster thumbnails.

Talks to Plex directly (it runs on the host network). Needs an X-Plex-Token;
without one it reports an error and the app renders nothing.
"""
import base64
import json
import sys

import requests

input = json.loads(sys.argv[1])

BASE_URL = (input.get("base_url") or "http://127.0.0.1:32400").rstrip("/")
TOKEN = (input.get("token") or "").strip()
DEMO = (input.get("demo") or "").strip().lower() in ("1", "true", "yes")
MAX_SESSIONS = 3
POSTER_W, POSTER_H = 22, 32


def plex_get(path, **params):
    return requests.get(
        f"{BASE_URL}{path}",
        params=params,
        headers={"X-Plex-Token": TOKEN, "Accept": "application/json"},
        timeout=10,
    )


def poster(thumb):
    if not thumb:
        return ""
    try:
        response = plex_get(
            "/photo/:/transcode",
            url=thumb, width=POSTER_W * 2, height=POSTER_H * 2,
            minSize=1, upscale=1, format="png",
        )
        response.raise_for_status()
        return base64.b64encode(response.content).decode()
    except Exception:
        return ""


def describe(item):
    kind = item.get("type")
    if kind == "episode":
        season, episode = item.get("parentIndex"), item.get("index")
        code = f"S{season}E{episode}" if season is not None and episode is not None else ""
        return {
            "title": item.get("grandparentTitle") or item.get("title", ""),
            "subtitle": " ".join(x for x in (code, item.get("title", "")) if x),
            "thumb": item.get("grandparentThumb") or item.get("thumb"),
        }
    if kind == "track":
        return {
            "title": item.get("title", ""),
            "subtitle": item.get("grandparentTitle") or item.get("parentTitle") or "",
            "thumb": item.get("parentThumb") or item.get("thumb"),
        }
    year = item.get("year")
    return {
        "title": item.get("title", ""),
        "subtitle": str(year) if year else (kind or ""),
        "thumb": item.get("thumb"),
    }


def sessions():
    if DEMO:
        return [
            {"title": "The Long Voyage Home", "subtitle": "S2E5 Harbor Lights", "user": "ryan",
             "progress": 0.42, "state": "playing", "poster": ""},
            {"title": "Night Train", "subtitle": "1998", "user": "guest",
             "progress": 0.8, "state": "paused", "poster": ""},
        ]
    if not TOKEN or TOKEN.startswith("$"):
        raise RuntimeError("PLEX_TOKEN is not set")

    response = plex_get("/status/sessions")
    response.raise_for_status()
    items = response.json().get("MediaContainer", {}).get("Metadata", []) or []

    # Playing streams first, then paused ones.
    items.sort(key=lambda i: (i.get("Player", {}).get("state") != "playing"))
    output = []
    for item in items[:MAX_SESSIONS]:
        info = describe(item)
        duration = item.get("duration") or 0
        offset = item.get("viewOffset") or 0
        output.append({
            "title": info["title"],
            "subtitle": info["subtitle"],
            "user": (item.get("User") or {}).get("title", ""),
            "progress": round(offset / duration, 3) if duration else 0,
            "state": (item.get("Player") or {}).get("state", "playing"),
            "poster": poster(info["thumb"]),
        })
    return output


try:
    print(json.dumps({"sessions": sessions()}))
except Exception as error:
    print(json.dumps({"sessions": [], "error": str(error)[:200]}))
