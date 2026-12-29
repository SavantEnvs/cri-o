#!/usr/bin/env bash
#
# mayhem/build.sh — build CRI-O's native Go fuzz harnesses (mayhem/harnesses/*) as
# ASan libFuzzer binaries (go-118-fuzz-build + clang link), and pre-build the
# functional test binaries used by mayhem/test.sh.
#
# Runs in the commit image as `mayhem` in /mayhem. GOROOT/GOPATH/GOMODCACHE are pinned
# by the Dockerfile ENV under /opt/toolchains. Air-gapped re-run (SPEC §6.5): the module
# cache is also used as a file proxy, network is only a fallback for the first build.
set -euo pipefail

[ -n "${SOURCE_DATE_EPOCH:-}" ] || unset SOURCE_DATE_EPOCH

: "${CC:=clang}" ; : "${CXX:=clang++}" ; : "${LIB_FUZZING_ENGINE:=-fsanitize=fuzzer}"
# Go's libFuzzer link is ASan-only (the Go runtime is not UBSan-instrumented).
: "${SANITIZER_FLAGS=-fsanitize=address}"
: "${MAYHEM_JOBS:=$(nproc)}"
export CC CXX LIB_FUZZING_ENGINE SANITIZER_FLAGS MAYHEM_JOBS
: "${GO_DEBUG_FLAGS:=-g -gdwarf-3}"

export GOFLAGS="${GOFLAGS:--mod=mod}"
export GOPROXY="${GOPROXY:-file://$(go env GOMODCACHE)/cache/download,https://proxy.golang.org,direct}"
export GOFLAGS="$GOFLAGS -buildvcs=false"
# cgo libseccomp needs the `seccomp` tag; the others keep the build self-contained.
TAGS="seccomp containers_image_openpgp exclude_graphdriver_btrfs exclude_graphdriver_devicemapper containers_image_ostree_stub"
export CGO_ENABLED=1

SRC="${SRC:-/mayhem}"
cd "$SRC"
go version

# The go-118-fuzz-build testing shim must be on the module graph (a trailing tidy would prune it).
go get github.com/AdamKorcz/go-118-fuzz-build/testing@v0.0.0-20250520111509-a70c2aa677fa

mkdir -p "$SRC/build"
SHIM_O="$SRC/build/go_runtime_ready.o"
$CC $GO_DEBUG_FLAGS -c "$SRC/mayhem/go_runtime_ready.c" -o "$SHIM_O"

LSAN_O="$SRC/build/lsan_off.o"
$CXX $SANITIZER_FLAGS $GO_DEBUG_FLAGS -c "$SRC/mayhem/lsan_off.cc" -o "$LSAN_O"

# <target>:<FuzzFunc>
for spec in \
  fuzz_seccomp_profile:FuzzLoadProfile \
  fuzz_device_annotation:FuzzDevicesFromAnnotation \
  fuzz_runtime_features:FuzzLoadRuntimeFeatures \
  fuzz_shim_address:FuzzParseShimAddress \
  fuzz_image_refs:FuzzParseImageRefs \
  fuzz_apparmor:FuzzApply \
  fuzz_config_file:FuzzUpdateFromFile \
  fuzz_seccomp_artifact:FuzzParseSeccompArtifact \
  fuzz_workload_annotations:FuzzMutateSpecGivenAnnotations \
  fuzz_small_parsers:FuzzSmallParsers
do
  TARGET="${spec%%:*}"; FUNC="${spec##*:}"
  echo "=== building $TARGET ($FUNC) ==="
  go-118-fuzz-build -tags "${TAGS// /,}" -func "$FUNC" \
      -o "$SRC/build/$TARGET.a" "github.com/cri-o/cri-o/mayhem/harnesses/$TARGET"
  $CXX $SANITIZER_FLAGS $LIB_FUZZING_ENGINE $GO_DEBUG_FLAGS "$SHIM_O" "$LSAN_O" \
      "$SRC/build/$TARGET.a" $(pkg-config --libs libseccomp) -o "$SRC/build/$TARGET"
  nm "$SRC/build/$TARGET" | grep ' T LLVMFuzzerInitialize$' >/dev/null \
    || { echo "build.sh: init-ordering shim missing from $TARGET" >&2; exit 1; }
  echo "built $SRC/build/$TARGET"
done

# Functional test binaries (project's NORMAL flags, no sanitizer); test.sh only runs them.
mkdir -p "$SRC/build/tests"
# (CRI-O's unit tests need the `test` tag: e.g. cmdrunner.SetMocked.)
# Every package with unit tests (harness packages and the integration helpers under test/ aside).
# test.sh decides which of them can run in the image and states why for the rest.
for pkg in $(go list -tags "test $TAGS" -f '{{if or .TestGoFiles .XTestGoFiles}}{{.Dir}}{{end}}' ./... \
               | sed "s|^$SRC/||" | grep -vE '^(mayhem/|test/)' | sort); do
  name="$(echo "$pkg" | tr / _)"
  go test -tags "test $TAGS" -c -o "$SRC/build/tests/$name.test" "./$pkg"
  echo "$pkg" > "$SRC/build/tests/$name.dir"   # test.sh runs each binary from its package dir
done
echo "build.sh complete"
