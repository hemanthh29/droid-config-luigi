#!/bin/sh
set -eu
cd "$(dirname "$0")"
out=../../sparse/usr/libexec/luigi-fingerprint
mkdir -p "$out"
# Set CC and TARGET_FLAGS when cross-compiling on the build host.
for name in gatekeeper provision; do
 ${CC:-cc} ${TARGET_FLAGS:-} -nostdlib -shared -fPIC -O2 -Wall -Wextra -o "$out/$name.so" "$name.c"
done
