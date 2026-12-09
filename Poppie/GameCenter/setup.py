"""Creates Poppie's Game Center leaderboards and achievements in App Store Connect.

Reads catalog.json and badges/. Safe to run again: anything that already exists is left alone
and only the missing pieces are added. Run by the `poppie-gamecenter` Codemagic workflow, which
supplies the API key as APP_STORE_CONNECT_ISSUER_ID, APP_STORE_CONNECT_KEY_IDENTIFIER and
APP_STORE_CONNECT_PRIVATE_KEY. Needs `pip install pyjwt cryptography`.
"""
import datetime
import json
import os
import sys
import time
import urllib.error
import urllib.request

import jwt

HERE = os.path.dirname(os.path.abspath(__file__))
BASE = "https://api.appstoreconnect.apple.com"
APP_ID = os.environ.get("POPPIE_APP_ID", "6843508809")
LOCALE = "en-US"
problems = []


def private_key():
    """The key as proper PEM, however the environment flattened its line breaks."""
    raw = os.environ["APP_STORE_CONNECT_PRIVATE_KEY"].replace(chr(92) + "n", "\n").strip()
    if raw.startswith("@file:"):
        with open(raw[6:]) as f:
            raw = f.read().strip()
    body = "".join(part for part in raw.split("-----") if part.strip() and "PRIVATE KEY" not in part)
    body = "".join(body.split())
    lines = [body[i:i + 64] for i in range(0, len(body), 64)]
    return "-----BEGIN PRIVATE KEY-----\n" + "\n".join(lines) + "\n-----END PRIVATE KEY-----\n"


def token():
    now = int(time.time())
    return jwt.encode(
        {"iss": os.environ["APP_STORE_CONNECT_ISSUER_ID"], "iat": now, "exp": now + 900, "aud": "appstoreconnect-v1"},
        private_key(),
        algorithm="ES256",
        headers={"kid": os.environ["APP_STORE_CONNECT_KEY_IDENTIFIER"]},
    )


def call(method, path, body=None, quiet=False):
    """Returns (status, parsed body). Never raises on an HTTP error."""
    for attempt in range(4):
        try:
            return once(method, path, body, quiet)
        except (TimeoutError, urllib.error.URLError, ConnectionError) as e:
            # Apple sometimes just does not answer. Reads are safe to repeat;
            # a repeated write that did land comes back as a conflict.
            print(f"  .. {method} {path} did not answer ({e}), try {attempt + 1}")
            time.sleep(5 * (attempt + 1))
    return 0, {}


def once(method, path, body, quiet):
    url = path if path.startswith("http") else BASE + path
    data = json.dumps(body).encode() if body is not None else None
    req = urllib.request.Request(url, data=data, method=method)
    req.add_header("Authorization", "Bearer " + token())
    if data:
        req.add_header("Content-Type", "application/json")
    try:
        with urllib.request.urlopen(req, timeout=60) as r:
            raw = r.read()
            return r.status, (json.loads(raw) if raw else {})
    except urllib.error.HTTPError as e:
        raw = e.read().decode("utf-8", "replace")
        if not quiet:
            print(f"  ! {method} {path} -> {e.code}\n    {raw[:1500]}")
        try:
            return e.code, json.loads(raw)
        except ValueError:
            return e.code, {}


def fail(what):
    print("  FAILED: " + what)
    problems.append(what)


def everything(path):
    """Follows paging and returns every item."""
    items, url = [], path
    while url:
        status, body = call("GET", url)
        if status != 200:
            return None
        items += body.get("data", [])
        url = body.get("links", {}).get("next")
    return items


def detail():
    status, body = call("GET", f"/v1/apps/{APP_ID}/gameCenterDetail", quiet=True)
    if status == 200 and body.get("data"):
        return body["data"]["id"]
    print("Turning Game Center on for the app")
    status, body = call("POST", "/v1/gameCenterDetails", {"data": {
        "type": "gameCenterDetails",
        "relationships": {"app": {"data": {"type": "apps", "id": APP_ID}}},
    }})
    if status not in (200, 201):
        sys.exit("Could not turn Game Center on for the app.")
    return body["data"]["id"]


