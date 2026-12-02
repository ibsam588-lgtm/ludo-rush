"""Check Apple's privacy tracking key requirements in an app bundle or IPA."""

import argparse
from pathlib import Path
import plistlib
import re
from zipfile import ZipFile


MANIFEST = "PrivacyInfo.xcprivacy"
HOST = re.compile(r"[a-z0-9](?:[a-z0-9-]*[a-z0-9])?(?:\.[a-z0-9](?:[a-z0-9-]*[a-z0-9])?)+", re.IGNORECASE | re.ASCII)


def check_manifest(contents):
    manifest = plistlib.loads(contents)
    if not isinstance(manifest, dict):
        raise ValueError("Privacy manifest must be a dictionary")

    tracking = manifest.get("NSPrivacyTracking", False)
    if not isinstance(tracking, bool):
        raise ValueError("NSPrivacyTracking must be a Boolean")

    domains = manifest.get("NSPrivacyTrackingDomains", [])
    if not isinstance(domains, list) or any(
        not isinstance(domain, str) or not HOST.fullmatch(domain) for domain in domains
    ):
        raise ValueError("NSPrivacyTrackingDomains must be an array of domain names")
    if tracking and not domains:
        raise ValueError("NSPrivacyTracking=true requires at least one tracking domain")
    if domains and not tracking:
        raise ValueError("Tracking domains require NSPrivacyTracking=true")


def check_manifests(paths, read):
    errors = []
    for path in paths:
        try:
            check_manifest(read(path))
        except (ValueError, plistlib.InvalidFileException) as error:
            errors.append(f"{path}: {error}")
    if errors:
        raise ValueError("\n".join(errors))
    return len(paths)


def check_bundle(path):
    if path.is_dir():
        if not (path / MANIFEST).is_file():
            raise ValueError(f"Missing app-level {MANIFEST} in {path}")
        return check_manifests(sorted(path.rglob(MANIFEST)), Path.read_bytes)

    with ZipFile(path) as archive:
        entries = archive.namelist()
        roots = [name for name in entries if re.fullmatch(rf"Payload/[^/]+\.app/{re.escape(MANIFEST)}", name)]
        if len(roots) != 1:
            raise ValueError(f"Expected one app-level {MANIFEST} in {path}")
        app_prefix = roots[0].removesuffix(MANIFEST)
        manifests = [name for name in entries if name.startswith(app_prefix) and name.endswith(f"/{MANIFEST}")]
        return check_manifests(manifests, archive.read)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("bundle", type=Path)
    args = parser.parse_args()
    try:
        count = check_bundle(args.bundle)
    except ValueError as error:
        parser.exit(1, f"Invalid privacy tracking information:\n{error}\n")
    print(f"Verified privacy tracking declarations in {count} manifest(s).")
