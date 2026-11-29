#!/usr/bin/env bash
# Zero-hassle Bangla typing for Ubuntu, its flavours, Linux Mint, and Debian.
# One command: curl -fsSL https://raw.githubusercontent.com/ashik-maybe/bangla-typing-for-ubuntu/main/install.sh | bash
set -euo pipefail

readonly RELEASE_REPO="ashik-maybe/bangla-typing-for-ubuntu"
readonly RAW_BASE="https://raw.githubusercontent.com/${RELEASE_REPO}/main"
readonly NIGHTLY_BASE="https://github.com/${RELEASE_REPO}/releases/download/nightly"

SOURCE="${BANGLA_SOURCE:-auto}"
CHANNEL="${BANGLA_CHANNEL:-stable}"
MODE="install"
STEP=0
TOTAL_STEPS=5
STATE_DIR="${BANGLA_STATE_DIR:-${HOME}/.local/share/bangla-typing-for-ubuntu}"
MANIFEST="${STATE_DIR}/manifest"
BUILD_DIR=""

if [[ -t 1 && -z "${NO_COLOR:-}" ]]; then
	C_STEP=$'\033[1;36m' C_OK=$'\033[1;32m' C_ERROR=$'\033[1;31m'
	C_WARN=$'\033[1;33m' C_DIM=$'\033[2m' C_END=$'\033[0m'
else
	C_STEP='' C_OK='' C_ERROR='' C_WARN='' C_DIM='' C_END=''
fi

step() {
	STEP=$((STEP + 1))
	printf '%s[%d/%d]%s %s\n' "$C_STEP" "$STEP" "$TOTAL_STEPS" "$C_END" "$*"
}
log() { printf '  %s\n' "$*"; }
ok() { printf '%s  OK  %s%s\n' "$C_OK" "$C_END" "$*"; }
warn() { printf '%s  !!  %s%s\n' "$C_WARN" "$C_END" "$*"; }
die() {
	printf '%sERROR:%s %s\n' "$C_ERROR" "$C_END" "$1" >&2
	[[ -n "${2:-}" ]] && printf '  Next: %s\n' "$2" >&2
	exit 1
}

if ((EUID == 0)); then
	as_root() { "$@"; }
else
	as_root() { sudo "$@"; }
fi

need_cmd() {
	command -v "$1" >/dev/null 2>&1 ||
		die "Required command not found: $1" "Install $1, then run this installer again."
}

usage() {
	cat <<EOF
${C_STEP}Bangla typing for Ubuntu, its flavours, Linux Mint, and Debian${C_END}

Usage:
  curl -fsSL https://raw.githubusercontent.com/ashik-maybe/bangla-typing-for-ubuntu/main/install.sh | bash
  bash install.sh [--source=NAME] [--channel=NAME]
  bash install.sh --remove

Sources (default: auto):
  auto      Our SHA256-verified .deb from GitHub Releases.
  release   Same as auto, but never falls back.
  build     Build the .deb locally with Podman.
  system    Official m17n packages. Fixed layouts only, no Avro phonetic.

Channels (default: stable):
  stable    Pinned upstream commit ${C_DIM}(\$(cat UPSTREAM_COMMIT))${C_END}
  nightly   Latest upstream commit.

  --remove  Undo this installer. Bengali fonts are kept.

Environment: BANGLA_SOURCE, BANGLA_CHANNEL, BANGLA_BACKEND, NO_COLOR
EOF
}

parse_args() {
	local arg
	for arg in "$@"; do
		case "$arg" in
		--source=*) SOURCE="${arg#*=}" ;;
		--channel=*) CHANNEL="${arg#*=}" ;;
		--remove | --uninstall) MODE="remove" ;;
		-h | --help)
			usage
			exit 0
			;;
		*) die "Unknown option: $arg" "Run with --help to see valid options." ;;
		esac
	done

	case "$SOURCE" in
	auto | release | build | system) ;;
	*) die "Invalid source: $SOURCE" "Use auto, release, build, or system." ;;
	esac
	case "$CHANNEL" in
	stable | nightly) ;;
	*) die "Invalid channel: $CHANNEL" "Use stable or nightly." ;;
	esac
}

