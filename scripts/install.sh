#!/bin/sh
set -eu

# PobBot CLI installer for macOS and Linux (x86_64 / arm64).
# Strict POSIX sh: safe for `curl -fsSL https://pobbot.com/install.sh | sh`
# on macOS /bin/sh and Linux dash/ash/bash.
# Downloads a GitHub Release archive over HTTPS, verifies its SHA-256 checksum
# before inspecting/extracting (fail-closed), pre-validates the tar manifest and
# extracts ONLY the single `pob` binary (anti Tar-Slip), installs atomically,
# updates PATH idempotently, and optionally registers the desktop launcher.

DEFAULT_REPO="ruskalong/pobbot"
REPO="${POBBOT_REPO:-$DEFAULT_REPO}"
VERSION="${POBBOT_VERSION:-}"
INSTALL_DIR="${POBBOT_INSTALL_DIR:-${POB_INSTALL_DIR:-${HOME:-}/.local/bin}}"
NO_DESKTOP=0
NO_MODIFY_PATH=0
TMP_WORK=""
DEST_TMP=""

cleanup() {
  if [ -n "${DEST_TMP:-}" ] && [ -e "$DEST_TMP" ]; then
    rm -f -- "$DEST_TMP" || true
  fi
  if [ -n "${TMP_WORK:-}" ] && [ -d "$TMP_WORK" ]; then
    rm -rf -- "$TMP_WORK" || true
  fi
}
trap cleanup EXIT

usage() {
  cat <<'EOF'
Usage: install.sh [OPTIONS]

Options:
  --version <ver>       Install a specific version (e.g. v0.1.0 or 0.1.0).
                        Also configurable via POBBOT_VERSION.
  --repo <owner/repo>   GitHub repository slug (default: ruskalong/pobbot).
                        Also configurable via POBBOT_REPO.
  --install-dir <dir>   Absolute target bin directory (default: ~/.local/bin).
                        Also configurable via POBBOT_INSTALL_DIR.
  --no-desktop          Skip running `pob desktop install` even if supported.
  --no-modify-path      Do not modify shell profile to add install dir to PATH.
  -h, --help            Show this help message and exit.
EOF
}

log() {
  printf '[pobbot] %s\n' "$*"
}

die() {
  printf '[pobbot] ERROR: %s\n' "$*" >&2
  exit 1
}

strip_trailing_slashes() {
  _sts_p="$1"
  while [ "$_sts_p" != "/" ]; do
    case "$_sts_p" in
      */) _sts_p="${_sts_p%/}" ;;
      *) break ;;
    esac
  done
  printf '%s' "$_sts_p"
}

has_control_chars() {
  _hcc_cr=$(printf '\r')
  _hcc_nl='
'
  case "$1" in
    *"$_hcc_nl"*|*"$_hcc_cr"*) return 0 ;;
  esac
  printf '%s' "$1" | LC_ALL=C grep -q '[[:cntrl:]]'
}

validate_repo() {
  _vr_slug="$1"
  if [ -z "$_vr_slug" ] || has_control_chars "$_vr_slug"; then
    die "Invalid GitHub repo slug: $_vr_slug"
  fi
  if ! printf '%s\n' "$_vr_slug" | LC_ALL=C grep -Eq '^[A-Za-z0-9._-]+/[A-Za-z0-9._-]+$'; then
    die "Invalid GitHub repo slug: $_vr_slug"
  fi
  _vr_owner="${_vr_slug%%/*}"
  _vr_name="${_vr_slug#*/}"
  if [ "$_vr_owner" = "." ] || [ "$_vr_owner" = ".." ] || [ "$_vr_name" = "." ] || [ "$_vr_name" = ".." ]; then
    die "Invalid GitHub repo slug segment ('.' or '..' forbidden): $_vr_slug"
  fi
}

validate_semver() {
  _vs_ver="$1"
  if [ -z "$_vs_ver" ] || has_control_chars "$_vs_ver"; then
    return 1
  fi
  printf '%s\n' "$_vs_ver" | LC_ALL=C grep -Eq '^[0-9]+\.[0-9]+\.[0-9]+([+-][0-9A-Za-z.-]+)?$'
}

