#!/usr/bin/env bash
set -euo pipefail

repo_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
# shellcheck source=/dev/null
source "$repo_dir/install.sh"

passed=0
failed=0

check_eq() {
	local name="$1" expected="$2" actual="$3"
	if [[ "$expected" == "$actual" ]]; then
		passed=$((passed + 1))
	else
		failed=$((failed + 1))
		printf 'FAIL %s: expected %q, got %q\n' "$name" "$expected" "$actual" >&2
	fi
}

check_true() {
	if [[ "$2" == "0" ]]; then
		passed=$((passed + 1))
	else
		failed=$((failed + 1))
		printf 'FAIL %s\n' "$1" >&2
	fi
}

backend_for() {
	XDG_CURRENT_DESKTOP="$1" DESKTOP_SESSION="" GDMSESSION="" XDG_SESSION_DESKTOP="" \
		BANGLA_BACKEND="" detect_backend
	printf '%s:%s' "$BACKEND" "$AUTO_SETUP"
}

unset BANGLA_BACKEND

check_eq "GNOME uses ibus" "ibus:1" "$(backend_for 'ubuntu:GNOME')"
check_eq "Cinnamon uses ibus" "ibus:1" "$(backend_for 'X-Cinnamon')"
check_eq "KDE uses fcitx5" "fcitx5:1" "$(backend_for 'KDE')"
check_eq "Xfce uses fcitx5" "fcitx5:1" "$(backend_for 'XFCE')"
check_eq "Unity needs manual setup" "fcitx5:0" "$(backend_for 'Unity')"
check_eq "unknown needs manual setup" "fcitx5:0" "$(backend_for '')"

MODE=install
parse_args --remove
check_eq "remove flag parsed" "remove" "$MODE"
MODE=install
parse_args --source=build
check_eq "build source parsed" "build" "$SOURCE"
SOURCE=auto
# shellcheck disable=SC2034
CHANNEL=stable

# shellcheck disable=SC2034
RELEASE_VERSION=3.0.0
TARGET_RELEASE=ubuntu24.04 DEB_ARCH=amd64
check_eq "noble deb name" "openbangla-keyboard_3.0.0-ubuntu24.04_amd64.deb" "$(deb_name)"
TARGET_RELEASE=debian13 DEB_ARCH=arm64
check_eq "debian deb name" "openbangla-keyboard_3.0.0-debian13_arm64.deb" "$(deb_name)"

fixture="$(mktemp)"
tmp_home=""
trap 'rm -f "$fixture"; rm -rf "$tmp_home"' EXIT

cat >"$fixture" <<'EOF'
ID=ubuntu
VERSION_ID=24.04
UBUNTU_CODENAME=noble
EOF
BANGLA_OS_RELEASE="$fixture" BANGLA_ARCH=x86_64 detect_os
check_eq "noble parsed" "ubuntu24.04" "$TARGET_RELEASE"
check_eq "amd64 parsed" "amd64" "$DEB_ARCH"

cat >"$fixture" <<'EOF'
ID=linuxmint
VERSION_ID=22.1
UBUNTU_CODENAME=noble
EOF
BANGLA_OS_RELEASE="$fixture" BANGLA_ARCH=aarch64 detect_os
check_eq "mint maps to noble" "ubuntu24.04" "$TARGET_RELEASE"
check_eq "arm64 parsed" "arm64" "$DEB_ARCH"

cat >"$fixture" <<'EOF'
ID=debian
VERSION_ID=13
VERSION_CODENAME=trixie
EOF
BANGLA_OS_RELEASE="$fixture" BANGLA_ARCH=arm64 detect_os
check_eq "debian parsed" "debian13" "$TARGET_RELEASE"

cat >"$fixture" <<'EOF'
ID=ubuntu
VERSION_ID=22.04
UBUNTU_CODENAME=jammy
EOF
if (BANGLA_OS_RELEASE="$fixture" detect_os) >/dev/null 2>&1; then
	check_true "jammy rejected" 1
else
	check_true "jammy rejected" 0
fi

tmp_home="$(mktemp -d)"
BANGLA_STATE_DIR="${tmp_home}/state"
STATE_DIR="$BANGLA_STATE_DIR"
MANIFEST="${STATE_DIR}/manifest"
init_state
record_state PACKAGE openbangla-keyboard
if grep -q '^PACKAGE=openbangla-keyboard$' "$MANIFEST"; then
	check_true "manifest records package" 0
else
	check_true "manifest records package" 1
fi

printf 'Passed: %d, failed: %d\n' "$passed" "$failed"
((failed == 0))