release_tag_for() {
	if [[ "$CHANNEL" == "nightly" ]]; then
		printf '%s\n' "nightly"
	else
		printf '%s\n' "v${RELEASE_VERSION}"
	fi
}

detect_os() {
	local os_release="${BANGLA_OS_RELEASE:-/etc/os-release}"
	local codename family
	[[ -r "$os_release" ]] || die "Cannot read $os_release" "Run on Ubuntu, Linux Mint, Debian, or a derivative."

	# shellcheck source=/dev/null
	source "$os_release"

	family="${ID:-unknown}"
	case "$family" in
	ubuntu | linuxmint | pop | zorin | elementary)
		codename="${UBUNTU_CODENAME:-${VERSION_CODENAME:-}}"
		;;
	debian | raspbian)
		codename="${VERSION_CODENAME:-}"
		;;
	*)
		family="unknown"
		if [[ " ${ID_LIKE:-} " == *" ubuntu "* ]]; then
			codename="${UBUNTU_CODENAME:-${VERSION_CODENAME:-}}"
		elif [[ " ${ID_LIKE:-} " == *" debian "* ]]; then
			codename="${VERSION_CODENAME:-}"
			family="debian"
		fi
		;;
	esac

	case "$codename" in
	noble) TARGET_RELEASE="ubuntu24.04" ;;
	questing) TARGET_RELEASE="ubuntu25.10" ;;
	resolute) TARGET_RELEASE="ubuntu26.04" ;;
	bookworm) TARGET_RELEASE="debian12" ;;
	trixie) TARGET_RELEASE="debian13" ;;
	*)
		die "Unsupported base: ${codename:-unknown}" "Use Ubuntu 24.04/25.10/26.04 or Debian 12/13."
		;;
	esac
	CODENAME="$codename"
	DIST_ID="${TARGET_RELEASE%%[0-9]*}"
	DIST_VERSION="${TARGET_RELEASE#"$DIST_ID"}"

	DEB_ARCH="${BANGLA_ARCH:-$(uname -m)}"
	case "$DEB_ARCH" in
	x86_64 | amd64) DEB_ARCH="amd64" ;;
	aarch64 | arm64) DEB_ARCH="arm64" ;;
	*) die "Unsupported architecture: $DEB_ARCH" "Only amd64 and arm64 are supported." ;;
	esac
}

detect_backend() {
	if [[ -n "${BANGLA_BACKEND:-}" ]]; then
		case "$BANGLA_BACKEND" in
		ibus | fcitx5) BACKEND="$BANGLA_BACKEND" ;;
		*) die "BANGLA_BACKEND must be 'ibus' or 'fcitx5'" "Unset it to auto-detect." ;;
		esac
		AUTO_SETUP=0
		return
	fi

	local de
	de="${XDG_CURRENT_DESKTOP:-} ${DESKTOP_SESSION:-} ${GDMSESSION:-} ${XDG_SESSION_DESKTOP:-}"
	de="${de,,}"

	case "$de" in
	*gnome* | *cinnamon*)
		BACKEND="ibus"
		AUTO_SETUP=1
		;;
	*kde* | *xfce* | *lxqt* | *mate* | *budgie*)
		BACKEND="fcitx5"
		AUTO_SETUP=1
		;;
	*)
		BACKEND="fcitx5"
		AUTO_SETUP=0
		;;
	esac
}

detect_package_manager() {
	need_cmd apt-get
	need_cmd dpkg
	need_cmd curl
	APT="apt-get"
}

