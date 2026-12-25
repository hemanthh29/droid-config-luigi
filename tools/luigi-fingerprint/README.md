# Luigi fingerprint Gatekeeper integration

The installed Sailfish Binder fingerprint slave uses Gatekeeper UID 0 for
verification. On Luigi this returned an invalid authentication token. Its
standalone initialization also attempted Gatekeeper delete-all-users. The
Luigi adapter routes the slave's verification to a separate, per-installation
hardware-backed identity and rejects other Gatekeeper operations from the
slave. It forwards real verification responses without modifying tokens.

The preparation script provisions a new identity only on a fresh install
without an existing fingerprint handle. It keeps the randomly generated UID and
provisioning state in /var/lib/luigi-fingerprint with root-only access. An
interrupted or existing installation requires manual inspection. The script
never deletes Gatekeeper identities. The UID range is outside the normal
Android user-ID range. The new identity remains in secure storage if the local
files are removed.

The live phone was migrated with a backup of its original handle. Enrollment
and fingerprint unlock were tested by the owner. A fresh image's automatic
provisioning path has been checked with a mock, and still needs a clean-install
device test.

## Build

The AArch64 libraries in sparse/usr/libexec/luigi-fingerprint are built from
these sources with build.sh. Set CC and TARGET_FLAGS for the local cross
compiler, or run build.sh with a native AArch64 compiler. For example, with
the HADK clang toolchain:

    CC=/path/to/clang TARGET_FLAGS='--target=aarch64-linux-gnu -fuse-ld=lld' ./build.sh

The service drop-in runs luigi-fp-prepare before the fingerprint daemon.
The adapter is specific to the tested sailfish-fpd-slave-binder 1.5.6
libgbinder interface. Recheck it when updating that package.
