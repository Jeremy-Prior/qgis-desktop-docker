#!/usr/bin/env bash
# Per-user QGIS Desktop container management script.
#
# Each user gets their own isolated Docker container with a unique port,
# password, and persistent home volume. Users can only reach their own
# container because each one is password-protected and on a distinct port.
#
# Usage:
#   ./manage-users.sh add    <username> <port> <password>
#   ./manage-users.sh remove <username>
#   ./manage-users.sh start  <username>
#   ./manage-users.sh stop   <username>
#   ./manage-users.sh list
#   ./manage-users.sh status <username>
#
# Example:
#   ./manage-users.sh add    alice 8443 secret123
#   ./manage-users.sh add    bob   8444 hunter456
#   ./manage-users.sh list
#   ./manage-users.sh remove alice
#
# :copyright: (c) 2026 Kartoza (Pty) Ltd
# :license: GPL-2.0, see LICENSE for more details.
# :author: Kartoza

set -euo pipefail

# The Docker image to use for all user containers.
IMAGE="${KASM_IMAGE:-ghcr.io/kartoza/qgis-desktop-docker:latest}"

# Resolution and colour depth applied to all user containers.
VNC_RESOLUTION="${VNC_RESOLUTION:-1920x1080}"
VNC_COL_DEPTH="${VNC_COL_DEPTH:-24}"

# --------------------------------------------------------------------------- #
# Helper functions.                                                             #
# --------------------------------------------------------------------------- #

usage() {
  grep '^# Usage' "$0" -A 20 | grep '^#' | sed 's/^# \?//'
  exit 1
}

container_name() {
  # Returns the canonical container name for a given username.
  echo "qgis-${1}"
}

volume_name() {
  # Returns the canonical volume name for a given username.
  echo "qgis-home-${1}"
}

# --------------------------------------------------------------------------- #
# Commands.                                                                     #
# --------------------------------------------------------------------------- #

cmd_add() {
  # Creates and starts a new per-user container.
  local username="${1:?Username required.}"
  local port="${2:?Port required.}"
  local password="${3:?Password required.}"
  local name
  name="$(container_name "$username")"
  local volume
  volume="$(volume_name "$username")"

  if docker inspect "$name" &>/dev/null; then
    echo "ERROR: Container '$name' already exists. Use 'remove' first." >&2
    exit 1
  fi

  echo "Creating container for user '$username' on port $port..."
  docker run \
    --detach \
    --name "$name" \
    --restart unless-stopped \
    --publish "${port}:8443" \
    --volume "${volume}:/home/user" \
    --volume "$(pwd)/entrypoint-wrapper.sh:/entrypoint-wrapper.sh:ro" \
    --volume "$(pwd)/start-desktop.sh:/start-desktop.sh:ro" \
    --volume "$(pwd)/config/xfce4/xfconf/xfce-perchannel-xml/xfce4-session.xml:/etc/xdg/xfce4/xfconf/xfce-perchannel-xml/xfce4-session.xml:ro" \
    --entrypoint /entrypoint-wrapper.sh \
    --env "VNC_AUTH=password" \
    --env "VNC_PW=${password}" \
    --env "VNC_RESOLUTION=${VNC_RESOLUTION}" \
    --env "VNC_COL_DEPTH=${VNC_COL_DEPTH}" \
    --env "VNC_PORT=8443" \
    --env "KASM_CLIPBOARD_UP=false" \
    --env "KASM_CLIPBOARD_DOWN=false" \
    --env "KASM_UPLOAD_ENABLED=false" \
    --env "KASM_DOWNLOAD_ENABLED=false" \
    --env "KASM_PRINTING_ENABLED=false" \
    --env "KASM_IDLE_TIMEOUT=3600" \
    --env "KASM_WATERMARK_ENABLED=false" \
    --env "KASM_BF_THRESHOLD=5" \
    --env "KASM_BF_TIMEOUT=10" \
    --security-opt no-new-privileges:true \
    --cap-drop ALL \
    --cap-add CHOWN \
    --cap-add SETUID \
    --cap-add SETGID \
    --cap-add DAC_OVERRIDE \
    --tmpfs /tmp:size=512m,mode=1777 \
    --tmpfs /run:size=64m,mode=755 \
    "$IMAGE"

  echo ""
  echo "Container '$name' is running."
  echo "  URL:      http://$(hostname -I | awk '{print $1}'):${port}"
  echo "  Password: ${password}"
  echo "  Volume:   ${volume}"
  echo ""
  echo "Share only this URL and password with '${username}'."
  echo "They cannot access any other user's container."
}

cmd_remove() {
  # Stops and removes a user's container. The home volume is preserved.
  local username="${1:?Username required.}"
  local name
  name="$(container_name "$username")"

  echo "Stopping and removing container '$name'..."
  docker stop "$name" 2>/dev/null || true
  docker rm   "$name" 2>/dev/null || true
  echo "Container removed. Home volume '$(volume_name "$username")' is preserved."
  echo "Run 'docker volume rm $(volume_name "$username")' to delete it permanently."
}

cmd_start() {
  # Starts a stopped user container.
  local username="${1:?Username required.}"
  local name
  name="$(container_name "$username")"
  docker start "$name"
  echo "Container '$name' started."
}

cmd_stop() {
  # Stops a running user container without removing it.
  local username="${1:?Username required.}"
  local name
  name="$(container_name "$username")"
  docker stop "$name"
  echo "Container '$name' stopped."
}

cmd_list() {
  # Lists all QGIS user containers and their current status.
  echo "Active QGIS user containers:"
  echo ""
  docker ps -a \
    --filter "name=qgis-" \
    --format "table {{.Names}}\t{{.Status}}\t{{.Ports}}" \
    | column -t
}

cmd_status() {
  # Shows detailed status and connection information for a user's container.
  local username="${1:?Username required.}"
  local name
  name="$(container_name "$username")"
  docker inspect "$name" \
    --format "Name:    {{.Name}}
Status:  {{.State.Status}}
Image:   {{.Config.Image}}
Ports:   {{range \$p, \$b := .NetworkSettings.Ports}}{{range \$b}}{{.HostPort}} -> {{end}}{{end}}"
}

# --------------------------------------------------------------------------- #
# Entry point.                                                                  #
# --------------------------------------------------------------------------- #

case "${1:-}" in
  add)    cmd_add    "${2:-}" "${3:-}" "${4:-}" ;;
  remove) cmd_remove "${2:-}" ;;
  start)  cmd_start  "${2:-}" ;;
  stop)   cmd_stop   "${2:-}" ;;
  list)   cmd_list ;;
  status) cmd_status "${2:-}" ;;
  *)      usage ;;
esac
