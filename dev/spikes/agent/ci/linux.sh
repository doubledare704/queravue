#!/usr/bin/env bash
set -x
uid=$(id -u)
sudo apt-get update -qq && sudo apt-get install -y -qq gnome-keyring libsecret-tools dbus-user-session libnotify-bin dbus-x11 >/dev/null
go build -o bin/kr ./kr && go build -o bin/envdump ./envdump
loginctl enable-linger "$USER"
sudo systemctl start "user@$uid.service"
sleep 3
export XDG_RUNTIME_DIR=/run/user/$uid
export DBUS_SESSION_BUS_ADDRESS=unix:path=$XDG_RUNTIME_DIR/bus
systemctl --user is-system-running
echo "== env of this shell"; env | grep -E "^(XDG_RUNTIME_DIR|DBUS_SESSION_BUS_ADDRESS|SSH_AUTH_SOCK|TMPDIR)="
echo "== envdump in systemd --user unit"
systemd-run --user --wait --pipe "$PWD/bin/envdump"
echo "== start keyring unlocked on the user bus"
echo -n "spikepw" | gnome-keyring-daemon --unlock --components=secrets -d
sleep 1
./bin/kr set; ./bin/kr get
echo "== unit reads unlocked secret"
systemd-run --user --wait --pipe "$PWD/bin/kr" get 10s
echo "== lock the collection"
gdbus call --session --dest org.freedesktop.secrets --object-path /org/freedesktop/secrets --method org.freedesktop.Secret.Service.Lock "['/org/freedesktop/secrets/collection/login']"
gdbus call --session --dest org.freedesktop.secrets --object-path /org/freedesktop/secrets/collection/login --method org.freedesktop.DBus.Properties.Get org.freedesktop.Secret.Collection Locked
echo "== unit reads locked secret (10s deadline)"
date +%T; systemd-run --user --wait --pipe "$PWD/bin/kr" get 10s; date +%T
echo "== no keyring daemon at all"
pkill gnome-keyring-d; sleep 1
systemd-run --user --wait --pipe "$PWD/bin/kr" get 10s
echo "== D-Bus notification from a user unit (monitor shows delivery attempt)"
dbus-monitor --session "interface='org.freedesktop.Notifications'" > mon.out 2>&1 &
sleep 1
systemd-run --user --wait --pipe notify-send "Queravue spike" "from systemd user unit"
sleep 1; pkill dbus-monitor; cat mon.out
./bin/kr del
