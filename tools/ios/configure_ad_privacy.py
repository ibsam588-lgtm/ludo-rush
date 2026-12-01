"""Install Ludo Cheer's public InMobi Choice application code for the iOS build."""

import argparse
import os
from pathlib import Path
import plistlib
import re


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("info_plist", type=Path)
    args = parser.parse_args()

    code = os.environ.get("IOS_INMOBI_CMP_CODE", "").strip().removeprefix("p-")
    if not re.fullmatch(r"[A-Za-z0-9_-]+", code):
        parser.error("Missing or invalid IOS_INMOBI_CMP_CODE")

    info = plistlib.loads(args.info_plist.read_bytes())
    info["LudoInMobiCMPCode"] = code
    args.info_plist.write_bytes(plistlib.dumps(info, sort_keys=False))


if __name__ == "__main__":
    main()
