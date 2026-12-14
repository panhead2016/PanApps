#!/usr/bin/env python3
"""Keep apps.json in sync with the latest GitHub releases of watched repos.

Stdlib only, so it runs anywhere (GitHub Actions, a PC, Termux).

Reads the watch lists in sync.json (iOS) and sync-tvos.json (Apple TV).
For each watched repo it fetches the
latest release; if that version is not already the top entry in apps.json,
it downloads the .ipa, reads the bundle ID / version / minimum iOS from the
IPA's own Info.plist, and prepends a new versions[] entry pointing at the
upstream release asset. A watch entry may instead carry a "directIpa"
link for a project that publishes its IPA on its own site; the link is
followed to the current versioned file and tracked the same way.
Nothing is copied into this repo - apps.json just tracks the upstream links.

Run: python3 scripts/sync_apps.py
"""

import io
import json
import os
import plistlib
import re
import urllib.error
import urllib.parse
import urllib.request
import zipfile
from datetime import datetime, timezone
from email.utils import parsedate_to_datetime

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))

# Each pair is (source file, watch list file). apps.json is the iOS shelf,
# tvos-apps.json is the Apple TV shelf; both live in this one repo.
PAIRS = [
    ("apps.json", "sync.json"),
    ("tvos-apps.json", "sync-tvos.json"),
]
API = "https://api.github.com"
USER_AGENT = "repo-sync/1.0"


def gh_get_json(url):
    req = urllib.request.Request(
        url,
        headers={
            "Accept": "application/vnd.github+json",
            "User-Agent": USER_AGENT,
        },
    )
    token = os.environ.get("GITHUB_TOKEN")
    if token:
        req.add_header("Authorization", f"Bearer {token}")
    with urllib.request.urlopen(req) as resp:
        return json.loads(resp.read())


def download(url):
    req = urllib.request.Request(url, headers={"User-Agent": USER_AGENT})
    with urllib.request.urlopen(req) as resp:
        return resp.read()


def clean_notes(body, limit=600):
    if not body:
        return ""
    text = body.replace("\r\n", "\n")
    text = re.sub(r"^#{1,6}\s*", "", text, flags=re.M)  # markdown headings
    text = text.replace("**", "").replace("__", "")
    text = re.sub(r"\n{3,}", "\n\n", text).strip()
    if len(text) > limit:
        text = text[:limit].rsplit(" ", 1)[0].rstrip(" .,") + "..."
    return text


def plist_from_bytes(data):
    with zipfile.ZipFile(io.BytesIO(data)) as zf:
        plist_name = next(
            n
            for n in zf.namelist()
            if re.match(r"Payload/[^/]+\.app/Info\.plist$", n)
        )
        return plistlib.loads(zf.read(plist_name))


def read_ipa_info(url):
    return plist_from_bytes(download(url))


def fetch_direct(url):
    """Download a file, following redirects.

    Returns (final_url, headers, data). The final URL matters: a stable
    "latest" link usually resolves to a versioned file, and the
    versioned URL is what belongs in the source.
    """
    req = urllib.request.Request(url, headers={"User-Agent": USER_AGENT})
    with urllib.request.urlopen(req) as resp:
        return resp.geturl(), resp.headers, resp.read()


