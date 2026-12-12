"""Write an AltStore / SideStore source (apps.json) for a Rebel Run build.

Used by CI after it builds the IPA:

    python3 tools/make_altstore_source.py --app build/.../RebelRun.app --ipa build/RebelRun.ipa \
        --version 1.0 --build 42 --download-url https://github.com/<repo>/releases/download/<tag>/RebelRun.ipa \
        --repo alongott15/rebel-run --out build/altstore-source.json

Entitlements and privacy descriptions are read from the build itself, so the source always
declares exactly what the app asks for (AltStore refuses apps that ask for more).
"""

from __future__ import annotations

import argparse
import json
import plistlib
from datetime import UTC, datetime
from pathlib import Path

ENTITLEMENTS = Path(__file__).resolve().parents[1] / "RebelRun" / "RebelRun.entitlements"

DESCRIPTION = (
    "Rebel Run turns marathon training into a space-opera campaign. The Dominion of Stillness jams "
    "every transmission, so the Rebellion carries its messages on foot — and you are its newest courier.\n\n"
    "• A training plan built for returning runners, from run/walk to 42.195 km\n"
    "• Background GPS with a Lock Screen & Dynamic Island Live Activity\n"
    "• A voice crew of original characters, interval cues and haptics\n"
    "• Boss fights on long runs, planets to liberate, XP, ranks, badges and a hangar\n"
    "• Med-bay recovery check-ins, Apple Health, Spotify mission soundtracks\n\n"
    "Needs your own Rebel Run server (see the project README)."
)


def build_source(app: Path, ipa: Path, version: str, build: str, download_url: str, repo: str) -> dict:
    info = plistlib.loads((app / "Info.plist").read_bytes())
    privacy = {k: v for k, v in sorted(info.items()) if k.startswith("NS") and k.endswith("UsageDescription")}
    entitlements = sorted(plistlib.loads(ENTITLEMENTS.read_bytes()).keys())
    raw = f"https://raw.githubusercontent.com/{repo}/main"
    shots = ["12-dashboard", "10-transmission-intro", "16-live-run", "18-reward", "21-galaxy-map", "23-galaxy-hangar"]
    now = datetime.now(UTC).strftime("%Y-%m-%dT%H:%M:%SZ")
    size = ipa.stat().st_size
    bundle_id = info["CFBundleIdentifier"]
    min_os = info.get("MinimumOSVersion", "17.0")
    icon = f"{raw}/ios/RebelRun/Resources/Assets.xcassets/AppIcon.appiconset/AppIcon.png"
    notes = f"Build {build} from {repo}."
    return {
        "name": "Rebel Run",
        "identifier": f"io.github.{repo.split('/')[0].lower()}.rebelrun",
        "subtitle": "Marathon training, the Rebel way",
        "description": "Builds of the Rebel Run iPhone app, published automatically by CI.",
        "iconURL": icon,
        "website": f"https://github.com/{repo}",
        "tintColor": "#49e6ff",
        "featuredApps": [bundle_id],
        "apps": [
            {
                "name": "Rebel Run",
                "bundleIdentifier": bundle_id,
                "developerName": repo.split("/")[0],
                "subtitle": "A marathon quest across the galaxy",
                "localizedDescription": DESCRIPTION,
                "iconURL": icon,
                "tintColor": "#49e6ff",
                "category": "lifestyle",
                "screenshots": [f"{raw}/docs/screenshots/ios/{s}.jpg" for s in shots],
                "versions": [
                    {
                        "version": version,
                        "buildVersion": str(build),
                        "date": now,
                        "localizedDescription": notes,
                        "downloadURL": download_url,
                        "size": size,
                        "minOSVersion": min_os,
                    }
                ],
                "appPermissions": {"entitlements": entitlements, "privacy": privacy},
                # Legacy fields for older AltStore / SideStore releases.
                "version": version,
                "versionDate": now,
                "versionDescription": notes,
                "downloadURL": download_url,
                "size": size,
            }
        ],
        "news": [],
    }


def main() -> None:
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument("--app", type=Path, required=True)
    p.add_argument("--ipa", type=Path, required=True)
    p.add_argument("--version", required=True)
    p.add_argument("--build", required=True)
    p.add_argument("--download-url", required=True)
    p.add_argument("--repo", required=True)
    p.add_argument("--out", type=Path, required=True)
    a = p.parse_args()
    source = build_source(a.app, a.ipa, a.version, a.build, a.download_url, a.repo)
    a.out.write_text(json.dumps(source, indent=2, ensure_ascii=False) + "\n")
    app = source["apps"][0]
    print(f"wrote {a.out}: {app['bundleIdentifier']} {a.version} ({a.build}), "
          f"{len(app['appPermissions']['privacy'])} privacy keys, entitlements {app['appPermissions']['entitlements']}")


if __name__ == "__main__":
    main()