def capability():
    """The app's identifier needs the Game Center capability or the signed build is refused."""
    bundle = os.environ.get("BUNDLE_ID", "com.tinybirdbigdreams.poppie")
    ids = everything(f"/v1/bundleIds?filter[identifier]={bundle}&limit=200") or []
    match = next((b for b in ids if b["attributes"].get("identifier") == bundle), None)
    if not match:
        return fail(f"find the identifier {bundle}")
    caps = everything(f"/v1/bundleIds/{match['id']}/bundleIdCapabilities") or []
    if any(c["attributes"].get("capabilityType") == "GAME_CENTER" for c in caps):
        return print("Game Center capability already on for " + bundle)
    status, _ = call("POST", "/v1/bundleIdCapabilities", {"data": {
        "type": "bundleIdCapabilities",
        "attributes": {"capabilityType": "GAME_CENTER"},
        "relationships": {"bundleId": {"data": {"type": "bundleIds", "id": match["id"]}}},
    }})
    if status not in (200, 201):
        return fail("turn the Game Center capability on for " + bundle)
    print("Game Center capability turned on for " + bundle)


def version_of(kind, item_id, created=None):
    """The newest version of a leaderboard or achievement: where its text and picture hang."""
    for inc in (created or {}).get("included", []):
        if inc.get("type", "").endswith("Versions"):
            return inc["id"]
    linked = ((created or {}).get("data", {}).get("relationships", {}).get("versions", {}).get("data")) or []
    if linked:
        return linked[-1]["id"]
    versions = everything(f"/v2/{kind}/{item_id}/versions")
    if versions:
        return versions[-1]["id"]
    return None


def leaderboard(gc, spec, existing):
    print(f"Leaderboard {spec['id']}")
    found = existing.get(spec["id"])
    created = None
    if found:
        board_id = found["id"]
        print("  already there")
    else:
        attrs = {
            "referenceName": spec["ref"],
            "vendorIdentifier": spec["id"],
            "defaultFormatter": "INTEGER",
            "scoreSortType": "DESC",
            "submissionType": "BEST_SCORE",
        }
        if spec.get("daily"):
            # A fresh board every day, to match the Daily Challenge.
            start = (datetime.datetime.now(datetime.timezone.utc) + datetime.timedelta(days=1)).replace(
                hour=0, minute=0, second=0, microsecond=0)
            attrs.update({
                "recurrenceStartDate": start.strftime("%Y-%m-%dT%H:%M:%SZ"),
                "recurrenceDuration": "PT24H",
                "recurrenceRule": "FREQ=DAILY;INTERVAL=1",
            })
        status, created = call("POST", "/v2/gameCenterLeaderboards", {
            "data": {
                "type": "gameCenterLeaderboards",
                "attributes": attrs,
                "relationships": {
                    "gameCenterDetail": {"data": {"type": "gameCenterDetails", "id": gc}},
                    "versions": {"data": [{"type": "gameCenterLeaderboardVersions", "id": "${v1}"}]},
                },
            },
            "included": [{"type": "gameCenterLeaderboardVersions", "id": "${v1}"}],
        })
        if status not in (200, 201):
            return fail(f"create leaderboard {spec['id']}")
        board_id = created["data"]["id"]
        print("  created " + board_id)
    version = version_of("gameCenterLeaderboards", board_id, created)
    if not version:
        return fail(f"find the version of leaderboard {spec['id']}")
    texts = everything(f"/v2/gameCenterLeaderboardVersions/{version}/localizations") or []
    if any(t["attributes"].get("locale") == LOCALE for t in texts):
        return print("  text already there")
    status, _ = call("POST", "/v2/gameCenterLeaderboardLocalizations", {"data": {
        "type": "gameCenterLeaderboardLocalizations",
        "attributes": {"locale": LOCALE, "name": spec["name"], "description": spec["about"]},
        "relationships": {"version": {"data": {"type": "gameCenterLeaderboardVersions", "id": version}}},
    }})
    if status not in (200, 201):
        return fail(f"add text to leaderboard {spec['id']}")
    print("  text added")


def upload(image, data):
    for op in image["attributes"].get("uploadOperations") or []:
        chunk = data[op.get("offset", 0): op.get("offset", 0) + op.get("length", len(data))]
        req = urllib.request.Request(op["url"], data=chunk, method=op.get("method", "PUT"))
        for h in op.get("requestHeaders") or []:
            req.add_header(h["name"], h["value"])
        try:
            urllib.request.urlopen(req, timeout=120).read()
        except urllib.error.HTTPError as e:
            print(f"  ! upload -> {e.code} {e.read()[:500]!r}")
            return False
    status, _ = call("PATCH", f"/v2/gameCenterAchievementImages/{image['id']}", {"data": {
        "type": "gameCenterAchievementImages", "id": image["id"], "attributes": {"uploaded": True},
    }})
    return status == 200


