#!/bin/sh
# Publish only the curated, newly audited 1.1.15; never read a phone token.
set -eu
umask 077
cd "$(dirname "$0")/.."
[ "$#" -eq 2 ] || { echo 'Usage: sh tools/publish-public-1.1.15-deejayfish.sh CURATED_RELEASE_DIRECTORY PR_MERGE_ZIP' >&2; exit 2; }
CURATED=$(cd "$1" && pwd -P)
MERGE_ARCHIVE=$2
TAG=v1.1.15
RPM=$(PYTHONDONTWRITEBYTECODE=1 python3 -c 'import sys; sys.path.insert(0,"tools"); from select_rpm import select_rpm; from pathlib import Path; p=select_rpm(Path(sys.argv[1])); sys.exit("RPM must be in curated directory root") if p.parent.resolve()!=Path(sys.argv[1]).resolve() else print(p.name)' "$CURATED")
SOURCE=deejayfish-1.1.15.zip
PROV=deejayfish-1.1.15-build-provenance.zip
MERGE_NAME=deejayfish-pr1-merge.zip
fail() { printf '%s\n' "$*" >&2; exit 1; }
[ -f "$MERGE_ARCHIVE" ] && [ ! -L "$MERGE_ARCHIVE" ] || fail 'Expected the verified PR merge bundle ZIP.'
printf '%s  %s\n' 4d4fb25cf16fa081267356474cadc6ccd229426a667a6466959a3cd22e19417c "$MERGE_ARCHIVE" | shasum -a 256 -c -
[ -z "$(git status --porcelain)" ] || fail 'Repository is not clean.'
[ "$(git rev-parse HEAD)" = "$(git rev-parse "$TAG^{commit}")" ] || fail 'Publish from the exact 1.1.15 release commit.'
OWNER=$(gh api --hostname github.com user --jq .login)
[ "$OWNER" = newuser124531 ] || fail 'Authenticate as newuser124531 first.'
REPO="newuser124531/deejayfish"
[ "$(gh repo view "$REPO" --json visibility --jq .visibility)" = PUBLIC ] || fail 'Repository is not public.'
[ "$(gh repo view "$REPO" --json nameWithOwner --jq .nameWithOwner)" = "$REPO" ] || fail 'Unexpected repository owner/name.'
[ "$(git rev-parse "$TAG^{commit}")" = "$(gh api --hostname github.com "repos/$REPO/git/ref/tags/$TAG" --jq .object.sha)" ] || fail 'Remote release tag does not match the local release commit.'
[ -f "$CURATED/$RPM" ] && [ ! -L "$CURATED/$RPM" ] || fail 'Expected audited 1.1.15 RPM not found.'
[ -f "$CURATED/$SOURCE" ] && [ ! -L "$CURATED/$SOURCE" ] || fail '1.1.15 source ZIP not found.'
[ -f "$CURATED/SHA256SUMS" ] && [ ! -L "$CURATED/SHA256SUMS" ] || fail 'Curated checksum manifest not found.'
(cd "$CURATED" && shasum -a 256 -c SHA256SUMS)
# Do not publish another source tree under the same build tag.
STAGE=$(mktemp -d "${TMPDIR:-/tmp}/deejayfish-publish.XXXXXXXX")
trap 'rm -rf "$STAGE"' EXIT
trap 'exit 130' INT
trap 'exit 143' TERM
git show "$TAG:SOURCE-SHA256SUMS" > "$STAGE/source-manifest"
cmp -s "$STAGE/source-manifest" "$CURATED/build-provenance/source-sha256sums.txt" || fail 'RPM source manifest differs from the tagged source.'
cmp -s "$STAGE/source-manifest" SOURCE-SHA256SUMS || fail 'Current source manifest differs from release tag.'
PYTHONDONTWRITEBYTECODE=1 python3 - "$CURATED/$SOURCE" <<'PYVERIFY'
import importlib.util, pathlib, sys
sys.path.insert(0, 'tools')
spec=importlib.util.spec_from_file_location('curation','tools/curate-release.py')
m=importlib.util.module_from_spec(spec);spec.loader.exec_module(m)
archive=pathlib.Path(sys.argv[1]);m.verify_source(pathlib.Path.cwd(),archive)
# Require coverage, not just a successful check of a partial manifest.
root=archive.parent
rpm=m.select_rpm(root)
required={archive.name,'SBOM.json','RELEASE-NOTES.md','RELEASE-CHECKLIST.md','SECURITY.md','THIRD-PARTY-NOTICES.md',rpm.name}
required.update('build-provenance/'+name for name in (*m.PROVENANCE,'upstream-revision.txt',m.UPGRADE_RECEIPT))
listed={line.split('  ',1)[1] for line in (root/'SHA256SUMS').read_text().splitlines()}
if listed!=required:raise SystemExit('Incomplete or unexpected curated manifest')
for name in required:
    p=root/name
    if not p.is_file() or p.is_symlink() or not p.resolve().is_relative_to(root.resolve()):raise SystemExit('Unsafe curated file: '+name)
if 'govulncheck v1.10.0: passed' not in (root/'build-provenance/security-scan-status.txt').read_text():raise SystemExit('Successful audited scan receipt required')
receipt=root/'build-provenance'/m.UPGRADE_RECEIPT
if receipt.read_text()!=f'{m.digest(rpm)}  {rpm.name}\n':raise SystemExit('Matching SDK upgrade test receipt required')
PYVERIFY
cp "$CURATED/$RPM" "$CURATED/$SOURCE" "$STAGE/"
cp "$MERGE_ARCHIVE" "$STAGE/$MERGE_NAME"
(cd "$CURATED" && zip -q -r "$STAGE/$PROV" build-provenance SBOM.json SHA256SUMS RELEASE-NOTES.md RELEASE-CHECKLIST.md SECURITY.md THIRD-PARTY-NOTICES.md)
(cd "$STAGE" && shasum -a 256 "$RPM" "$SOURCE" "$PROV" "$MERGE_NAME" > SHA256SUMS)
# Check visibility again immediately before uploading. gh release create refuses an existing tag release.
[ "$(gh repo view "$REPO" --json visibility --jq .visibility)" = PUBLIC ] || fail 'Repository is not public.'
gh release create "$TAG" "$STAGE/$RPM" "$STAGE/$SOURCE" "$STAGE/$PROV" "$STAGE/$MERGE_NAME" "$STAGE/SHA256SUMS" --repo "$REPO" --verify-tag --latest --title 'DeejayFish 1.1.15' --notes-file RELEASE-NOTES.md
[ "$(gh release view "$TAG" --repo "$REPO" --json isDraft,isPrerelease --jq '(.isDraft == false and .isPrerelease == false)')" = true ] || fail 'Published release is not a regular release; inspect GitHub.'
[ "$(gh api --hostname github.com "repos/$REPO/releases/latest" --jq .tag_name)" = "$TAG" ] || fail 'The latest stable release does not point to this tag.'
gh release view "$TAG" --repo "$REPO" --json url,isDraft,isPrerelease,assets --jq '{url,isDraft,isPrerelease,assets:[.assets[].name]}'