validate_install_dir() {
  _vid_dir="$1"
  [ -n "$_vid_dir" ] || die "Install directory must not be empty"
  case "$_vid_dir" in
    /*) ;;
    *) die "Install directory must be an absolute path: $_vid_dir" ;;
  esac
  if has_control_chars "$_vid_dir"; then
    die "Install directory must not contain control characters or newlines"
  fi
  case "$_vid_dir" in
    *:*|*\"*|*\$*|*\`*|*\\*|*\;*|*\'*)
      die "Install directory contains forbidden characters: $_vid_dir"
      ;;
  esac
}

while [ "$#" -gt 0 ]; do
  case "$1" in
    --version)
      [ "$#" -ge 2 ] || die "--version requires a value"
      VERSION="$2"
      shift 2
      ;;
    --repo)
      [ "$#" -ge 2 ] || die "--repo requires a value"
      REPO="$2"
      shift 2
      ;;
    --install-dir)
      [ "$#" -ge 2 ] || die "--install-dir requires a value"
      INSTALL_DIR="$2"
      shift 2
      ;;
    --no-desktop)
      NO_DESKTOP=1
      shift
      ;;
    --no-modify-path)
      NO_MODIFY_PATH=1
      shift
      ;;
    -h|--help)
      usage
      exit 0
      ;;
    *)
      die "Unknown option: $1 (run with --help for usage)"
      ;;
  esac
done

validate_repo "$REPO"
[ -n "${HOME:-}" ] || die "HOME environment variable is not set"
validate_install_dir "$INSTALL_DIR"
INSTALL_DIR="$(strip_trailing_slashes "$INSTALL_DIR")"

detect_target() {
  _dt_os="$(uname -s)"
  _dt_arch="$(uname -m)"

  case "$_dt_os" in
    Darwin)
      case "$_dt_arch" in
        arm64|aarch64) printf '%s\n' "aarch64-apple-darwin" ;;
        x86_64|amd64)  printf '%s\n' "x86_64-apple-darwin" ;;
        *) die "Unsupported macOS architecture: $_dt_arch" ;;
      esac
      ;;
    Linux)
      case "$_dt_arch" in
        x86_64|amd64)  printf '%s\n' "x86_64-unknown-linux-gnu" ;;
        aarch64|arm64) printf '%s\n' "aarch64-unknown-linux-gnu" ;;
        *) die "Unsupported Linux architecture: $_dt_arch" ;;
      esac
      ;;
    *)
      die "Unsupported operating system: $_dt_os (use install.ps1 on Windows)"
      ;;
  esac
}

download_file() {
  _df_url="$1"
  _df_dest="$2"
  if command -v curl >/dev/null 2>&1; then
    curl --proto '=https' --proto-redir '=https' --tlsv1.2 --connect-timeout 15 --max-time 300 -fsSL -o "$_df_dest" -- "$_df_url"
  elif command -v wget >/dev/null 2>&1; then
    wget --https-only --timeout=300 -qO "$_df_dest" -- "$_df_url"
  else
    die "Neither curl nor wget is installed"
  fi
}

no_releases_error() {
  die "No published GitHub Releases found for ${REPO} yet. Check https://github.com/${REPO}/releases or pass --version <vX.Y.Z> once a release is published."
}

resolve_latest_tag() {
  _rlt_latest_url="https://github.com/${REPO}/releases/latest"
  _rlt_tag=""
  if command -v curl >/dev/null 2>&1; then
    _rlt_effective="$(curl --proto '=https' --proto-redir '=https' --tlsv1.2 --connect-timeout 15 --max-time 30 -fsSLI -o /dev/null -w '%{url_effective}' -- "$_rlt_latest_url")" \
      || die "Failed to query latest release from ${_rlt_latest_url}"
    case "$_rlt_effective" in
      https://*) ;;
      *) die "Refusing non-HTTPS redirect target: $_rlt_effective" ;;
    esac
    _rlt_effective="$(strip_trailing_slashes "$_rlt_effective")"
    case "$_rlt_effective" in
      */releases) no_releases_error ;;
    esac
    _rlt_tag="${_rlt_effective##*/}"
  elif command -v wget >/dev/null 2>&1; then
    if ! _rlt_api_json="$(wget --https-only --timeout=30 -qO- -- "https://api.github.com/repos/${REPO}/releases/latest")"; then
      no_releases_error
    fi
    _rlt_tag="$(printf '%s\n' "$_rlt_api_json" | sed -n 's/.*"tag_name"[[:space:]]*:[[:space:]]*"\([^"]*\)".*/\1/p' | head -n 1)"
  else
    die "Neither curl nor wget is installed"
  fi

  if [ -z "$_rlt_tag" ] || [ "$_rlt_tag" = "releases" ] || [ "$_rlt_tag" = "latest" ]; then
    no_releases_error
  fi
  printf '%s\n' "$_rlt_tag"
}

compute_sha256() {
  _cs_file="$1"
  if command -v sha256sum >/dev/null 2>&1; then
    sha256sum -- "$_cs_file" | awk '{print tolower($1)}'
  elif command -v shasum >/dev/null 2>&1; then
    shasum -a 256 -- "$_cs_file" | awk '{print tolower($1)}'
  elif command -v openssl >/dev/null 2>&1; then
    openssl dgst -sha256 "$_cs_file" | awk '{print tolower($NF)}'
  else
    die "No SHA-256 tool found (requires sha256sum, shasum, or openssl)"
  fi
}

verify_checksum() {
  _vc_sums_file="$1"
  _vc_archive_name="$2"
  _vc_archive_path="$3"

  _vc_result="$(POBBOT_TARGET_ARCHIVE="$_vc_archive_name" awk '
    BEGIN {
      target = ENVIRON["POBBOT_TARGET_ARCHIVE"]
      count = 0
      matched = ""
    }
    {
      sub(/\r$/, "", $0)
      if ($0 == "") next
      if (match($0, /^[0-9a-fA-F]+[ \t]+/)) {
        prefix = substr($0, 1, RLENGTH)
        rest = substr($0, RLENGTH + 1)
        digest = prefix
        sub(/[ \t]+$/, "", digest)
        if (length(digest) != 64) next
        sub(/^\*/, "", rest)
        sub(/^\.\//, "", rest)
        if (rest == target) {
          count++
          matched = tolower(digest)
        }
      }
    }
    END {
      print count " " matched
    }
  ' "$_vc_sums_file")"

  _vc_count="${_vc_result%% *}"
  _vc_expected="${_vc_result#* }"
  if [ "$_vc_count" = "$_vc_result" ]; then
    _vc_expected=""
  fi

  if [ "${_vc_count:-0}" -eq 0 ]; then
    die "No SHA-256 entry found for ${_vc_archive_name} in SHA256SUMS.txt (fail-closed)"
  fi
  if [ "$_vc_count" -gt 1 ]; then
    die "Ambiguous SHA-256 entries (${_vc_count}) found for ${_vc_archive_name} in SHA256SUMS.txt (fail-closed)"
  fi

  _vc_actual="$(compute_sha256 "$_vc_archive_path")"
  if [ "$_vc_actual" != "$_vc_expected" ]; then
    die "SHA-256 verification FAILED for ${_vc_archive_name}! expected=${_vc_expected} actual=${_vc_actual}"
  fi
  log "SHA-256 verified: ${_vc_archive_name}"
}

validate_tar_manifest() {
  _vtm_archive_path="$1"
  _vtm_expected_member="$2"
  _vtm_list_file="${TMP_WORK}/tar-list.txt"
  _vtm_verbose_file="${TMP_WORK}/tar-verbose.txt"

  tar -tzf "$_vtm_archive_path" > "$_vtm_list_file" || die "Failed to list tar archive contents"
  tar -tvzf "$_vtm_archive_path" > "$_vtm_verbose_file" || die "Failed to inspect tar archive metadata"

  _vtm_name_count=0
  while IFS= read -r _vtm_line || [ -n "$_vtm_line" ]; do
    [ -n "$_vtm_line" ] || die "Tar archive contains empty entry name (fail-closed)"
    case "$_vtm_line" in
      /*) die "Refusing tar archive with absolute entry path: $_vtm_line" ;;
      *\\*) die "Refusing tar archive with backslash in entry path: $_vtm_line" ;;
    esac
    if has_control_chars "$_vtm_line"; then
      die "Refusing tar archive with control characters in entry name"
    fi
    case "/${_vtm_line}/" in
      */../*) die "Refusing tar archive with path traversal ('..'): $_vtm_line" ;;
    esac
    _vtm_name_count=$((_vtm_name_count + 1))
  done < "$_vtm_list_file"

  _vtm_mode_count=0
  while IFS= read -r _vtm_line || [ -n "$_vtm_line" ]; do
    [ -n "$_vtm_line" ] || die "Tar verbose listing contains empty line (fail-closed)"
    _vtm_mode_char="${_vtm_line%"${_vtm_line#?}"}"
    case "$_vtm_mode_char" in
      -|d) ;;
      *) die "Refusing tar archive containing non-regular/non-directory entry (type '${_vtm_mode_char}'): $_vtm_line" ;;
    esac
    _vtm_mode_count=$((_vtm_mode_count + 1))
  done < "$_vtm_verbose_file"

  if [ "$_vtm_name_count" -ne "$_vtm_mode_count" ]; then
    die "Tar manifest count mismatch (possible embedded newline in entry name)"
  fi

  _vtm_match_count=0
  _vtm_match_mode=""
  exec 3<"$_vtm_list_file" 4<"$_vtm_verbose_file"
  while IFS= read -r _vtm_name <&3 && IFS= read -r _vtm_verbose <&4; do
    if [ "$_vtm_name" = "$_vtm_expected_member" ]; then
      _vtm_match_count=$((_vtm_match_count + 1))
      _vtm_match_mode="${_vtm_verbose%"${_vtm_verbose#?}"}"
    fi
  done
  exec 3<&- 4<&-

  if [ "$_vtm_match_count" -ne 1 ]; then
    die "Expected exactly 1 entry '${_vtm_expected_member}' in archive, found ${_vtm_match_count} (fail-closed)"
  fi
  if [ "$_vtm_match_mode" != "-" ]; then
    die "Expected '${_vtm_expected_member}' to be a regular file, got type '${_vtm_match_mode}' (fail-closed)"
  fi
}

path_contains_dir() {
  _pcd_target_norm="$(strip_trailing_slashes "$1")"
  _pcd_old_ifs="$IFS"
  _pcd_had_noglob=0
  case "$-" in
    *f*) _pcd_had_noglob=1 ;;
  esac
  set -f
  IFS=":"
  # shellcheck disable=SC2086
  for _pcd_entry in ${PATH:-}; do
    [ -n "$_pcd_entry" ] || continue
    _pcd_entry_norm="$(strip_trailing_slashes "$_pcd_entry")"
    if [ "$_pcd_entry_norm" = "$_pcd_target_norm" ]; then
      IFS="$_pcd_old_ifs"
      [ "$_pcd_had_noglob" -eq 1 ] || set +f
      return 0
    fi
  done
  IFS="$_pcd_old_ifs"
  [ "$_pcd_had_noglob" -eq 1 ] || set +f
  return 1
}

ensure_path_updated() {
  _epu_dir="$1"
  if path_contains_dir "$_epu_dir"; then
    return 0
  fi

  if [ "$NO_MODIFY_PATH" -eq 1 ]; then
    log "Add ${_epu_dir} to your PATH to run 'pob' directly."
    return 0
  fi

  _epu_shell_name="$(basename -- "${SHELL:-sh}")"
  _epu_marker="# Added by PobBot installer"
  case "$_epu_shell_name" in
    zsh)
      _epu_rc_file="${HOME}/.zshrc"
      _epu_export_line="export PATH=\"${_epu_dir}:\$PATH\""
      _epu_export_line_slash="export PATH=\"${_epu_dir}/:\$PATH\""
      ;;
    bash)
      if [ "$(uname -s)" = "Darwin" ]; then
        _epu_rc_file="${HOME}/.bash_profile"
      else
        _epu_rc_file="${HOME}/.bashrc"
      fi
      _epu_export_line="export PATH=\"${_epu_dir}:\$PATH\""
      _epu_export_line_slash="export PATH=\"${_epu_dir}/:\$PATH\""
      ;;
    fish)
      _epu_rc_file="${HOME}/.config/fish/config.fish"
      _epu_export_line="fish_add_path \"${_epu_dir}\""
      _epu_export_line_slash="fish_add_path \"${_epu_dir}/\""
      ;;
    *)
      _epu_rc_file="${HOME}/.profile"
      _epu_export_line="export PATH=\"${_epu_dir}:\$PATH\""
      _epu_export_line_slash="export PATH=\"${_epu_dir}/:\$PATH\""
      ;;
  esac

  mkdir -p -- "$(dirname -- "$_epu_rc_file")"
  touch -- "$_epu_rc_file"
  if grep -Fqx -- "$_epu_export_line" "$_epu_rc_file" || grep -Fqx -- "$_epu_export_line_slash" "$_epu_rc_file"; then
    log "PATH entry for ${_epu_dir} already present in ${_epu_rc_file}"
  else
    {
      printf '\n%s\n' "$_epu_marker"
      printf '%s\n' "$_epu_export_line"
    } >> "$_epu_rc_file"
    log "Added ${_epu_dir} to PATH in ${_epu_rc_file} (restart your shell or run: source ${_epu_rc_file})"
  fi
}

main() {
  command -v tar >/dev/null 2>&1 || die "tar is required"
  command -v mktemp >/dev/null 2>&1 || die "mktemp is required"

  _m_target="$(detect_target)"

  if [ -n "$VERSION" ]; then
    _m_ver="${VERSION#v}"
    validate_semver "$_m_ver" || die "Invalid semver version: $VERSION"
    case "$VERSION" in
      v*) _m_tag="$VERSION" ;;
      *)  _m_tag="v${_m_ver}" ;;
    esac
  else
    log "Resolving latest release from ${REPO}..."
    _m_tag="$(resolve_latest_tag)"
    _m_ver="${_m_tag#v}"
    validate_semver "$_m_ver" || die "Invalid resolved version tag: $_m_tag"
  fi

  _m_pkg_dir="pob-${_m_ver}-${_m_target}"
  _m_expected_member="${_m_pkg_dir}/pob"
  _m_archive_name="${_m_pkg_dir}.tar.gz"
  _m_base_url="https://github.com/${REPO}/releases/download/${_m_tag}"

  TMP_WORK="$(mktemp -d)"

  _m_archive_path="${TMP_WORK}/${_m_archive_name}"
  _m_sums_path="${TMP_WORK}/SHA256SUMS.txt"
  _m_extract_dir="${TMP_WORK}/extract"

  log "Downloading ${_m_archive_name} (${_m_tag})..."
  download_file "${_m_base_url}/${_m_archive_name}" "$_m_archive_path"
  log "Downloading SHA256SUMS.txt..."
  download_file "${_m_base_url}/SHA256SUMS.txt" "$_m_sums_path"

  # 1) Mandatory integrity verification before reading/extracting archive.
  verify_checksum "$_m_sums_path" "$_m_archive_name" "$_m_archive_path"

  # 2) Pre-validate tar manifest and extract ONLY the single expected binary.
  validate_tar_manifest "$_m_archive_path" "$_m_expected_member"

  mkdir -p -- "$_m_extract_dir"
  tar --no-same-owner --no-same-permissions -xzf "$_m_archive_path" -C "$_m_extract_dir" -- "$_m_expected_member"

  _m_bin_src="${_m_extract_dir}/${_m_expected_member}"
  if [ ! -d "${_m_extract_dir}/${_m_pkg_dir}" ] || [ -L "${_m_extract_dir}/${_m_pkg_dir}" ] || [ ! -f "$_m_bin_src" ] || [ -L "$_m_bin_src" ]; then
    die "Expected regular binary missing or symlinked after extraction: ${_m_expected_member}"
  fi

  mkdir -p -- "$INSTALL_DIR"
  _m_dest_bin="${INSTALL_DIR}/pob"
  if [ -L "$_m_dest_bin" ]; then
    die "Refusing to overwrite symlink at ${_m_dest_bin}"
  fi

  DEST_TMP="$(mktemp "${INSTALL_DIR}/.pob.tmp.XXXXXXXX")"
  cp -- "$_m_bin_src" "$DEST_TMP"
  chmod -- 0755 "$DEST_TMP"
  mv -f -- "$DEST_TMP" "$_m_dest_bin"
  DEST_TMP=""

  log "Installed pob to ${_m_dest_bin}"
  ensure_path_updated "$INSTALL_DIR"

  if [ "$NO_DESKTOP" -eq 0 ]; then
    if "$_m_dest_bin" desktop --help >/dev/null 2>&1; then
      log "Registering desktop launcher..."
      "$_m_dest_bin" desktop install
    else
      log "Note: 'pob desktop' command is not available in this release; skipping launcher setup."
    fi
  else
    log "Skipping desktop launcher setup (--no-desktop)."
  fi

  log "Done! Run 'pob --version' to verify."
}

main "$@"