def http_date_to_iso(value):
    if not value:
        return None
    try:
        dt = parsedate_to_datetime(value)
    except (TypeError, ValueError):
        return None
    if dt is None:
        return None
    if dt.tzinfo is None:
        dt = dt.replace(tzinfo=timezone.utc)
    return dt.astimezone(timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")


def find_app(source, watch_entry):
    apps = source.get("apps", [])
    bundle_id = watch_entry.get("bundleIdentifier")
    if bundle_id:
        for app in apps:
            if app.get("bundleIdentifier") == bundle_id:
                return app
    name = watch_entry.get("name")
    if name:
        for app in apps:
            if app.get("name") == name:
                return app
    return None


def fix_icon_url(app):
    """Point iconURL at icons/<app>.png in this repo, when running in Actions."""
    gh_repo = os.environ.get("GITHUB_REPOSITORY")
    if not gh_repo:
        return False
    branch = os.environ.get("GITHUB_REF_NAME") or "main"
    slug = re.sub(r"[^a-z0-9]+", "-", app.get("name", "").lower()).strip("-")
    icon_rel = f"icons/{slug}.png"
    if not os.path.exists(os.path.join(ROOT, icon_rel)):
        return False
    url = f"https://raw.githubusercontent.com/{gh_repo}/{branch}/{icon_rel}"
    if app.get("iconURL") != url:
        app["iconURL"] = url
        print(f"  icon: set to {url}")
        return True
    return False


def pick_asset(assets, watch_entry):
    """Choose which .ipa in a release belongs to this watch entry.

    A release can hold several IPAs (for example one iOS build and one
    tvOS build). A watch entry may pin an exact asset name ("asset") or
    a substring ("assetContains"); otherwise the largest .ipa wins.
    """
    exact = watch_entry.get("asset")
    if exact:
        for asset in assets:
            if asset["name"] == exact:
                return asset
        return None
    contains = watch_entry.get("assetContains")
    if contains:
        matches = [
            a for a in assets if contains.lower() in a["name"].lower()
        ]
        return max(matches, key=lambda a: a["size"]) if matches else None
    return max(assets, key=lambda a: a["size"])


def latest_release(repo, watch_entry):
    """Fetch the release a watch entry should track.

    Normally that is GitHub's "latest" release, which ignores
    prereleases. A watch entry with "includePrereleases" instead takes
    the newest release of any kind - for projects whose current builds
    are published only as prereleases.
    """
    try:
        if watch_entry.get("includePrereleases"):
            releases = gh_get_json(f"{API}/repos/{repo}/releases?per_page=1")
            return releases[0] if releases else None
        return gh_get_json(f"{API}/repos/{repo}/releases/latest")
    except urllib.error.HTTPError as err:
        if err.code == 404:
            # Archived upstream, or every release deleted (cranci1/Sora,
            # Dec 2026): there is no latest release to track. Skip this
            # app instead of crashing the whole sync.
            print("  no latest release upstream (404); skipped")
            return None
        raise


def url_status(url):
    """HEAD-check a download URL. True = live, False = confirmed 404,
    None = could not tell (transient error - never repair on a guess)."""
    req = urllib.request.Request(
        url, headers={"User-Agent": USER_AGENT}, method="HEAD"
    )
    try:
        with urllib.request.urlopen(req) as resp:
            return True if resp.status == 200 else None
    except urllib.error.HTTPError as err:
        return False if err.code == 404 else None
    except Exception:
        return None


def all_releases(repo):
    """Fetch up to 30 recent releases (any kind) for a repo."""
    try:
        data = gh_get_json(f"{API}/repos/{repo}/releases?per_page=30")
    except Exception as err:
        print(f"  could not list releases for repair scan: {err}")
        return []
    return data if isinstance(data, list) else []


def repair_broken_link(source, watch_entry):
    """Repair a watched app whose top download link has gone 404.

    Some upstreams (notably mrdrvt99/YouProEXTRA) delete and re-upload
    releases under new tags without bumping the app version, so the
    version-only check in sync_one says "already current" while the
    link in the source is dead. This pass HEAD-checks the top entry's
    URL; on a confirmed 404 it scans all recent releases of the repo
    for a matching asset whose IPA still carries the same version and,
    if found, swaps URL/size/date/notes in place. Dead older version
    entries are pruned (a 404 link is useless in the source). If no
    same-version replacement exists, the break is reported so it does
    not stay silent.

    Returns (changed, update_or_None).
    """
    if watch_entry.get("directIpa"):
        return False, None
    repo = watch_entry.get("repo")
    if not repo:
        return False, None
    app = find_app(source, watch_entry)
    if app is None or not app.get("versions"):
        return False, None

    changed = False
    update = None
    top = app["versions"][0]
    top_url = top.get("downloadURL")
    if not top_url:
        return False, None

    status = url_status(top_url)
    if status is not False:
        # Top link is live (or unverifiable) - still prune any older
        # entries that are confirmed dead, quietly fixing the source.
        kept = [top]
        for entry in app["versions"][1:]:
            old_url = entry.get("downloadURL")
            if old_url and url_status(old_url) is False:
                print(
                    f"  pruned dead old version {entry.get('version')} "
                    f"for {app['name']}"
                )
                changed = True
            else:
                kept.append(entry)
        if changed:
            app["versions"] = kept
        return changed, None

    print(f"  BROKEN LINK for {app['name']} {top.get('version')}: {top_url}")
    current_version = top.get("version")
    replacement = None
    for release in all_releases(repo):
        assets = [
            a for a in release.get("assets", []) if a["name"].lower().endswith(".ipa")
        ]
        if not assets:
            continue
        asset = pick_asset(assets, watch_entry)
        if asset is None:
            continue
        candidate_url = asset["browser_download_url"]
        if candidate_url == top_url:
            continue
        try:
            info = read_ipa_info(candidate_url)
        except Exception as err:
            print(f"  repair candidate unreadable ({asset['name']}): {err}")
            continue
        cand_version = info.get("CFBundleShortVersionString")
        if cand_version != current_version:
            continue
        replacement = (release, asset, info)
        break

    if replacement is None:
        return False, {
            "name": app["name"],
            "from": current_version,
            "to": current_version,
            "url": top_url,
            "broken": True,
        }

    release, asset, info = replacement
    top["downloadURL"] = asset["browser_download_url"]
    top["size"] = asset["size"]
    if release.get("published_at"):
        top["date"] = release["published_at"]
    notes = clean_notes(release.get("body"))
    if notes:
        top["localizedDescription"] = notes
    min_os = info.get("MinimumOSVersion")
    if min_os:
        top["minOSVersion"] = min_os
    print(
        f"  repaired {app['name']} {current_version}: "
        f"{top_url} -> {asset['browser_download_url']}"
    )

    # Prune other entries that are confirmed dead.
    kept = [top]
    for entry in app["versions"][1:]:
        old_url = entry.get("downloadURL")
        if old_url and url_status(old_url) is False:
            print(
                f"  pruned dead old version {entry.get('version')} "
                f"for {app['name']}"
            )
        else:
            kept.append(entry)
    app["versions"] = kept

    return True, {
        "name": app["name"],
        "from": current_version,
        "to": current_version,
        "url": asset["browser_download_url"],
        "repair": True,
        "old_url": top_url,
    }


def matching_asset(release, watch_entry):
    """The .ipa asset in a release that a watch entry tracks, or None."""
    assets = [
        a for a in release.get("assets", []) if a["name"].lower().endswith(".ipa")
    ]
    if not assets:
        return None
    return pick_asset(assets, watch_entry)


def _version_parts(value):
    """Leading numeric version as a tuple, or None if not comparable.

    Handles the versions these sources actually carry ("21.49.5",
    "v2.1.4b29", "0.6.10-beta"); suffixes after the numeric part are
    ignored, so equal numeric versions are never called a downgrade.
    """
    if value is None:
        return None
    match = re.match(r"^[vV]?(\d+(?:\.\d+)*)", str(value).strip())
    if not match:
        return None
    return tuple(int(part) for part in match.group(1).split("."))


def compare_versions(candidate, current):
    """-1/0/1 for candidate vs current, or None if not comparable."""
    a = _version_parts(candidate)
    b = _version_parts(current)
    if a is None or b is None:
        return None
    width = max(len(a), len(b))
    a += (0,) * (width - len(a))
    b += (0,) * (width - len(b))
    return (a > b) - (a < b)


def is_downgrade(candidate, current):
    return compare_versions(candidate, current) == -1


def version_hint(release, asset):
    """Dotted version suggested by an asset name or tag, or None.

    Only a filter to avoid downloading every IPA in a repo (for
    example YouTubePlus_21.49.5_6.0.1.ipa); the IPA's own Info.plist
    version is always what gets verified before anything is used.
    """
    for text in (asset.get("name", ""), release.get("tag_name", "")):
        match = re.search(r"(?<!\d)(\d+\.\d+(?:\.\d+)*)(?!\d)", text)
        if match:
            return match.group(1)
    return None


def newer_recent_release(repo, watch_entry, current, exclude_url):
    """Newest recent release of this app verified newer than current.

    Used when the release first selected turns out to be older than
    what the source already has: a repo-wide "latest" pointer (or the
    first matching release in a multi-app repo) can point at an older
    build, so scan the repo's recent releases for this app itself
    instead of trusting that pointer. Returns
    (release, asset, info, version) or None.
    """
    for candidate in all_releases(repo):
        asset = matching_asset(candidate, watch_entry)
        if asset is None or asset["browser_download_url"] == exclude_url:
            continue
        hint = version_hint(candidate, asset)
        if hint is None or compare_versions(hint, current) != 1:
            continue
        try:
            info = read_ipa_info(asset["browser_download_url"])
        except Exception as err:
            print(f"  newer candidate unreadable ({asset['name']}): {err}")
            continue
        version = info.get("CFBundleShortVersionString") or hint
        if compare_versions(version, current) == 1:
            return candidate, asset, info, version
    return None


def sync_one(source, watch_entry):
    repo = watch_entry["repo"]
    print(f"{repo}:")
    release = latest_release(repo, watch_entry)
    if release is None:
        print("  no releases found; skipped")
        return False, None
    tag = release["tag_name"]
    tag_version = tag[1:] if tag[:1] in ("v", "V") else tag

    assets = [
        a for a in release.get("assets", []) if a["name"].lower().endswith(".ipa")
    ]
    if not assets:
        print(f"  no .ipa asset in release {tag}; skipped")
        return False, None
    asset = pick_asset(assets, watch_entry)
    if asset is None:
        wanted = watch_entry.get("asset") or watch_entry.get("assetContains")
        print(f"  no asset matching {wanted!r} in release {tag}; skipped")
        return False, None

    app = find_app(source, watch_entry)
    changed = False
    update = None
    current = None
    if app and app.get("versions"):
        current = app["versions"][0].get("version")

    if current == tag_version:
        print(f"  already at {tag_version}")
    else:
        info = read_ipa_info(asset["browser_download_url"])
        version = info.get("CFBundleShortVersionString") or tag_version
        if current is not None and version == current:
            # The tag's spelling differs from the IPA's own version (for
            # example a "-beta" suffix in the tag). Already current - do
            # not prepend a duplicate entry.
            print(f"  already at {version} (tag says {tag_version})")
            if app is not None and fix_icon_url(app):
                changed = True
            return changed, None
        if current is not None and is_downgrade(version, current):
            # Never prepend a downgrade. The selected release is older
            # than the source (for example a multi-app repo whose
            # "latest" matching build is an older upload), so scan the
            # repo's recent releases for a verified newer build of
            # this app and keep the current entry if there is none.
            print(
                f"  selected {version} is older than current {current}; "
                "scanning recent releases"
            )
            replacement = newer_recent_release(
                repo, watch_entry, current, asset["browser_download_url"]
            )
            if replacement is None:
                print(f"  no newer build found; keeping {current}")
                if app is not None and fix_icon_url(app):
                    changed = True
                return changed, None
            release, asset, info, version = replacement
            print(f"  using newer release {release['tag_name']} ({version})")
        if app is None:
            app = {
                "name": info.get("CFBundleDisplayName")
                or info.get("CFBundleName")
                or watch_entry.get("name")
                or repo.split("/")[-1],
                "bundleIdentifier": info.get("CFBundleIdentifier"),
                "developerName": repo.split("/")[0],
                "versions": [],
            }
            source.setdefault("apps", []).append(app)
            print(f"  new app entry: {app['name']} ({app['bundleIdentifier']})")
        entry = {
            "version": version,
            "date": release.get("published_at"),
            "size": asset["size"],
            "downloadURL": asset["browser_download_url"],
        }
        notes = clean_notes(release.get("body"))
        if notes:
            entry["localizedDescription"] = notes
        min_os = info.get("MinimumOSVersion")
        if min_os:
            entry["minOSVersion"] = min_os
        app.setdefault("versions", []).insert(0, entry)
        changed = True
        update = {
            "name": app["name"],
            "from": current,
            "to": version,
            "url": asset["browser_download_url"],
        }
        print(f"  updated: {current or 'none'} -> {version}")

    if app is not None and fix_icon_url(app):
        changed = True
    return changed, update


def sync_direct(source, watch_entry):
    """Track an IPA published on a project's own site.

    The watch entry's "directIpa" is a stable link that redirects to the
    current versioned file. The IPA is downloaded, its version is read
    from its own Info.plist, and a new entry - pointing at the versioned
    URL the link resolved to - is prepended when the version changes.
    """
    url = watch_entry["directIpa"]
    print(f"{watch_entry.get('name') or url} (direct link):")
    final_url, headers, data = fetch_direct(url)
    info = plist_from_bytes(data)
    version = info.get("CFBundleShortVersionString")
    if not version:
        print("  IPA has no version string; skipped")
        return False, None

    app = find_app(source, watch_entry)
    current = None
    if app and app.get("versions"):
        current = app["versions"][0].get("version")

    if current == version:
        print(f"  already at {version}")
        if app is not None and fix_icon_url(app):
            return True, None
        return False, None

    if current is not None and is_downgrade(version, current):
        # A direct "latest" link can also roll back; never prepend it.
        print(f"  direct link has {version}, older than current {current}; keeping current")
        if app is not None and fix_icon_url(app):
            return True, None
        return False, None

    if app is None:
        app = {
            "name": info.get("CFBundleDisplayName")
            or info.get("CFBundleName")
            or watch_entry.get("name")
            or "App",
            "bundleIdentifier": info.get("CFBundleIdentifier"),
            "developerName": watch_entry.get("developerName")
            or urllib.parse.urlparse(url).netloc,
            "versions": [],
        }
        source.setdefault("apps", []).append(app)
        print(f"  new app entry: {app['name']} ({app['bundleIdentifier']})")
    entry = {
        "version": version,
        "date": http_date_to_iso(headers.get("Last-Modified"))
        or datetime.now(timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ"),
        "size": len(data),
        "downloadURL": final_url,
    }
    min_os = info.get("MinimumOSVersion")
    if min_os:
        entry["minOSVersion"] = min_os
    app.setdefault("versions", []).insert(0, entry)
    update = {
        "name": app["name"],
        "from": current,
        "to": version,
        "url": final_url,
    }
    print(f"  updated: {current or 'none'} -> {version}")
    return True, update


def sync_pair(source_name, watch_name):
    """Sync one source file against its watch list. Returns update dicts."""
    source_path = os.path.join(ROOT, source_name)
    watch_path = os.path.join(ROOT, watch_name)
    if not os.path.exists(source_path) or not os.path.exists(watch_path):
        print(f"{source_name}: no watch list yet, skipped")
        return []
    with open(watch_path, encoding="utf-8") as fh:
        watch = json.load(fh)["watch"]
    with open(source_path, encoding="utf-8") as fh:
        source = json.load(fh)

    changed = False
    updates = []
    for watch_entry in watch:
        try:
            if watch_entry.get("directIpa"):
                one_changed, update = sync_direct(source, watch_entry)
            else:
                one_changed, update = sync_one(source, watch_entry)
                # Same-version link repair: an upstream can move a file
                # without bumping the version, which sync_one cannot see.
                repair_changed, repair_update = repair_broken_link(
                    source, watch_entry
                )
                one_changed = one_changed or repair_changed
                if repair_update:
                    updates.append(repair_update)
        except Exception as err:
            # One dead or misbehaving upstream must never stop the rest
            # of the shelf (or the tvOS pair) from being checked.
            name = watch_entry.get("repo") or watch_entry.get("name") or "?"
            print(f"{name}: sync failed ({err}); continuing")
            continue
        changed = changed or one_changed
        if update:
            updates.append(update)

    if changed:
        with open(source_path, "w", encoding="utf-8") as fh:
            json.dump(source, fh, indent=2, ensure_ascii=False)
            fh.write("\n")
        print(f"{source_name} updated")
    else:
        print(f"{source_name} unchanged")
    return updates


def main():
    report_path = os.path.join(ROOT, "update-report.md")
    if os.path.exists(report_path):
        os.remove(report_path)

    updates = []
    for source_name, watch_name in PAIRS:
        updates += sync_pair(source_name, watch_name)

    if updates:
        lines = ["A new version was added to your FlareStore repo:", ""]
        for update in updates:
            if update.get("broken"):
                lines.append(
                    f"- **{update['name']}** {update['to']} download link "
                    f"is BROKEN (404) and no replacement was found upstream"
                )
            elif update.get("repair"):
                lines.append(
                    f"- **{update['name']}** {update['to']} link repaired "
                    f"(upstream moved the file; version unchanged)"
                )
            elif update["from"]:
                lines.append(
                    f"- **{update['name']}** {update['to']} is ready "
                    f"(was {update['from']})"
                )
            else:
                lines.append(f"- **{update['name']}** {update['to']} was added")
            lines.append(f"  Download: {update['url']}")
        lines += ["", "Open FlareStore and tap Update to install it."]
        with open(report_path, "w", encoding="utf-8") as fh:
            fh.write("\n".join(lines) + "\n")
        print("update-report.md written")


if __name__ == "__main__":
    main()
