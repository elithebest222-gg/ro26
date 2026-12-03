#!/usr/bin/env bash
# home-wisp.sh — run a Wisp server on this computer and expose it through a free SSH reverse tunnel,
# so webblox on another network (one that blocks Roblox and public Wisp servers) can reach Roblox
# through *this* computer's connection.
#
#   1. Run this on a computer at home that can reach Roblox normally (Fedora/most Linux):
#          ./scripts/home-wisp.sh
#      It prints a  wss://…/  URL.
#   2. Paste that URL into webblox:  Settings → Wisp server.
#   3. Leave this running, and keep this computer awake, while you play. Ctrl+C stops it.
#
# No root, no account, no router changes, no Cloudflare. It opens an *outbound* SSH tunnel to a free
# relay and gets back a public https URL that forwards to the Wisp server on this machine.
#
# If the URL's domain is itself blocked on your other network, try another relay:
#       PROVIDER=serveo       ./scripts/home-wisp.sh
#       PROVIDER=pinggy       ./scripts/home-wisp.sh
#       PROVIDER=localhost.run ./scripts/home-wisp.sh   (the default)
# None is guaranteed unblocked — see the README for what to do if they all are.

set -euo pipefail

PORT=6001
PROVIDER="${PROVIDER:-localhost.run}"
DATA_DIR="${XDG_DATA_HOME:-$HOME/.local/share}/webblox-wisp"
VENV_DIR="$DATA_DIR/venv"
mkdir -p "$DATA_DIR"

say()  { printf '\n\033[1;36m%s\033[0m\n' "$*"; }
warn() { printf '\033[1;33m%s\033[0m\n'   "$*" >&2; }
die()  { printf '\n\033[1;31m%s\033[0m\n' "$*" >&2; exit 1; }

# Keep this (laptop) computer awake while the tunnel runs — a sleeping machine stops serving.
# idle:sleep covers auto-suspend; handle-lid-switch keeps it up with the lid closed (keep it plugged
# in and not smothered). If it still suspends, also turn off automatic suspend in Settings → Power.
if command -v systemd-inhibit >/dev/null 2>&1 && [ -z "${HOME_WISP_INHIBITED:-}" ]; then
	export HOME_WISP_INHIBITED=1
	exec systemd-inhibit --what=idle:sleep:handle-lid-switch --who="webblox" --why="Wisp tunnel for webblox" "$0" "$@"
fi

command -v python3 >/dev/null 2>&1 || die "python3 is not installed. On Fedora:  sudo dnf install python3"
command -v ssh     >/dev/null 2>&1 || die "ssh is not installed. On Fedora:  sudo dnf install openssh-clients"

# How to open each relay, and how its public URL looks. All give an https URL on port 443.
# Common options: trust-on-first-use host key, and keepalives to hold the tunnel open while you play.
SSH_COMMON=(-o StrictHostKeyChecking=accept-new -o ServerAliveInterval=30 -o ServerAliveCountMax=3)
# localhost.run's keyless "nokey" user authenticates with "none", so turn password/keyboard auth off
# there to be sure ssh never stops at a prompt. serveo and pinggy allow anonymous tunnels through
# their own auth and must NOT have password auth disabled — pinggy's keyless mode relies on it.
case "$PROVIDER" in
	localhost.run) SSH_ARGS=("${SSH_COMMON[@]}" -o PasswordAuthentication=no -o KbdInteractiveAuthentication=no -R "80:localhost:$PORT" nokey@localhost.run); URL_RE='https://[a-z0-9.-]+\.lhr\.life' ;;
	serveo)        SSH_ARGS=("${SSH_COMMON[@]}" -R "80:localhost:$PORT" serveo.net);       URL_RE='https://[a-z0-9-]+\.serveo\.net' ;;
	pinggy)        SSH_ARGS=("${SSH_COMMON[@]}" -p 443 -R "0:localhost:$PORT" a.pinggy.io); URL_RE='https://[a-z0-9.-]+\.pinggy(-free)?\.link' ;;
	*) die "Unknown PROVIDER '$PROVIDER'. Use localhost.run, serveo, or pinggy." ;;
