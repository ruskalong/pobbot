#!/usr/bin/env bash
set -euo pipefail

# PobBot CLI installer for macOS and Linux (x86_64 / arm64).
# Downloads a GitHub Release archive over HTTPS, verifies its SHA-256 checksum
# before inspecting/extracting (fail-closed), pre-validates the tar manifest and
# extracts ONLY the single `pob` binary (anti Tar-Slip), installs atomically,
# updates PATH idempotently, and optionally registers the desktop launcher.

DEFAULT_REPO="ruskalong/pobbot"
REPO="${POBBOT_REPO:-$DEFAULT_REPO}"
VERSION="${POBBOT_VERSION:-}"
INSTALL_DIR="${POBBOT_INSTALL_DIR:-${HOME}/.local/bin}"
NO_DESKTOP=0
NO_MODIFY_PATH=0
TMP_WORK=""
DEST_TMP=""

cleanup() {
  if [[ -n "${DEST_TMP:-}" && -e "$DEST_TMP" ]]; then
    rm -f -- "$DEST_TMP" || true
  fi
  if [[ -n "${TMP_WORK:-}" && -d "$TMP_WORK" ]]; then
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
  local p="$1"
  while [[ "$p" != "/" && "$p" == */ ]]; do
    p="${p%/}"
  done
  printf '%s' "$p"
}

has_control_chars() {
  case "$1" in
    *$'\n'*|*$'\r'*) return 0 ;;
  esac
  printf '%s' "$1" | LC_ALL=C grep -q '[[:cntrl:]]'
}

validate_repo() {
  local slug="$1"
  local owner name
  [[ "$slug" =~ ^[A-Za-z0-9._-]+/[A-Za-z0-9._-]+$ ]] || die "Invalid GitHub repo slug: $slug"
  owner="${slug%%/*}"
  name="${slug#*/}"
  if [[ "$owner" == "." || "$owner" == ".." || "$name" == "." || "$name" == ".." ]]; then
    die "Invalid GitHub repo slug segment ('.' or '..' forbidden): $slug"
  fi
}

