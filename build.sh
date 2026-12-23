#!/bin/sh
# Builds PatchCable on macOS and Linux. On Windows, use build.bat.
set -eu
cd "$(dirname "$0")"

# Homebrew's libraries are not in the linker's default folders.
LINK=""
if [ "$(uname)" = Darwin ]; then
    export MACOSX_DEPLOYMENT_TARGET=14.4
    LINK="-L$(brew --prefix)/lib"
fi

build() {
    mkdir -p "build/$1"
    echo "[Build] Compiling PatchCable ($1)..."
    odin build src -out:"build/$1/patchcable" "$2" -extra-linker-flags:"$LINK ${LDFLAGS:-}"
    echo "[Build] Done: build/$1/patchcable"
}

run_tests() {
    mkdir -p build/tests
    echo "[Test] Running $1 tests..."
    odin test "tests/$1" -out:"build/tests/test_$1"
}

case "${1:-debug}" in
debug) build debug -debug ;;
release) build release -o:speed ;;
run) build debug -debug && exec build/debug/patchcable ;;
run-release) build release -o:speed && exec build/release/patchcable ;;
test) run_tests platform && run_tests core ;;
test-linux) exec tests/linux/run.sh ;;
*)
    echo "usage: $0 [debug|release|run|run-release|test|test-linux]" >&2
    exit 2
    ;;
esac
