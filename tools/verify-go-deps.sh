#!/bin/sh
# Verify the reviewed module selections from OpenDeezer's pinned go.mod.
set -eu
[ "$(go env GOTOOLCHAIN)" = local ] || { echo 'Unexpected toolchain policy' >&2; exit 1; }
[ "$(go env GOSUMDB)" = sum.golang.org ] || { echo 'Checksum database must be enabled' >&2; exit 1; }
set -- golang.org/x/crypto@v0.61.0 golang.org/x/net@v0.65.0 golang.org/x/sys@v0.51.0 golang.org/x/text@v0.45.0
for pin do
    module=${pin%@*}
    expected=${pin##*@}
    selected=$(go list -m -f '{{.Version}}{{if .Replace}} (replaced){{end}}' "$module")
    [ "$selected" = "$expected" ] || { printf 'Unexpected resolved version of %s: %s (expected %s)\n' "$module" "$selected" "$expected" >&2; exit 1; }
    printf '%s %s\n' "$module" "$selected"
done
