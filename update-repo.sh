#!/bin/sh
# Copies the newest built .deb into the Cydia repo (docs/) and rebuilds the index.
# Needs dpkg-scanpackages (Linux: apt install dpkg-dev, macOS: brew install dpkg).
set -e
cd "$(dirname "$0")"
mkdir -p docs/debs
cp packages/*.deb docs/debs/ 2>/dev/null || true
cd docs
dpkg-scanpackages -m ./debs > Packages
bzip2 -kf Packages
gzip -kf Packages
echo "Repo updated: $(grep -c '^Package:' Packages) package(s)"