def achievement(gc, spec, existing):
    vendor = "poppie.badge." + spec["id"]
    print(f"Achievement {vendor}")
    found = existing.get(vendor)
    created = None
    if found:
        item_id = found["id"]
        print("  already there")
    else:
        status, created = call("POST", "/v2/gameCenterAchievements", {
            "data": {
                "type": "gameCenterAchievements",
                "attributes": {
                    "referenceName": "Poppie " + spec["name"],
                    "vendorIdentifier": vendor,
                    "points": spec["points"],
                    "showBeforeEarned": True,
                    "repeatable": False,
                },
                "relationships": {
                    "gameCenterDetail": {"data": {"type": "gameCenterDetails", "id": gc}},
                    "versions": {"data": [{"type": "gameCenterAchievementVersions", "id": "${v1}"}]},
                },
            },
            "included": [{"type": "gameCenterAchievementVersions", "id": "${v1}"}],
        })
        if status not in (200, 201):
            return fail(f"create achievement {vendor}")
        item_id = created["data"]["id"]
        print("  created " + item_id)
    version = version_of("gameCenterAchievements", item_id, created)
    if not version:
        return fail(f"find the version of achievement {vendor}")
    texts = everything(f"/v2/gameCenterAchievementVersions/{version}/localizations") or []
    text = next((t for t in texts if t["attributes"].get("locale") == LOCALE), None)
    if text:
        print("  text already there")
    else:
        status, body = call("POST", "/v2/gameCenterAchievementLocalizations", {"data": {
            "type": "gameCenterAchievementLocalizations",
            "attributes": {
                "locale": LOCALE,
                "name": spec["name"],
                "beforeEarnedDescription": spec["before"],
                "afterEarnedDescription": spec["after"],
            },
            "relationships": {"version": {"data": {"type": "gameCenterAchievementVersions", "id": version}}},
        }})
        if status not in (200, 201):
            return fail(f"add text to achievement {vendor}")
        text = body["data"]
        print("  text added")
    status, body = call("GET", f"/v2/gameCenterAchievementLocalizations/{text['id']}/image", quiet=True)
    if status == 200 and body.get("data"):
        return print("  picture already there")
    name = spec["id"] + ".png"
    with open(os.path.join(HERE, "badges", name), "rb") as f:
        data = f.read()
    status, body = call("POST", "/v2/gameCenterAchievementImages", {"data": {
        "type": "gameCenterAchievementImages",
        "attributes": {"fileName": name, "fileSize": len(data)},
        "relationships": {"localization": {"data": {"type": "gameCenterAchievementLocalizations", "id": text["id"]}}},
    }})
    if status not in (200, 201):
        return fail(f"reserve the picture for achievement {vendor}")
    if not upload(body["data"], data):
        return fail(f"upload the picture for achievement {vendor}")
    print("  picture added")


def by_vendor(items):
    return {i["attributes"].get("vendorIdentifier"): i for i in items or []}


def main():
    with open(os.path.join(HERE, "catalog.json")) as f:
        catalog = json.load(f)
    capability()
    gc = detail()
    print("Game Center detail " + gc)
    boards = by_vendor(everything(f"/v1/gameCenterDetails/{gc}/gameCenterLeaderboardsV2?limit=200"))
    badges = by_vendor(everything(f"/v1/gameCenterDetails/{gc}/gameCenterAchievementsV2?limit=200"))
    only = sys.argv[1:]
    for spec in catalog["leaderboards"]:
        if not only or spec["id"] in only:
            leaderboard(gc, spec, boards)
    for spec in catalog["achievements"]:
        if not only or "poppie.badge." + spec["id"] in only:
            achievement(gc, spec, badges)
    print("\nIn App Store Connect now:")
    for kind, path in (("leaderboard", "gameCenterLeaderboardsV2"), ("achievement", "gameCenterAchievementsV2")):
        for item in everything(f"/v1/gameCenterDetails/{gc}/{path}?limit=200") or []:
            print(f"  {kind} {item['attributes'].get('vendorIdentifier')}")
    if problems:
        print("\nNot done:")
        for p in problems:
            print("  - " + p)
        sys.exit(1)
    print("\nAll set.")


if __name__ == "__main__":
    main()