validate_install_dir() {
  local dir="$1"
  [[ -n "$dir" ]] || die "Install directory must not be empty"
  [[ "$dir" == /* ]] || die "Install directory must be an absolute path: $dir"
  if has_control_chars "$dir"; then
    die "Install directory must not contain control characters or newlines"
  fi
  case "$dir" in
    *:*|*\"*|*\$*|*\`*|*\\*|*\;*|*\'*)
      die "Install directory contains forbidden characters: $dir"
      ;;
  esac
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --version)
      [[ $# -ge 2 ]] || die "--version requires a value"
      VERSION="$2"
      shift 2
      ;;
    --repo)
      [[ $# -ge 2 ]] || die "--repo requires a value"
      REPO="$2"
      shift 2
      ;;
    --install-dir)
      [[ $# -ge 2 ]] || die "--install-dir requires a value"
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
[[ -n "${HOME:-}" ]] || die "HOME environment variable is not set"
validate_install_dir "$INSTALL_DIR"
INSTALL_DIR="$(strip_trailing_slashes "$INSTALL_DIR")"

detect_target() {
  local os arch
  os="$(uname -s)"
  arch="$(uname -m)"

  case "$os" in
    Darwin)
      case "$arch" in
        arm64|aarch64) printf '%s\n' "aarch64-apple-darwin" ;;
        x86_64|amd64)  printf '%s\n' "x86_64-apple-darwin" ;;
        *) die "Unsupported macOS architecture: $arch" ;;
      esac
      ;;
    Linux)
      case "$arch" in
        x86_64|amd64)  printf '%s\n' "x86_64-unknown-linux-gnu" ;;
        aarch64|arm64) printf '%s\n' "aarch64-unknown-linux-gnu" ;;
        *) die "Unsupported Linux architecture: $arch" ;;
      esac
      ;;
    *)
      die "Unsupported operating system: $os (use install.ps1 on Windows)"
      ;;
  esac
}

download_file() {
  local url="$1"
  local dest="$2"
  if command -v curl >/dev/null 2>&1; then
    curl --proto '=https' --proto-redir '=https' --tlsv1.2 --connect-timeout 15 --max-time 300 -fsSL -o "$dest" -- "$url"
  elif command -v wget >/dev/null 2>&1; then
    wget --https-only --timeout=300 -qO "$dest" -- "$url"
  else
    die "Neither curl nor wget is installed"
  fi
}

resolve_latest_tag() {
  local latest_url effective tag api_json
  latest_url="https://github.com/${REPO}/releases/latest"
  if command -v curl >/dev/null 2>&1; then
    effective="$(curl --proto '=https' --proto-redir '=https' --tlsv1.2 --connect-timeout 15 --max-time 30 -fsSLI -o /dev/null -w '%{url_effective}' -- "$latest_url")" \
      || die "Failed to query latest release from ${latest_url}"
    case "$effective" in
      https://*) ;;
      *) die "Refusing non-HTTPS redirect target: $effective" ;;
    esac
    tag="${effective##*/}"
  elif command -v wget >/dev/null 2>&1; then
    api_json="$(wget --https-only --timeout=30 -qO- -- "https://api.github.com/repos/${REPO}/releases/latest")" \
      || die "Failed to query latest release from GitHub API"
    tag="$(printf '%s\n' "$api_json" | sed -n 's/.*"tag_name"[[:space:]]*:[[:space:]]*"\([^"]*\)".*/\1/p' | head -n 1)"
  else
    die "Neither curl nor wget is installed"
  fi

  if [[ -z "$tag" || "$tag" == "latest" ]]; then
    die "Could not resolve latest release tag for ${REPO}"
  fi
  printf '%s\n' "$tag"
}

compute_sha256() {
  local file="$1"
  if command -v sha256sum >/dev/null 2>&1; then
    sha256sum -- "$file" | awk '{print tolower($1)}'
  elif command -v shasum >/dev/null 2>&1; then
    shasum -a 256 -- "$file" | awk '{print tolower($1)}'
  elif command -v openssl >/dev/null 2>&1; then
    openssl dgst -sha256 "$file" | awk '{print tolower($NF)}'
  else
    die "No SHA-256 tool found (requires sha256sum, shasum, or openssl)"
  fi
}

verify_checksum() {
  local sums_file="$1"
  local archive_name="$2"
  local archive_path="$3"

  local matches=()
  local line clean_line digest name
  while IFS= read -r line || [[ -n "$line" ]]; do
    clean_line="${line%$'\r'}"
    [[ -n "$clean_line" ]] || continue
    # Support both "HASH  file" and "HASH *file" (and optional leading "./")
    if [[ "$clean_line" =~ ^([0-9a-fA-F]{64})[[:space:]]+\*?(\./)?(.+)$ ]]; then
      digest="${BASH_REMATCH[1]}"
      name="${BASH_REMATCH[3]}"
      if [[ "$name" == "$archive_name" ]]; then
        matches+=("$(printf '%s' "$digest" | tr '[:upper:]' '[:lower:]')")
      fi
    fi
  done < "$sums_file"

  if [[ "${#matches[@]}" -eq 0 ]]; then
    die "No SHA-256 entry found for ${archive_name} in SHA256SUMS.txt (fail-closed)"
  fi
  if [[ "${#matches[@]}" -gt 1 ]]; then
    die "Ambiguous SHA-256 entries (${#matches[@]}) found for ${archive_name} in SHA256SUMS.txt (fail-closed)"
  fi

  local expected="${matches[0]}"
  local actual
  actual="$(compute_sha256 "$archive_path")"
  if [[ "$actual" != "$expected" ]]; then
    die "SHA-256 verification FAILED for ${archive_name}! expected=${expected} actual=${actual}"
  fi
  log "SHA-256 verified: ${archive_name}"
}

validate_tar_manifest() {
  local archive_path="$1"
  local expected_member="$2"
  local list_file verbose_file
  list_file="${TMP_WORK}/tar-list.txt"
  verbose_file="${TMP_WORK}/tar-verbose.txt"

  tar -tzf "$archive_path" > "$list_file" || die "Failed to list tar archive contents"
  tar -tvzf "$archive_path" > "$verbose_file" || die "Failed to inspect tar archive metadata"

  local names=()
  local line
  while IFS= read -r line || [[ -n "$line" ]]; do
    [[ -n "$line" ]] || die "Tar archive contains empty entry name (fail-closed)"
    case "$line" in
      /*) die "Refusing tar archive with absolute entry path: $line" ;;
      *\\*) die "Refusing tar archive with backslash in entry path: $line" ;;
    esac
    if has_control_chars "$line"; then
      die "Refusing tar archive with control characters in entry name"
    fi
    if [[ "$line" =~ (^|/)\.\.(/|$) ]]; then
      die "Refusing tar archive with path traversal ('..'): $line"
    fi
    names+=("$line")
  done < "$list_file"

  local modes=()
  local mode_char
  while IFS= read -r line || [[ -n "$line" ]]; do
    [[ -n "$line" ]] || die "Tar verbose listing contains empty line (fail-closed)"
    mode_char="${line:0:1}"
    case "$mode_char" in
      -|d) modes+=("$mode_char") ;;
      *) die "Refusing tar archive containing non-regular/non-directory entry (type '${mode_char}'): $line" ;;
    esac
  done < "$verbose_file"

  if [[ "${#names[@]}" -ne "${#modes[@]}" ]]; then
    die "Tar manifest count mismatch (possible embedded newline in entry name)"
  fi

  local match_count=0
  local match_mode=""
  local i
  for ((i = 0; i < ${#names[@]}; i++)); do
    if [[ "${names[$i]}" == "$expected_member" ]]; then
      match_count=$((match_count + 1))
      match_mode="${modes[$i]}"
    fi
  done

  if [[ "$match_count" -ne 1 ]]; then
    die "Expected exactly 1 entry '${expected_member}' in archive, found ${match_count} (fail-closed)"
  fi
  if [[ "$match_mode" != "-" ]]; then
    die "Expected '${expected_member}' to be a regular file, got type '${match_mode}' (fail-closed)"
  fi
}

path_contains_dir() {
  local target_norm entry entry_norm old_ifs had_noglob
  target_norm="$(strip_trailing_slashes "$1")"
  old_ifs="$IFS"
  had_noglob=0
  case "$-" in
    *f*) had_noglob=1 ;;
  esac
  set -f
  IFS=":"
  # shellcheck disable=SC2086
  for entry in ${PATH:-}; do
    [[ -n "$entry" ]] || continue
    entry_norm="$(strip_trailing_slashes "$entry")"
    if [[ "$entry_norm" == "$target_norm" ]]; then
      IFS="$old_ifs"
      [[ "$had_noglob" -eq 1 ]] || set +f
      return 0
    fi
  done
  IFS="$old_ifs"
  [[ "$had_noglob" -eq 1 ]] || set +f
  return 1
}

ensure_path_updated() {
  local dir="$1"
  if path_contains_dir "$dir"; then
    return 0
  fi

  if [[ "$NO_MODIFY_PATH" -eq 1 ]]; then
    log "Add ${dir} to your PATH to run 'pob' directly."
    return 0
  fi

  local shell_name rc_file export_line export_line_slash marker
  shell_name="$(basename -- "${SHELL:-sh}")"
  marker="# Added by PobBot installer"
  case "$shell_name" in
    zsh)
      rc_file="${HOME}/.zshrc"
      export_line="export PATH=\"${dir}:\$PATH\""
      export_line_slash="export PATH=\"${dir}/:\$PATH\""
      ;;
    bash)
      if [[ "$(uname -s)" == "Darwin" ]]; then
        rc_file="${HOME}/.bash_profile"
      else
        rc_file="${HOME}/.bashrc"
      fi
      export_line="export PATH=\"${dir}:\$PATH\""
      export_line_slash="export PATH=\"${dir}/:\$PATH\""
      ;;
    fish)
      rc_file="${HOME}/.config/fish/config.fish"
      export_line="fish_add_path \"${dir}\""
      export_line_slash="fish_add_path \"${dir}/\""
      ;;
    *)
      rc_file="${HOME}/.profile"
      export_line="export PATH=\"${dir}:\$PATH\""
      export_line_slash="export PATH=\"${dir}/:\$PATH\""
      ;;
  esac

  mkdir -p -- "$(dirname -- "$rc_file")"
  touch -- "$rc_file"
  if grep -Fqx -- "$export_line" "$rc_file" || grep -Fqx -- "$export_line_slash" "$rc_file"; then
    log "PATH entry for ${dir} already present in ${rc_file}"
  else
    {
      printf '\n%s\n' "$marker"
      printf '%s\n' "$export_line"
    } >> "$rc_file"
    log "Added ${dir} to PATH in ${rc_file} (restart your shell or run: source ${rc_file})"
  fi
}

main() {
  command -v tar >/dev/null 2>&1 || die "tar is required"
  command -v mktemp >/dev/null 2>&1 || die "mktemp is required"

  local target tag ver pkg_dir expected_member archive_name base_url archive_path sums_path extract_dir bin_src dest_bin
  target="$(detect_target)"

  if [[ -n "$VERSION" ]]; then
    ver="${VERSION#v}"
    [[ "$ver" =~ ^[0-9]+\.[0-9]+\.[0-9]+([+-][0-9A-Za-z.-]+)?$ ]] || die "Invalid semver version: $VERSION"
    if [[ "$VERSION" == v* ]]; then
      tag="$VERSION"
    else
      tag="v${ver}"
    fi
  else
    log "Resolving latest release from ${REPO}..."
    tag="$(resolve_latest_tag)"
    ver="${tag#v}"
    [[ "$ver" =~ ^[0-9]+\.[0-9]+\.[0-9]+([+-][0-9A-Za-z.-]+)?$ ]] || die "Invalid resolved version tag: $tag"
  fi

  pkg_dir="pob-${ver}-${target}"
  expected_member="${pkg_dir}/pob"
  archive_name="${pkg_dir}.tar.gz"
  base_url="https://github.com/${REPO}/releases/download/${tag}"

  TMP_WORK="$(mktemp -d)"

  archive_path="${TMP_WORK}/${archive_name}"
  sums_path="${TMP_WORK}/SHA256SUMS.txt"
  extract_dir="${TMP_WORK}/extract"

  log "Downloading ${archive_name} (${tag})..."
  download_file "${base_url}/${archive_name}" "$archive_path"
  log "Downloading SHA256SUMS.txt..."
  download_file "${base_url}/SHA256SUMS.txt" "$sums_path"

  # 1) Mandatory integrity verification before reading/extracting archive.
  verify_checksum "$sums_path" "$archive_name" "$archive_path"

  # 2) Pre-validate tar manifest and extract ONLY the single expected binary.
  validate_tar_manifest "$archive_path" "$expected_member"

  mkdir -p -- "$extract_dir"
  tar --no-same-owner --no-same-permissions -xzf "$archive_path" -C "$extract_dir" -- "$expected_member"

  bin_src="${extract_dir}/${expected_member}"
  if [[ ! -d "${extract_dir}/${pkg_dir}" || -L "${extract_dir}/${pkg_dir}" || ! -f "$bin_src" || -L "$bin_src" ]]; then
    die "Expected regular binary missing or symlinked after extraction: ${expected_member}"
  fi

  mkdir -p -- "$INSTALL_DIR"
  dest_bin="${INSTALL_DIR}/pob"
  if [[ -L "$dest_bin" ]]; then
    die "Refusing to overwrite symlink at ${dest_bin}"
  fi

  DEST_TMP="$(mktemp "${INSTALL_DIR}/.pob.tmp.XXXXXXXX")"
  cp -- "$bin_src" "$DEST_TMP"
  chmod -- 0755 "$DEST_TMP"
  mv -f -- "$DEST_TMP" "$dest_bin"
  DEST_TMP=""

  log "Installed pob to ${dest_bin}"
  ensure_path_updated "$INSTALL_DIR"

  if [[ "$NO_DESKTOP" -eq 0 ]]; then
    if "$dest_bin" desktop --help >/dev/null 2>&1; then
      log "Registering desktop launcher..."
      "$dest_bin" desktop install
    else
      log "Note: 'pob desktop' command is not available in this release; skipping launcher setup."
    fi
  else
    log "Skipping desktop launcher setup (--no-desktop)."
  fi

  log "Done! Run 'pob --version' to verify."
}

main "$@"
