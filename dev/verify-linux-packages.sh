#!/usr/bin/env bash
# Installs, runs and uninstalls both packages. For a throwaway Ubuntu machine with sudo: it changes the system.
set -euo pipefail
dist="$(cd "$1" && pwd)" version="$2"
appimage="$dist/Queravue-$version-linux-x64.AppImage"
unit="$HOME/.config/systemd/user/queravue-agent.service"
export XDG_RUNTIME_DIR="/run/user/$(id -u)"
sudo loginctl enable-linger "$USER"
timeout 30 sh -c 'until [ -S "$XDG_RUNTIME_DIR/bus" ]; do sleep 1; done'

# "! command" does not trip set -e, so absence is checked explicitly.
core_gone() {
  if pgrep -x queravued; then
    echo "queravued is still running"
    exit 1
  fi
}

gui() {
  QUERAVUE_AGENT=off xvfb-run -a "$1" > /tmp/queravue-app.log 2>&1 &
  sleep 20
  pgrep -x queravued
  pkill -x queravue
  sleep 5
  core_gone
  cat /tmp/queravue-app.log
  if grep -q "core lost" /tmp/queravue-app.log; then exit 1; fi
}

agent_up() {
  grep -F "ExecStart=\"$1\" \"agent\" \"run\"" "$unit"
  sleep 10
  systemctl --user is-active queravue-agent
}

nothing_left() {
  test ! -e "$unit"
  test ! -e "$HOME/.config/systemd/user/default.target.wants/queravue-agent.service"
  sleep 3
  core_gone
}

echo "== .deb"
sudo apt-get install -y "$dist/Queravue-$version-linux-x64.deb"
queravued --version 2>&1 | grep -qxF "$version"
gui queravue
queravued agent install
agent_up /opt/queravue/queravued
sudo apt-get remove -y queravue
nothing_left
test ! -e /opt/queravue

echo "== AppImage"
chmod +x "$appimage"
gui "$appimage"
"$appimage" agent install
agent_up "$appimage"
"$appimage" agent uninstall
nothing_left
