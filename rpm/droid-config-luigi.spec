# These and other macros are documented in ../droid-configs-device/droid-configs.inc
# Feel free to cleanup this file by removing comments, once you have memorised them ;)

%define device luigi
%define vendor realme
%define android_version_major 14

%define vendor_pretty Realme
%define device_pretty Realme 10 Pro 5G

# Community HW adaptations need this
%define community_adaptation 1

# Pixel ratio 1.0 was originally jolla phone with 245ppi, and the devices
# should roughly have their ppi compared to that. Large displays can use
# bigger ratio if seen fit. Values are with 0.25 increments.
%define pixel_ratio 1.5

# LVM root logical volume size in MB (default in droid-configs.inc is 2500)
%define lvm_root_size 4096

# USB mode application helper
Requires: /usr/bin/gdbus

# Optional Wi-Fi sharing service runtime tools
Requires: connman-tools
Requires: busybox-symlinks-dhcp
Requires: iw
Requires: iproute
Requires: iptables
Requires: wpa_supplicant

Provides: ofono-configs
Obsoletes: ofono-configs-binder
Conflicts: ofono-configs-binder

%include droid-configs-device/droid-configs.inc
%include patterns/patterns-sailfish-device-adaptation-luigi.inc
%include patterns/patterns-sailfish-device-configuration-luigi.inc

# IMPORTANT if you want to comment out any macros in your .spec, delete the %
# sign, otherwise they will remain defined! E.g.:
#define some_macro "I'll not be defined because I don't have % in front"

