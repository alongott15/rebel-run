"""Rebuild deploy/cloud-init-standalone.yaml from deploy/install.sh (run after editing install.sh)."""

from pathlib import Path

import yaml

here = Path(__file__).resolve().parent
script = (here / "install.sh").read_text()
indented = "".join("      " + line if line.strip() else "\n" for line in script.splitlines(True))
doc = """#cloud-config
# Rebel Run — self-contained server setup. Paste this whole file into "User data" / "Cloud config"
# when you create an Ubuntu 24.04 server (smallest size is fine).
#
# 1. CHANGE the invite code below to a phrase only you know (12+ characters: letters, digits, - . _ ~).
# 2. Optional: put your own domain in REBELRUN_DOMAIN (its DNS must already point at the server).
#    Leave it empty for an automatic address: https://<server-ip-with-dashes>.sslip.io
#
# 5–8 minutes after boot, open that address. Progress log on the server: /var/log/rebelrun-install.log

write_files:
  - path: /root/rebelrun-settings.env
    permissions: "0600"
    content: |
      REBELRUN_INVITE_CODE=change-me-to-your-own-phrase
      REBELRUN_DOMAIN=
  - path: /root/rebelrun-install.sh
    permissions: "0700"
    content: |
""" + indented + """
runcmd:
  - [bash, -c, "set -a; . /root/rebelrun-settings.env; set +a; bash /root/rebelrun-install.sh > /var/log/rebelrun-install.log 2>&1"]
"""
out = here / "cloud-init-standalone.yaml"
out.write_text(doc)
embedded = [f for f in yaml.safe_load(doc)["write_files"] if f["path"] == "/root/rebelrun-install.sh"][0]["content"]
assert embedded.rstrip("\n") == script.rstrip("\n"), "embedded script differs from install.sh"
print(f"wrote {out.name} ({len(doc.encode())} bytes)")
