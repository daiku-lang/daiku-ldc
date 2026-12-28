#!/bin/sh
# Run tests of the compiler, by default all tests for hardware descriptions.
#
# Usage: test.sh compiler results [test...]
#
# Params:
#     compiler = the directory of an installed compiler, or the directory in which it was built
#     results = directory for all generated files
#     test = tests or directories, for example `fail_compilation`
set -eu
compiler=$(realpath "$1")
mkdir -p "$2"
results=$(realpath "$2")
shift 2
cd "$(dirname "$0")/../../tests/dmd"
if [ $# -eq 0 ]
then
    set -- $(ls runnable/hdl_*.d compilable/hdl_*.d fail_compilation/hdl_*.d)
fi

# Some tests compare the paths of the libraries, and expect the ones in the source tree. If the compiler
# is installed, it uses its own copy of the libraries.
configuration=$compiler/etc/ldc2.conf
if [ -f "$compiler/import/object.d" ]
then
    runtime=$(realpath ../../runtime)
    rm -rf "$results/ldc2.conf"
    cp -r "$configuration" "$results/ldc2.conf"
    configuration=$results/ldc2.conf
    sed -i "s|^\( *\)\"-I%%ldcbinarypath%%/../import\",|\1\"-I$runtime/druntime/src\", \"-I$compiler/import\", \"-I$runtime/phobos\",|" \
        "$configuration"/*
fi

[ -x "$results/run-tests" ] || "$compiler/bin/ldc2" -of="$results/run-tests" \
    -od="$results/obj" run.d tools/paths.d
# The test runner needs a relative path.
OS=linux "$results/run-tests" "RESULTS_DIR=$(realpath --relative-to=. "$results/output")" \
    "REQUIRED_ARGS=-g -link-defaultlib-debug" "DFLAGS=-conf=$configuration" \
    DMD="$compiler/bin/ldmd2" MODEL=64 GDB_FLAGS=OFF ARGS= \
    BUILD_SHARED_LIBS=BOTH "$@"
