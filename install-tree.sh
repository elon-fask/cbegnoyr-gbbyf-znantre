#!/usr/bin/env bash
set -euo pipefail

GOINFRE="/goinfre/$USER"
PREFIX="$GOINFRE/.local"
BINARY="$PREFIX/bin/tree"

# Colors
[[ -t 1 ]] && { G=$'\033[32m' R=$'\033[31m' C=$'\033[36m' N=$'\033[0m'; } || { G= R= C= N=; }
ok()   { printf "${G}[OK]${N} %s\n" "$*"; }
info() { printf "${C}[INFO]${N} %s\n" "$*"; }
die()  { printf "${R}[FAIL]${N} %s\n" "$*" >&2; exit 1; }

[[ -d /goinfre ]] || die "/goinfre does not exist"
mkdir -p "$PREFIX/bin" "$PREFIX/man/man1"

if command -v tree >/dev/null 2>&1; then
  ok "tree is already installed: $(command -v tree)"
  tree --version
  exit 0
fi

info "Downloading and building tree..."
TMP=$(mktemp -d)
cd "$TMP"

if command -v curl >/dev/null 2>&1; then
  curl -fsSL "https://gitlab.com/OldManProgrammer/unix-tree/-/archive/master/unix-tree-master.tar.gz" | tar -xz --strip-components=1
else
  wget -qO- "https://gitlab.com/OldManProgrammer/unix-tree/-/archive/master/unix-tree-master.tar.gz" | tar -xz --strip-components=1
fi

make PREFIX="$PREFIX" >/dev/null 2>&1
cp tree "$BINARY"
cp tree.1 "$PREFIX/man/man1/"

cd /
rm -rf "$TMP"

ok "tree installed to: $BINARY"

# Add path to rc files if missing
if ! grep -q "export PATH=.*$PREFIX/bin" "$HOME/.zshrc" 2>/dev/null; then
  echo "export PATH=\"$PREFIX/bin:\$PATH\"" >> "$HOME/.zshrc"
  info "Added to ~/.zshrc"
fi
if ! grep -q "export PATH=.*$PREFIX/bin" "$HOME/.bashrc" 2>/dev/null; then
  echo "export PATH=\"$PREFIX/bin:\$PATH\"" >> "$HOME/.bashrc"
  info "Added to ~/.bashrc"
fi

echo
info "✅ Done! In this shell run:"
echo "  export PATH=$PREFIX/bin:\$PATH"
info "Or open a new terminal and just type:"
echo "  tree --version"

