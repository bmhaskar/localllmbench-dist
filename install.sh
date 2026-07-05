#!/bin/sh
# LocalLLMBench client installer.
#
#   curl -fsSL https://raw.githubusercontent.com/bmhaskar/localllmbench/main/scripts/install.sh | sh
#   (or download from the site: <SITE_URL>/install.sh)
#   ... | sh -s -- --provision <token>
#
# Detects your OS/arch, downloads the matching binary from the latest GitHub
# release, verifies its SHA-256, and installs `llmbench` to ~/.local/bin.
#
# Environment overrides:
#   LLMBENCH_REPO         GitHub owner/repo         (default: bmhaskar/localllmbench-dist)
#   LLMBENCH_VERSION      release tag, e.g. v0.1.0  (default: latest)
#   LLMBENCH_INSTALL_DIR  install directory         (default: ~/.local/bin)

set -eu

REPO="${LLMBENCH_REPO:-bmhaskar/localllmbench-dist}"
INSTALL_DIR="${LLMBENCH_INSTALL_DIR:-${HOME}/.local/bin}"
BIN="llmbench"
PROVISION_TOKEN=""

# --- helpers ----------------------------------------------------------------
err() {
  printf 'error: %s\n' "$1" >&2
  exit 1
}

have() { command -v "$1" >/dev/null 2>&1; }

# Download URL $1 to file $2 using curl or wget.
fetch() {
  if have curl; then
    curl -fsSL "$1" -o "$2"
  elif have wget; then
    wget -qO "$2" "$1"
  else
    err "need curl or wget to download"
  fi
}

# Emit URL $1 to stdout.
fetch_stdout() {
  if have curl; then
    curl -fsSL "$1"
  elif have wget; then
    wget -qO - "$1"
  else
    err "need curl or wget to download"
  fi
}

# --- args -------------------------------------------------------------------
while [ $# -gt 0 ]; do
  case "$1" in
    --provision)
      shift
      [ $# -gt 0 ] || err "--provision requires a token argument"
      PROVISION_TOKEN="$1"
      ;;
    --provision=*)
      PROVISION_TOKEN="${1#--provision=}"
      ;;
    -h | --help)
      printf 'Usage: install.sh [--provision <token>]\n'
      printf 'Env: LLMBENCH_REPO LLMBENCH_VERSION LLMBENCH_INSTALL_DIR\n'
      exit 0
      ;;
    *)
      printf 'warning: ignoring unknown argument: %s\n' "$1" >&2
      ;;
  esac
  shift
done

# --- detect platform --------------------------------------------------------
os="$(uname -s)"
arch="$(uname -m)"
case "$os" in
  Darwin)
    case "$arch" in
      arm64 | aarch64) target="aarch64-apple-darwin" ;;
      x86_64) target="x86_64-apple-darwin" ;;
      *) err "unsupported macOS arch: $arch" ;;
    esac
    ;;
  Linux)
    case "$arch" in
      x86_64 | amd64) target="x86_64-unknown-linux-musl" ;;
      aarch64 | arm64) target="aarch64-unknown-linux-musl" ;;
      *) err "unsupported Linux arch: $arch" ;;
    esac
    ;;
  *)
    err "unsupported OS: $os (Windows users: use install.ps1)"
    ;;
esac

# --- resolve version --------------------------------------------------------
tag="${LLMBENCH_VERSION:-}"
if [ -z "$tag" ]; then
  tag="$(fetch_stdout "https://api.github.com/repos/${REPO}/releases/latest" \
    | grep '"tag_name"' | head -1 | sed -E 's/.*"tag_name": *"([^"]+)".*/\1/')"
  [ -n "$tag" ] || err "could not resolve latest release for ${REPO}"
fi

asset="llmbench-${tag}-${target}.tar.gz"
base="https://github.com/${REPO}/releases/download/${tag}"

printf 'Installing %s %s (%s)\n' "$BIN" "$tag" "$target"

# --- download + verify ------------------------------------------------------
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT

fetch "${base}/${asset}" "${tmp}/${asset}" \
  || err "download failed: ${base}/${asset}"

if fetch "${base}/${asset}.sha256" "${tmp}/${asset}.sha256" 2>/dev/null; then
  expected="$(cut -d' ' -f1 <"${tmp}/${asset}.sha256")"
  if have sha256sum; then
    actual="$(sha256sum "${tmp}/${asset}" | cut -d' ' -f1)"
  elif have shasum; then
    actual="$(shasum -a 256 "${tmp}/${asset}" | cut -d' ' -f1)"
  else
    actual=""
    printf 'warning: no sha256 tool; skipping checksum verification\n' >&2
  fi
  if [ -n "$actual" ] && [ "$expected" != "$actual" ]; then
    err "checksum mismatch (expected $expected, got $actual)"
  fi
else
  printf 'warning: no published checksum; skipping verification\n' >&2
fi

# --- install ----------------------------------------------------------------
tar -xzf "${tmp}/${asset}" -C "$tmp" || err "failed to extract ${asset}"
[ -f "${tmp}/${BIN}" ] || err "archive did not contain ${BIN}"

mkdir -p "$INSTALL_DIR"
install -m 0755 "${tmp}/${BIN}" "${INSTALL_DIR}/${BIN}" 2>/dev/null \
  || { cp "${tmp}/${BIN}" "${INSTALL_DIR}/${BIN}" && chmod 0755 "${INSTALL_DIR}/${BIN}"; }

printf 'Installed %s to %s\n' "$BIN" "${INSTALL_DIR}/${BIN}"

# --- optional provisioning --------------------------------------------------
if [ -n "$PROVISION_TOKEN" ]; then
  printf 'Authenticating client...\n'
  "${INSTALL_DIR}/${BIN}" login --api-key "$PROVISION_TOKEN" \
    || printf 'warning: provisioning failed; run `%s login --api-key <key>` manually\n' "$BIN" >&2
fi

# --- PATH hint --------------------------------------------------------------
case ":${PATH}:" in
  *":${INSTALL_DIR}:"*) ;;
  *)
    printf '\n%s is not on your PATH. Add it to your shell profile:\n' "$INSTALL_DIR"
    printf '  export PATH="%s:$PATH"\n' "$INSTALL_DIR"
    ;;
esac

printf '\nRun `%s --help` to get started.\n' "$BIN"
