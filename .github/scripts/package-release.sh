#!/usr/bin/env bash
# Package only the tested commit, with the repository's historical tag spelling.
set -euo pipefail

tag=${1:?Usage: package-release.sh TAG OUTPUT_DIRECTORY}
output=${2:?Usage: package-release.sh TAG OUTPUT_DIRECTORY}
if [[ ! "$tag" =~ ^XCode-([0-9]+)_([0-9]+)_([0-9]+)$ ]]; then
    echo "Expected a release tag such as XCode-0_6_0" >&2
    exit 1
fi
version="${BASH_REMATCH[1]}.${BASH_REMATCH[2]}.${BASH_REMATCH[3]}"
make_version=$(sed -n 's/^VERSION[[:space:]]*=[[:space:]]*//p' GNUmakefile)
file_version=$(sed -n 's/^VERSION_NUMBER=//p' Version)
if [[ "$version" != "$make_version" || "$version" != "$file_version" ]]; then
    echo "Tag version $version must match GNUmakefile ($make_version) and Version ($file_version)" >&2
    exit 1
fi
if [[ "$(git rev-parse "refs/tags/$tag^{commit}")" != "$(git rev-parse HEAD)" ]]; then
    echo "Release tag must identify the checked-out commit" >&2
    exit 1
fi

mkdir -p "$output"
archive="libs-xcode-$version.tar.gz"
git archive --format=tar --prefix="libs-xcode-$version/" HEAD | gzip -n > "$output/$archive"
(cd "$output" && sha256sum "$archive" > "$archive.sha256")
