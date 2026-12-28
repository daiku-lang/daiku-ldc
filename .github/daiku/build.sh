#!/bin/sh
# Build the compiler and create an archive for Debian 13.
#
# Usage: build.sh host-compiler directory
#
# Params:
#     host-compiler = the directory of an unmodified LDC, see `install-tools.sh`
#     directory = directory for all generated files. The compiler is installed to `directory/ldc`,
#         and the archive has the name `directory/ldc2-<version>-linux-x86_64.tar.xz`.
set -eu
source=$(realpath "$(dirname "$0")/../..")
host=$(realpath "$1")
mkdir -p "$2"
directory=$(realpath "$2")

# LLVM is linked statically, so that the archive does not need the LLVM package of Debian.
cmake -G Ninja -S "$source" -B "$directory/build" \
    -DCMAKE_BUILD_TYPE=Release \
    -DCMAKE_INSTALL_PREFIX="$directory/ldc" \
    -DINCLUDE_INSTALL_DIR="$directory/ldc/import" \
    -DD_COMPILER="$host/bin/ldmd2" \
    -DLLVM_ROOT_DIR=/usr/lib/llvm-22 \
    -DLLVM_IS_SHARED=OFF \
    -DLDC_INSTALL_LTOPLUGIN=OFF \
    -DLDC_INSTALL_LLVM_RUNTIME_LIBS=OFF

# Building the front end requires a lot of memory, so nothing else is built at the same time.
ninja -C "$directory/build" obj/ldc2.o
ninja -C "$directory/build" all

rm -rf "$directory/ldc"
ninja -C "$directory/build" install > /dev/null
cp "$source/LICENSE" "$directory/ldc/"
strip "$directory/ldc/bin/ldc2" "$directory/ldc/bin/ldmd2"

# A name for scripts which must not use an unmodified LDC by accident
ln -s ldc2 "$directory/ldc/bin/daiku-ldc2"

# The archive can be extracted to any directory.
sed -i "s|$directory/ldc/|%%ldcbinarypath%%/../|g" "$directory"/ldc/etc/ldc2.conf/*

version=$("$directory/ldc/bin/ldc2" --version | sed -n '1s/.*(\(.*\)).*/\1/p')
archive="$directory/ldc2-$version-linux-x86_64.tar.xz"
# The flag `S` excludes the targets of links.
tar cJf "$archive" -C "$directory" --transform "s|^ldc|ldc2-$version|S" ldc
echo "$archive"
