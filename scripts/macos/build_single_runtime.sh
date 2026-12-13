#!/usr/bin/env bash
set -euo pipefail

obfuscator=$1
whitebox=$2
output=$3
work=$(mktemp -d "${TMPDIR:-/tmp}/fly-native.XXXXXXXX")
trap 'rm -rf "$work"' EXIT

# Keep each cgo entry point in its own package so private names stay isolated.
for name in obfuscator whitebox; do
  if [[ $name == obfuscator ]]; then
    src=$obfuscator
    entry=shared
  else
    src=$whitebox
    entry=signer
  fi
  dest="$work/fly-narwhal-$name"
  mkdir "$dest"
  cp -R "$src/internal" "$dest/"
  sed "s/^package main$/package $name/" "$src/cmd/$entry/main.go" > "$dest/bridge.go"
done

cat > "$work/go.mod" <<'EOF'
module github.com/Jankin-Wu

go 1.22
EOF
cat > "$work/main.go" <<'EOF'
package main

import (
  _ "github.com/Jankin-Wu/fly-narwhal-obfuscator"
  _ "github.com/Jankin-Wu/fly-narwhal-whitebox"
)

func main() {}
EOF

(cd "$work" && GOWORK=off go build -tags secretgen,wbgen -buildmode=c-shared -trimpath -ldflags '-s -w' -o "$output" .)
exports=$(nm -gUj "$output")
for symbol in fnob_{get_abi_version,get_secret,zeroize,last_error_code} fnwb_{get_abi_version,sign,zeroize,last_error_code}; do
  grep -Fxq "_$symbol" <<< "$exports" || { echo "Missing export: $symbol" >&2; exit 1; }
done
