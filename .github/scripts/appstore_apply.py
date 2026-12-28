"""The writing half of appstore_listing.py: version, texts, screenshots, build. Never submits."""
import glob
import hashlib
import os
import time

from appstore_listing import app_id, call, get, rel

EDITABLE = {"PREPARE_FOR_SUBMISSION", "DEVELOPER_REJECTED", "REJECTED", "METADATA_REJECTED", "INVALID_BINARY"}
VERSION_FIELDS = ("description", "keywords", "promotionalText", "whatsNew", "supportUrl", "marketingUrl")
INFO_FIELDS = ("name", "subtitle", "privacyPolicyUrl")


def the_version(app, wanted):
    """The version being prepared, renamed to `wanted` (Apple allows one at a time), or a new one."""
    for v in get(f"/apps/{app}/appStoreVersions", **{"filter[platform]": "IOS", "limit": 10})["data"]:
        a = v["attributes"]
        if a["versionString"] == wanted or a.get("appStoreState") in EDITABLE:
            if a["versionString"] != wanted:
                print(f"Version {a['versionString']} renamed {wanted}")
                call("PATCH", f"/appStoreVersions/{v['id']}", {"data": {"type": "appStoreVersions", "id": v["id"], "attributes": {"versionString": wanted}}})
            return v["id"]
    print(f"Version {wanted} created")
    return call("POST", "/appStoreVersions", {"data": {"type": "appStoreVersions",
        "attributes": {"platform": "IOS", "versionString": wanted},
        "relationships": {"app": rel("apps", app)}}})["data"]["id"]


def upsert(kind, parent_rel, parent_id, existing, locale, attrs):
    """Writes one language's texts: the localization is updated if it exists, made if not."""
    attrs = {k: v for k, v in attrs.items() if v is not None}
    for loc in existing:
        if loc["attributes"]["locale"] == locale:
            call("PATCH", f"/{kind}/{loc['id']}", {"data": {"type": kind, "id": loc["id"], "attributes": attrs}})
            return loc["id"]
    return call("POST", f"/{kind}", {"data": {"type": kind, "attributes": {"locale": locale, **attrs},
        "relationships": {parent_rel: rel(parent_rel + "s", parent_id)}}})["data"]["id"]


def upload_set(loc_id, display, folder):
    """Replaces one screenshot set with the PNGs in `folder`, in name order."""
    files = sorted(glob.glob(os.path.join(folder, "*.png")))
    if not files:
        raise SystemExit(f"::error::no pictures in {folder}")
    sets = get(f"/appStoreVersionLocalizations/{loc_id}/appScreenshotSets")["data"]
    sid = next((s["id"] for s in sets if s["attributes"]["screenshotDisplayType"] == display), None)
    if sid:
        for old in get(f"/appScreenshotSets/{sid}/appScreenshots")["data"]:
            call("DELETE", f"/appScreenshots/{old['id']}")
    else:
        sid = call("POST", "/appScreenshotSets", {"data": {"type": "appScreenshotSets",
            "attributes": {"screenshotDisplayType": display},
            "relationships": {"appStoreVersionLocalization": rel("appStoreVersionLocalizations", loc_id)}}})["data"]["id"]
    ids = []
    for f in files:
        data = open(f, "rb").read()
        shot = call("POST", "/appScreenshots", {"data": {"type": "appScreenshots",
            "attributes": {"fileName": os.path.basename(f), "fileSize": len(data)},
            "relationships": {"appScreenshotSet": rel("appScreenshotSets", sid)}}})["data"]
        for op in shot["attributes"]["uploadOperations"]:
            part = data[op["offset"]: op["offset"] + op["length"]]
            r = __import__("requests").request(op["method"], op["url"], data=part,
                headers={h["name"]: h["value"] for h in op.get("requestHeaders", [])}, timeout=120)
            if r.status_code >= 300:
                raise SystemExit(f"::error::upload of {f} answered {r.status_code}")
        call("PATCH", f"/appScreenshots/{shot['id']}", {"data": {"type": "appScreenshots", "id": shot["id"],
            "attributes": {"uploaded": True, "sourceFileChecksum": hashlib.md5(data).hexdigest()}}})
        ids.append(shot["id"])
    # Apple checks each picture; wait until it has accepted them all
    for _ in range(60):
        states = [get(f"/appScreenshots/{i}")["data"]["attributes"].get("assetDeliveryState", {}).get("state") for i in ids]
        if all(s == "COMPLETE" for s in states):
            break
        if any(s == "FAILED" for s in states):
            raise SystemExit(f"::error::Apple refused a picture in {folder}: {states}")
        time.sleep(5)
    print(f"  {display}: {len(ids)} pictures uploaded from {folder} ({states})")


def apply(listing):
    app = app_id()
    vid = the_version(app, listing["version"])
    # the app's name, subtitle and privacy link live on the app info that is being prepared
    infos = get(f"/apps/{app}/appInfos")["data"]
    info = next((i for i in infos if (i["attributes"].get("appStoreState") or i["attributes"].get("state")) != "READY_FOR_SALE"), infos[0])
    info_locs = get(f"/appInfos/{info['id']}/appInfoLocalizations")["data"]
    for locale, texts in listing["languages"].items():
        if any(k in texts for k in INFO_FIELDS):
            upsert("appInfoLocalizations", "appInfo", info["id"], info_locs, locale, {k: texts.get(k) for k in INFO_FIELDS})
        # read now: adding a language to the app info adds it to the version too
        ver_locs = get(f"/appStoreVersions/{vid}/appStoreVersionLocalizations")["data"]
        loc_id = upsert("appStoreVersionLocalizations", "appStoreVersion", vid, ver_locs, locale, {k: texts.get(k) for k in VERSION_FIELDS})
        print(f"{locale}: texts written")
        for display, folder in (texts.get("screenshots") or {}).items():
            upload_set(loc_id, display, folder)
    # the note for App Review (the contact and sign-in details stay as they are)
    if listing.get("reviewNotes"):
        r = get(f"/appStoreVersions/{vid}/appStoreReviewDetail").get("data")
        if r:
            call("PATCH", f"/appStoreReviewDetails/{r['id']}", {"data": {"type": "appStoreReviewDetails", "id": r["id"], "attributes": {"notes": listing["reviewNotes"]}}})
            print("Review notes written")
    # the build
    builds = get("/builds", **{"filter[app]": app, "filter[version]": listing["build"]})["data"]
    if not builds:
        raise SystemExit(f"::error::build {listing['build']} isn't in App Store Connect")
    call("PATCH", f"/appStoreVersions/{vid}/relationships/build", {"data": {"type": "builds", "id": builds[0]["id"]}})
    print(f"Build {listing['build']} attached to version {listing['version']}. Not submitted for review.")
