#!/bin/sh
set -eu
file=internal/mediacache/cache.go
[ "$(grep -c '^[[:space:]]*c\.recover()$' "$file")" -eq 1 ] || { echo 'Unexpected cache constructor; refusing patch' >&2; exit 1; }
sed -i '/^[[:space:]]*c\.recover()$/a\	 sfRegister(c)' "$file"
# Refuse to build against an unexpected eviction implementation.
[ "$(grep -c '^[[:space:]]*if _, busy := c\.writing\[k\]; busy {$' "$file")" -eq 1 ] || { echo 'Unexpected cache eviction loop; refusing patch' >&2; exit 1; }
sed -i '/^[[:space:]]*if _, busy := c\.writing\[k\]; busy {$/i\    if sfIsPinned(c, k) { continue }' "$file"