init_state() {
	MANIFEST="${STATE_DIR}/manifest"
	mkdir -p "$STATE_DIR"
	cat >"$MANIFEST" <<EOF
SOURCE=${SOURCE}
CHANNEL=${CHANNEL}
PACKAGE=
SOURCE_USED=
FCITX_CREATED=0
FCITX_BACKUP=
GNOME_BACKUP=
CINNAMON_BACKUP=
KDE_BACKUP=
ENV_BACKUP=
AUTOSTART_BACKUP=
ENV_CREATED=0
AUTOSTART_CREATED=0
EOF
}

record_state() { printf '%s=%s\n' "$1" "$2" >>"$MANIFEST"; }

backup_file() {
	local target="$1" key="$2" backup
	[[ -f "$target" ]] || return 0
	backup="${STATE_DIR}/${key}.bak"
	cp "$target" "$backup"
	record_state "$key" "$backup"
}

backup_desktop_settings() {
	local backup
	if command -v gsettings >/dev/null 2>&1; then
		backup="${STATE_DIR}/gnome-sources.bak"
		if gsettings get org.gnome.desktop.input-sources sources >"$backup" 2>/dev/null; then
			record_state GNOME_BACKUP "$backup"
		else
			rm -f "$backup"
		fi
		backup="${STATE_DIR}/cinnamon-sources.bak"
		if gsettings get org.cinnamon.desktop.input-sources sources >"$backup" 2>/dev/null; then
			record_state CINNAMON_BACKUP "$backup"
		else
			rm -f "$backup"
		fi
	fi
	if command -v kreadconfig6 >/dev/null 2>&1; then
		backup="${STATE_DIR}/kde-inputmethod.bak"
		if kreadconfig6 --file kwinrc --group Wayland --key InputMethod >"$backup" 2>/dev/null; then
			record_state KDE_BACKUP "$backup"
		else
			rm -f "$backup"
		fi
	fi
}

deb_name() {
	printf 'openbangla-keyboard_%s-%s_%s.deb' "$RELEASE_VERSION" "$TARGET_RELEASE" "$DEB_ARCH"
}

fetch_release_version() {
	local url="${RAW_BASE}/VERSION"
	[[ "$CHANNEL" == "nightly" ]] && url="${NIGHTLY_BASE}/VERSION"
	RELEASE_VERSION="$(curl -fsSL "$url")" || return 1
	[[ "$RELEASE_VERSION" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]]
}

download_release() {
	local deb="$1" tag base
	tag="$(release_tag_for)"
	base="https://github.com/${RELEASE_REPO}/releases/download/${tag}"

	TMP_DIR="$(mktemp -d)"
	log "Fetching ${CHANNEL} release metadata..."
	curl -fsSL "${base}/SHA256SUMS" -o "${TMP_DIR}/SHA256SUMS" || return 1
	log "Downloading ${deb}..."
	curl -fsSL "${base}/${deb}" -o "${TMP_DIR}/${deb}" || return 1
	(cd "$TMP_DIR" && sha256sum -c --ignore-missing SHA256SUMS >/dev/null) ||
		die "Checksum verification failed for ${deb}" "Retry, or use --source=build."
	log "Checksum verified."
	DEB_PATH="${TMP_DIR}/${deb}"
}

install_release() {
	step "Installing ${DEB_PATH##*/}"
	as_root env DEBIAN_FRONTEND=noninteractive "$APT" install -y "$DEB_PATH" ||
		die "Package installation failed" "Read the apt output above, then retry."
}

install_system() {
	local -a packages
	if [[ "$BACKEND" == "ibus" ]]; then
		packages=(ibus-m17n m17n-db fonts-beng)
		PACKAGE_NAME="ibus-m17n"
	else
		packages=(fcitx5-m17n m17n-db fonts-beng fcitx5)
		PACKAGE_NAME="fcitx5-m17n"
	fi
	step "Installing official m17n packages"
	as_root env DEBIAN_FRONTEND=noninteractive "$APT" install -y "${packages[@]}" ||
		die "m17n installation failed" "Read the apt output above, then retry."
	warn "m17n has no Avro phonetic. Use --source=auto for phonetic typing."
}

