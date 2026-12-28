"""Scout's App Store listing, through the App Store Connect API (the key in the repository's secrets).

  python3 appstore_listing.py show                 print what the listing holds now (changes nothing)
  python3 appstore_listing.py apply LISTING.json   make the version, write each language's text,
                                                   upload the screenshots, attach the build

LISTING.json (ScoutApp/tools/appstore/listing.json) holds the version, the build and, per language,
the texts and the folder of 6.3" pages. Nothing is submitted for review: that stays a person's click.
Safe to run again: texts are overwritten, screenshot sets are replaced.
"""
import hashlib
import json
import os
import sys
import time

import jwt
import requests

API = "https://api.appstoreconnect.apple.com/v1"
BUNDLE_ID = "com.ralphgeb.scout"


def token() -> str:
    now = int(time.time())
    return jwt.encode(
        {"iss": os.environ["ASC_ISSUER_ID"].strip(), "iat": now, "exp": now + 1200, "aud": "appstoreconnect-v1"},
        os.environ["ASC_PRIVATE_KEY"], algorithm="ES256",
        headers={"kid": os.environ["ASC_KEY_ID"].strip(), "typ": "JWT"},
    )


S = requests.Session()
S.headers.update({"Authorization": f"Bearer {token()}", "Content-Type": "application/json"})


def call(method, path, body=None, ok=(200, 201, 204), **params):
    url = path if path.startswith("http") else f"{API}{path}"
    r = S.request(method, url, params=params or None, json=body, timeout=120)
    if r.status_code not in ok:
        raise SystemExit(f"::error::{method} {path} answered {r.status_code}: {r.text[:900]}")
    return r.json() if r.text else {}


def get(path, **params):
    return call("GET", path, **params)


def rel(kind, ident):
    return {"data": {"type": kind, "id": ident}}


def app_id():
    return get("/apps", **{"filter[bundleId]": BUNDLE_ID})["data"][0]["id"]


def show():
    app = app_id()
    print("App", app)
    for info in get(f"/apps/{app}/appInfos")["data"]:
        print(f"\nApp info {info['id']}  state={info['attributes'].get('appStoreState') or info['attributes'].get('state')}")
        for loc in get(f"/appInfos/{info['id']}/appInfoLocalizations")["data"]:
            a = loc["attributes"]
            print(f"  [{a['locale']}] name={a.get('name')!r} subtitle={a.get('subtitle')!r} privacy={a.get('privacyPolicyUrl')!r}")
    vers = get(f"/apps/{app}/appStoreVersions", **{"filter[platform]": "IOS", "limit": 6})["data"]
    for v in vers:
        a = v["attributes"]
        print(f"\nVersion {a['versionString']}  state={a.get('appStoreState')}  id={v['id']}")
        b = get(f"/appStoreVersions/{v['id']}/build").get("data")
        print("  build:", b and b["attributes"].get("version"))
    if vers:
        v = vers[0]
        for loc in get(f"/appStoreVersions/{v['id']}/appStoreVersionLocalizations")["data"]:
            a = loc["attributes"]
            print(f"\n=== {a['locale']} (version {v['attributes']['versionString']}) ===")
            for k in ("promotionalText", "description", "keywords", "whatsNew", "supportUrl", "marketingUrl"):
                print(f"--- {k}:\n{a.get(k)}")
            for s in get(f"/appStoreVersionLocalizations/{loc['id']}/appScreenshotSets")["data"]:
                n = len(get(f"/appScreenshotSets/{s['id']}/appScreenshots")["data"])
                print(f"  screenshots {s['attributes']['screenshotDisplayType']}: {n}")
    if vers:
        v = vers[0]
        r = get(f"/appStoreVersions/{v['id']}/appStoreReviewDetail").get("data")
        if r:
            a = r["attributes"]
            print("\nReview details:", {k: (("set" if a.get(k) else None) if k in ("demoAccountName", "demoAccountPassword", "contactEmail", "contactPhone", "contactFirstName", "contactLastName") else a.get(k)) for k in a})
        else:
            print("\nReview details: none")
        print("Copyright:", v["attributes"].get("copyright"), " release:", v["attributes"].get("releaseType"))
    builds = get("/builds", **{"filter[app]": app, "sort": "-uploadedDate", "limit": 5})["data"]
    print("\nLatest builds:", [(b["attributes"]["version"], b["attributes"].get("processingState")) for b in builds])


if __name__ == "__main__":
    if sys.argv[1:2] == ["show"]:
        show()
    elif sys.argv[1:2] == ["apply"]:
        from appstore_apply import apply   # noqa: E402  (kept apart: the writing half)
        apply(json.load(open(sys.argv[2])))
    else:
        raise SystemExit(__doc__)