esac

# ---- 1. the Wisp server (wisp-python), in its own venv so it never touches system Python --------
if [ ! -x "$VENV_DIR/bin/python" ]; then
	say "Setting up the Wisp server (one time)…"
	# wisp-python 0.11 crashes on Python 3.14, so build the venv with 3.13/3.12/3.11 when available.
	PYBIN=""
	for c in python3.13 python3.12 python3.11 python3; do
		command -v "$c" >/dev/null 2>&1 || continue
		if "$c" -c 'import sys; sys.exit(0 if sys.version_info[:2] < (3, 14) else 1)' 2>/dev/null; then PYBIN="$c"; break; fi
	done
	[ -n "$PYBIN" ] || die "Need Python 3.11–3.13 (wisp-python doesn't support 3.14 yet). On Fedora:  sudo dnf install python3.13"
	"$PYBIN" -m venv "$VENV_DIR" || die "Could not create a Python venv. On Fedora:  sudo dnf install python3.13"
	"$VENV_DIR/bin/pip" install --quiet --upgrade pip
	"$VENV_DIR/bin/pip" install --quiet wisp-python
fi
PY="$VENV_DIR/bin/python"

# ---- 2. start both, print the URL, clean up on exit --------------------------------------------
WISP_PID="" ; SSH_PID="" ; WLOG="$(mktemp)" ; TLOG="$(mktemp)"
cleanup() { [ -n "$SSH_PID" ] && kill "$SSH_PID" 2>/dev/null || true; [ -n "$WISP_PID" ] && kill "$WISP_PID" 2>/dev/null || true; rm -f "$WLOG" "$TLOG"; }
trap cleanup EXIT INT TERM

# Listen on localhost only — only the SSH tunnel (and this machine) can reach it, not the home LAN.
# The monkeypatch keeps wisp-python working on Python 3.14 (a SO_REUSEPORT crash); harmless on older
# Python. ipv4first avoids slow IPv6 lookups to Roblox.
say "Starting the Wisp server on 127.0.0.1:$PORT…"
"$PY" -c 'from wisp.server import cli, net; net.reuse_port_supported = lambda: False; cli.main()' \
	--host 127.0.0.1 --port "$PORT" --dns-order ipv4first >"$WLOG" 2>&1 &
WISP_PID=$!
sleep 2
kill -0 "$WISP_PID" 2>/dev/null || { warn "The Wisp server didn't start:"; tail -n 20 "$WLOG" >&2; exit 1; }

say "Opening a tunnel through $PROVIDER…"
ssh "${SSH_ARGS[@]}" >"$TLOG" 2>&1 &
SSH_PID=$!

URL=""
for _ in $(seq 1 90); do
	kill -0 "$SSH_PID" 2>/dev/null || { warn "The tunnel closed. $PROVIDER output:"; tail -n 20 "$TLOG" >&2; die "Try another relay, e.g.  PROVIDER=serveo ./scripts/home-wisp.sh"; }
	URL="$(grep -oE "$URL_RE" "$TLOG" | head -n 1 || true)"
	[ -n "$URL" ] && break
	sleep 1
done
[ -n "$URL" ] || { warn "Couldn't get a tunnel URL. $PROVIDER output:"; tail -n 20 "$TLOG" >&2; die "Try another relay, e.g.  PROVIDER=serveo ./scripts/home-wisp.sh"; }

WSS="wss://${URL#https://}/"
cat <<BANNER

============================================================
  Paste this into webblox  →  Settings → Wisp server:

      $WSS

  Keep this window open and this laptop awake and plugged in
  while you play. Press Ctrl+C here to stop.

  The URL changes each time you restart this script, so
  re-paste it if you restart. If this URL is blocked on your
  other network, or the relay is slow (localhost.run's free
  tier throttles under load), stop and try another relay:
      PROVIDER=serveo ./scripts/home-wisp.sh
============================================================

BANNER

# Stay up until the tunnel closes or you press Ctrl+C.
wait "$SSH_PID"