install_from_build() {
	local ref image cid deb
	need_cmd podman
	ref="$(curl -fsSL "${RAW_BASE}/UPSTREAM_COMMIT")" ||
		die "Could not read UPSTREAM_COMMIT" "Use --source=auto instead."

	BUILD_DIR="$(mktemp -d)"
	log "Fetching the Containerfile..."
	curl -fsSL "${RAW_BASE}/Containerfile" -o "${BUILD_DIR}/Containerfile" ||
		die "Could not download the Containerfile" "Use --source=auto instead."

	step "Building the .deb locally"
	image="bangla-typing-build-$$"
	podman build \
		--build-arg "DIST_ID=${DIST_ID}" \
		--build-arg "DIST_VERSION=${DIST_VERSION}" \
		--build-arg "OBK_REF=${ref}" \
		-t "$image" "${BUILD_DIR}" ||
		die "Local build failed" "Read the build output above, then retry with --source=auto."

	mkdir -p "${BUILD_DIR}/debs"
	cid="$(podman create "$image")" || die "Could not create build container" "Retry."
	podman cp "${cid}:/debs/." "${BUILD_DIR}/debs/" || die "Could not copy the .deb out" "Retry."
	podman rm "$cid" >/dev/null

	deb="$(find "${BUILD_DIR}/debs" -name '*.deb' -print -quit)"
	[[ -n "$deb" ]] || die "No .deb produced by the build" "Retry with --source=auto."
	DEB_PATH="$deb"
	PACKAGE_NAME="openbangla-keyboard"
	install_release
}

ensure_fcitx5_profile() {
	local profile="$HOME/.config/fcitx5/profile" count
	mkdir -p "$(dirname "$profile")"
	backup_file "$profile" FCITX_BACKUP

	if [[ ! -f "$profile" ]]; then
		cat >"$profile" <<'EOF'
[Groups/0]
Name=Default
Default Layout=us
DefaultIM=openbangla

[Groups/0/Items/0]
Name=keyboard-us
Layout=

[Groups/0/Items/1]
Name=openbangla
Layout=

[GroupOrder]
0=Default
EOF
		record_state FCITX_CREATED 1
		log "Created Fcitx5 profile with OpenBangla."
		return
	fi
	if grep -q '^Name=openbangla$' "$profile"; then
		log "OpenBangla already present in Fcitx5 profile."
		return
	fi
	count="$(grep -c '^\[Groups/0/Items/' "$profile" || true)"
	{
		printf '\n[Groups/0/Items/%s]\n' "$count"
		printf 'Name=openbangla\nLayout=\n'
	} >>"$profile"
	log "Added OpenBangla to Fcitx5 profile."
}

write_session_env() {
	local env_file="${HOME}/.config/environment.d/90-openbangla.conf"
	local autostart="${HOME}/.config/autostart/openbangla-fcitx5.desktop"

	backup_file "$env_file" ENV_BACKUP
	backup_file "$autostart" AUTOSTART_BACKUP

	mkdir -p "$(dirname "$env_file")" "$(dirname "$autostart")"
	if [[ ! -f "$env_file" ]]; then
		cat >"$env_file" <<'EOF'
GTK_IM_MODULE=fcitx
QT_IM_MODULE=fcitx
XMODIFIERS=@im=fcitx
SDL_IM_MODULE=fcitx
EOF
		record_state ENV_CREATED 1
	else
		grep -q '^GTK_IM_MODULE=fcitx$' "$env_file" || cat >>"$env_file" <<'EOF'
GTK_IM_MODULE=fcitx
QT_IM_MODULE=fcitx
XMODIFIERS=@im=fcitx
SDL_IM_MODULE=fcitx
EOF
	fi

	if [[ ! -f "$autostart" ]]; then
		cat >"$autostart" <<'EOF'
[Desktop Entry]
Type=Application
Name=OpenBangla Fcitx5
Exec=/usr/bin/fcitx5 -d
X-GNOME-Autostart-enabled=true
EOF
		record_state AUTOSTART_CREATED 1
	fi
	log "Wrote session environment and Fcitx5 autostart."
}

