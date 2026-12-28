#!/bin/sh
# Install everything that is needed to build the compiler on Debian 13. Has to be run as root.
#
# Usage: install-tools.sh directory
#
# The compiler is written in D, so an unmodified LDC is required. It is installed to `directory`.
# It has the version on which this compiler is based, so that `daiku-dev` can be used to compare them.
set -eu
directory=$1
version=1.43.0
checksum=35805db60f47fd1a162b2035da84d96beec37e6d1e7b1edf60498a90acfaedce

apt-get update
apt-get install -y --no-install-recommends \
    ca-certificates curl git xz-utils cmake ninja-build make g++ gdb \
    llvm-22-dev libpolly-22-dev libz3-dev libzstd-dev libxml2-dev libffi-dev zlib1g-dev \
    libcurl4-openssl-dev

archive=$(mktemp)
curl -fsSL --retry 3 -o "$archive" "https://github.com/ldc-developers/ldc/releases/download/v$version/ldc2-$version-linux-x86_64.tar.xz"
echo "$checksum  $archive" | sha256sum -c -
mkdir -p "$directory"
tar xJf "$archive" -C "$directory" --strip-components=1
rm "$archive"
