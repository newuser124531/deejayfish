#!/bin/sh
# Execute in the verified upstream module, using the pinned ARM64 compiler.
# The upstream commit is checked by build-core.sh before any edits.
set -eu
[ "$(go env GOTOOLCHAIN)" = local ] || { echo 'Unexpected toolchain policy' >&2; exit 1; }
[ "$(go env GOSUMDB)" = sum.golang.org ] || { echo 'Checksum database must be enabled' >&2; exit 1; }
set -- golang.org/x/crypto@v0.60.0 golang.org/x/net@v0.64.0 golang.org/x/sys@v0.50.0 golang.org/x/text@v0.44.0
# Explicit upgrade only; no @latest, broad -u, disabled checksum validation,
# or permanent relaxation of the parent build's -mod=readonly policy.
GOFLAGS= go get "$@"
for pin do
    module=${pin%@*}
    expected=${pin##*@}
    selected=$(go list -m -f '{{.Version}}{{if .Replace}} (replaced){{end}}' "$module")
    [ "$selected" = "$expected" ] || { printf 'Unexpected resolved version of %s: %s (expected %s)\n' "$module" "$selected" "$expected" >&2; exit 1; }
    printf '%s %s\n' "$module" "$selected"
done