configure() {
	if [[ "$SOURCE" == "system" ]]; then
		log "Add a Bengali m17n layout in your desktop input-source settings."
		return
	fi
	backup_desktop_settings
	step "Registering the input source"

	if [[ "$AUTO_SETUP" == "1" && -n "${DISPLAY:-}${WAYLAND_DISPLAY:-}" ]]; then
		if command -v openbangla-gui >/dev/null 2>&1; then
			openbangla-gui --setup-system ||
				warn "Auto registration skipped. Run 'openbangla-gui --setup-system' after login."
		fi
	else
		warn "Desktop not auto-detected. Writing session environment and autostart."
		write_session_env
	fi

	if [[ "$BACKEND" == "fcitx5" ]]; then
		ensure_fcitx5_profile
	fi
}

strip_openbangla_from_profile() {
	local profile="$1" tmp
	[[ -f "$profile" ]] || return 0
	tmp="$(mktemp)"
	awk 'BEGIN { RS=""; ORS="\n\n" } $0 !~ /(^|\n)Name=openbangla(\n|$)/ { print }' "$profile" >"$tmp"
	sed -i 's/^DefaultIM=openbangla$/DefaultIM=keyboard-us/' "$tmp"
	mv "$tmp" "$profile"
}

restore_file() {
	local backup="$1" target="$2" created="$3"
	if [[ -n "$backup" && -f "$backup" ]]; then
		cp "$backup" "$target"
		rm -f "$backup"
	elif [[ "$created" == "1" ]]; then
		rm -f "$target"
	fi
}

uninstall() {
	local package="" fcitx_created="0" fcitx_backup="" profile candidate
	local gnome_backup="" cinnamon_backup="" kde_backup=""
	local env_backup="" autostart_backup="" env_created="0" autostart_created="0" backup value

	step "Reading install state"
	if [[ -f "$MANIFEST" ]]; then
		# shellcheck source=/dev/null
		source "$MANIFEST"
		package="${PACKAGE:-}"
		fcitx_created="${FCITX_CREATED:-0}" fcitx_backup="${FCITX_BACKUP:-}"
		gnome_backup="${GNOME_BACKUP:-}" cinnamon_backup="${CINNAMON_BACKUP:-}"
		kde_backup="${KDE_BACKUP:-}" env_backup="${ENV_BACKUP:-}"
		autostart_backup="${AUTOSTART_BACKUP:-}"
		env_created="${ENV_CREATED:-0}" autostart_created="${AUTOSTART_CREATED:-0}"
	else
		warn "No state manifest found. Removing known packages only."
	fi

	if [[ -z "$package" ]]; then
		for candidate in openbangla-keyboard ibus-m17n fcitx5-m17n; do
			if dpkg -s "$candidate" >/dev/null 2>&1; then
				package="$candidate"
				break
			fi
		done
	fi

	step "Removing package"
	if [[ -n "$package" ]] && dpkg -s "$package" >/dev/null 2>&1; then
		as_root env DEBIAN_FRONTEND=noninteractive "$APT" remove -y "$package" ||
			die "Package removal failed" "Read the apt output above, then retry."
		log "Removed ${package}. Bengali fonts were kept."
	else
		log "No OpenBangla package found to remove."
	fi

	step "Restoring configuration"
	profile="${HOME}/.config/fcitx5/profile"
	if [[ -n "$fcitx_backup" && -f "$fcitx_backup" ]]; then
		cp "$fcitx_backup" "$profile"
		rm -f "$fcitx_backup"
	elif [[ "$fcitx_created" == "1" ]]; then
		rm -f "$profile"
	elif [[ -f "$profile" ]]; then
		strip_openbangla_from_profile "$profile"
	fi

	restore_file "$env_backup" "${HOME}/.config/environment.d/90-openbangla.conf" "$env_created"
	restore_file "$autostart_backup" "${HOME}/.config/autostart/openbangla-fcitx5.desktop" "$autostart_created"

	if command -v gsettings >/dev/null 2>&1; then
		for backup in "$gnome_backup" "$cinnamon_backup"; do
			if [[ -n "$backup" && -f "$backup" ]]; then
				case "$backup" in
				*gnome*) gsettings set org.gnome.desktop.input-sources sources "$(<"$backup")" ;;
				*cinnamon*) gsettings set org.cinnamon.desktop.input-sources sources "$(<"$backup")" ;;
				esac
				rm -f "$backup"
			fi
		done
	fi
	if command -v kwriteconfig6 >/dev/null 2>&1 && [[ -n "$kde_backup" && -f "$kde_backup" ]]; then
		value="$(<"$kde_backup")"
		kwriteconfig6 --file kwinrc --group Wayland --key InputMethod "$value"
		rm -f "$kde_backup"
	fi

	step "Cleaning up"
	rm -rf "$STATE_DIR"
	printf '\n'
	ok "Undo complete."
	printf '  Kept      : Bengali fonts and shared IBus/Fcitx5 frameworks\n'
	printf '  Next step : log out and back in if an input source lingers\n'
}

