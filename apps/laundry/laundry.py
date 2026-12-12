"""Report which LG ThinQ machines finished a cycle recently, from Home Assistant.

A machine counts as done when its notification event says the cycle completed
within the window and the machine has not started a new cycle since, or when its
status sensor reports "end".
"""
import json
import sys
from datetime import datetime, timezone

import requests

input = json.loads(sys.argv[1])

BASE_URL = (input.get("base_url") or "").rstrip("/")
TOKEN = input.get("token") or ""
FORCE = (input.get("force") or "").strip().lower()

try:
    WINDOW_MINUTES = int(input.get("window_minutes") or 60)
except ValueError:
    WINDOW_MINUTES = 60

MACHINES = {
    "washer": {
        "event": "event.washer_notification",
        "status": "sensor.washer_current_status",
        "complete": "washing_is_complete",
    },
    "dryer": {
        "event": "event.dryer_notification",
        "status": "sensor.dryer_current_status",
        "complete": "drying_is_complete",
    },
}

# States that mean the machine has been loaded and started again.
ACTIVE = {
    "detecting", "prewash", "running", "rinsing", "spinning", "drying",
    "refreshing", "add_drain", "rinse_hold", "pause", "reserved",
    "detergent_amount", "frozen_prevent_running", "cooling", "initial",
}


def get_state(entity_id):
    response = requests.get(
        f"{BASE_URL}/api/states/{entity_id}",
        headers={"Authorization": f"Bearer {TOKEN}"},
        timeout=10,
    )
    response.raise_for_status()
    return response.json()


def parse_time(value):
    try:
        moment = datetime.fromisoformat(value.replace("Z", "+00:00"))
    except (AttributeError, ValueError):
        return None
    if moment.tzinfo is None:
        moment = moment.replace(tzinfo=timezone.utc)
    return moment


def machine_status(name, spec, now):
    if FORCE in (name, "both", "all"):
        return {"done": True, "minutes_ago": 0}

    status = get_state(spec["status"])["state"]
    if status == "end":
        return {"done": True, "minutes_ago": 0}
    if status in ACTIVE:
        return {"done": False}

    event = get_state(spec["event"])
    if event["attributes"].get("event_type") != spec["complete"]:
        return {"done": False}

    finished = parse_time(event["state"])
    if finished is None:
        return {"done": False}

    minutes_ago = int((now - finished).total_seconds() // 60)
    if 0 <= minutes_ago < WINDOW_MINUTES:
        return {"done": True, "minutes_ago": minutes_ago}
    return {"done": False}


def main():
    now = datetime.now(timezone.utc)
    output = {}
    for name, spec in MACHINES.items():
        try:
            output[name] = machine_status(name, spec, now)
        except Exception as error:  # One unreachable machine must not hide the other.
            output[name] = {"done": False, "error": str(error)[:200]}
    return output


print(json.dumps(main()))
