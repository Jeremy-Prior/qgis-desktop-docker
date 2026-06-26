#!/usr/bin/env bash
# Entrypoint wrapper for the QGIS Desktop Docker container.
#
# Clears stale X server lock files before delegating to the real start-desktop
# script. This prevents crash-restart loops when Docker restarts the container
# and a /tmp/.X1-lock file remains from the previous session.
#
# :copyright: (c) 2026 Kartoza (Pty) Ltd
# :license: GPL-2.0, see LICENSE for more details.
# :author: Kartoza

DISPLAY_NUM="${DISPLAY:-:1}"
DISPLAY_NUM="${DISPLAY_NUM#:}"

echo "==> Cleaning up stale X server locks (display :${DISPLAY_NUM})..."
rm -f "/tmp/.X${DISPLAY_NUM}-lock"
rm -f "/tmp/.X11-unix/X${DISPLAY_NUM}"

# Clean up session state to prevent XFCE session restore errors
rm -rf "/home/user/.cache/xfce4-session"
rm -f "/home/user/.ICEauthority"
rm -rf "/tmp/.ICE-unix"

# Execute the customized start-desktop script we mounted into the container.
exec /start-desktop.sh