verify() {
	step "Verifying installation"
	dpkg -s "$PACKAGE_NAME" >/dev/null 2>&1 || die "Package $PACKAGE_NAME is not installed" "Re-run with --source=build."
	if [[ "$SOURCE" == "system" ]]; then
		return
	fi
	command -v openbangla-gui >/dev/null 2>&1 || die "openbangla-gui is not available" "Reinstall with --source=release."
	if [[ "$BACKEND" == "fcitx5" ]]; then
		grep -q '^Name=openbangla$' "$HOME/.config/fcitx5/profile" ||
			die "OpenBangla missing from Fcitx5 profile" "Delete ~/.config/fcitx5/profile and re-run."
	fi
}

main() {
	detect_os
	parse_args "$@"
	detect_package_manager
	RELEASE_VERSION=""
	TMP_DIR=""
	BUILD_DIR=""
	trap 'rm -rf "$TMP_DIR" "$BUILD_DIR"' EXIT

	if ((EUID != 0)); then
		sudo -v || die "sudo authentication failed" "Grant sudo access or run as root."
	fi
	if [[ "$MODE" == "remove" ]]; then
		uninstall
		return
	fi

	detect_backend
	init_state

	step "Checking environment"
	log "${DIST_ID} ${DIST_VERSION} (${CODENAME}) / ${DEB_ARCH} / ${BACKEND}"
	log "Source: ${SOURCE}, channel: ${CHANNEL}"

	SOURCE_USED=""
	step "Resolving install source"
	case "$SOURCE" in
	system)
		SOURCE_USED="ubuntu m17n"
		install_system
		;;
	release | auto)
		if fetch_release_version && download_release "$(deb_name)"; then
			PACKAGE_NAME="openbangla-keyboard"
			SOURCE_USED="${CHANNEL} release"
			install_release
		elif [[ "$SOURCE" == "release" ]]; then
			die "Release .deb not found for the ${CHANNEL} channel" "Use --source=build or --source=system."
		else
			die "No .deb available for ${TARGET_RELEASE} ${DEB_ARCH}" "Use --source=build or --source=system."
		fi
		;;
	build)
		SOURCE_USED="local container build"
		install_from_build
		;;
	esac
	record_state PACKAGE "$PACKAGE_NAME"
	record_state SOURCE_USED "$SOURCE_USED"

	configure
	verify

	printf '\n'
	ok "Bangla typing is ready."
	printf '  Installed via : %s\n' "$SOURCE_USED"
	printf '  Input source  : OpenBangla\n'
	printf '  Switch key    : Super+Space\n'
	printf '  Next step     : log out and back in if the source is missing\n'
}

if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
	main "$@"
fi
