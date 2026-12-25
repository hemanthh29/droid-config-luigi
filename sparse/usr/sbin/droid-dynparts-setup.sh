#!/bin/sh
set -e
SLOT=$(sed -n "s/.*androidboot\.slot_suffix=\([^ ]*\).*/\1/p" /proc/cmdline)
if [ "$SLOT" = "_b" ]; then
    SLOT_NUM=1; MODEM_DEV=/dev/sde25; BT_DEV=/dev/sde26; DSP_DEV=/dev/sde28
else
    SLOT="_a"; SLOT_NUM=0; MODEM_DEV=/dev/sde4; BT_DEV=/dev/sde5; DSP_DEV=/dev/sde7
fi
/usr/sbin/dmsetup mknodes || true
# A missing or failed parser must stop boot setup before any mounts are attempted.
PARSER=/usr/sbin/parse-android-dynparts
if [ ! -x "$PARSER" ]; then
    echo "Missing executable dynamic partition parser: $PARSER" >&2
    exit 1
fi
if ! DM_TABLE=$("$PARSER" /dev/sda14 "$SLOT_NUM") || [ -z "$DM_TABLE" ]; then
    echo "Failed to read dynamic partition metadata from /dev/sda14" >&2
    exit 1
fi
/usr/sbin/dmsetup create --concise "$DM_TABLE"
/usr/sbin/dmsetup mknodes || true
mkdir -p /mnt/android_root /system /system_ext /product /vendor /vendor_dlkm /odm
mount -t ext4 -o ro /dev/mapper/dynpart-system${SLOT} /mnt/android_root || true
if [ -d /mnt/android_root/system/bin ]; then
    mount --bind /mnt/android_root/system /system || true
else
    mount --bind /mnt/android_root /system || true
fi
mount -t ext4 -o ro /dev/mapper/dynpart-system_ext${SLOT} /system_ext || true
mount -t ext4 -o ro /dev/mapper/dynpart-product${SLOT} /product || true
mount -t erofs -o ro /dev/mapper/dynpart-vendor${SLOT} /vendor || true
mount -t erofs -o ro /dev/mapper/dynpart-vendor_dlkm${SLOT} /vendor_dlkm || true
mount -t erofs -o ro /dev/mapper/dynpart-odm${SLOT} /odm || true
mkdir -p /vendor/firmware_mnt /vendor/bt_firmware /vendor/dsp
mount -t vfat -o ro,shortname=lower,uid=1000,gid=1000,dmask=227,fmask=337 "$MODEM_DEV" /vendor/firmware_mnt || true
mount -t vfat -o ro,shortname=lower,uid=1002,gid=3002,dmask=227,fmask=337 "$BT_DEV" /vendor/bt_firmware || true
mount -t ext4 -o ro "$DSP_DEV" /vendor/dsp || true

# Bind-mount matching kernel modules over /vendor/lib/modules so qca_cld3_wlan, rmnet_ctl, etc. load
KVER=$(uname -r)
if [ -d "/lib/modules/$KVER" ] && [ -d /vendor/lib/modules ]; then
    mount --bind "/lib/modules/$KVER" /vendor/lib/modules || true
fi

# Bind-mount Realme ODM audio configs so Sia81xx speaker amps are enabled.
# Patch SND_DEVICE_IN_HANDSET_MIC acdb_id 34 -> 4 to match QRD_SKU1_Handset_cal.acdb
# (otherwise send_voice_cal fails with "CmnDevinfo for the devid 00000022 not found").
[ -f /odm/etc/mixer_paths.xml ] && [ -f /vendor/etc/mixer_paths_qrdsku1.xml ] && mount --bind /odm/etc/mixer_paths.xml /vendor/etc/mixer_paths_qrdsku1.xml || true
if [ -f /odm/etc/audio_platform_info.xml ]; then
    mkdir -p /var/lib/luigi-acdb64
    sed 's/name="SND_DEVICE_IN_HANDSET_MIC" acdb_id="34"/name="SND_DEVICE_IN_HANDSET_MIC" acdb_id="4"/' /odm/etc/audio_platform_info.xml > /var/lib/luigi-acdb64/audio_platform_info.xml || true
    API_XML=/var/lib/luigi-acdb64/audio_platform_info.xml
    [ -s "$API_XML" ] || API_XML=/odm/etc/audio_platform_info.xml
    [ -f /vendor/etc/audio_platform_info_qrd.xml ] && mount --bind "$API_XML" /vendor/etc/audio_platform_info_qrd.xml || true
    [ -f /vendor/etc/audio_platform_info.xml ] && mount --bind "$API_XML" /vendor/etc/audio_platform_info.xml || true
fi

# Overlay 64-bit Qualcomm ACDB calibration libs over /vendor/lib64 (32-bit-only on luigi)
if [ -f /var/lib/luigi-acdb64/upper/libacdbloader.so ] && ! mountpoint -q /vendor/lib64; then
    mount -t overlay overlay -o lowerdir=/vendor/lib64,upperdir=/var/lib/luigi-acdb64/upper,workdir=/var/lib/luigi-acdb64/work /vendor/lib64 || true
fi

# Supply the Luigi Goodix TA when the mounted ODM lacks the firmware.
goodix_source=/usr/share/luigi/goodixfp
goodix_state=/var/lib/luigi-goodixfp
goodix_complete() {
    for suffix in b00 b01 b02 b03 b04 b05 b06 b07 mdt; do
        [ -s "$1/goodixfp.$suffix" ] || return 1
    done
}
if ! mountpoint -q /odm/vendor/firmware && ! goodix_complete /odm/vendor/firmware; then
    if goodix_complete "$goodix_source"; then
        mkdir -p "$goodix_state/upper" "$goodix_state/work"
        for suffix in b00 b01 b02 b03 b04 b05 b06 b07 mdt; do
            [ -s "$goodix_state/upper/goodixfp.$suffix" ] ||
                cp "$goodix_source/goodixfp.$suffix" "$goodix_state/upper/goodixfp.$suffix" || break
        done
        if goodix_complete "$goodix_state/upper"; then
            mount -t overlay overlay -o lowerdir=/odm/vendor/firmware,upperdir="$goodix_state/upper",workdir="$goodix_state/work" /odm/vendor/firmware || true
        fi
    fi
fi

# Ensure /data/vendor_de/0/fpdata is writable by system (qseecomd DrmLibFs fails with EACCES otherwise)
mkdir -p /data/vendor_de/0/fpdata || true
chown 1000:1000 /data/vendor_de /data/vendor_de/0 /data/vendor_de/0/fpdata || true
chmod 0771 /data/vendor_de || true
chmod 0770 /data/vendor_de/0 /data/vendor_de/0/fpdata || true

mkdir -p /var/lib/luigi-fixes

# Keep the vendor's MTP exclusions and add private home entries for Luigi.
MTP_BLACKLIST=/usr/share/mtp/blacklist-home.conf
MTP_FILTER=/var/lib/luigi-fixes/mtp-blacklist-home.conf
if [ -f "$MTP_BLACKLIST" ] && ! mountpoint -q "$MTP_BLACKLIST"; then
    if awk '
        $0 == ".gnupg" { gnupg = 1 }
        $0 == ".ash_history" { ash = 1 }
        { print }
        END {
            if (!gnupg) print ".gnupg"
            if (!ash) print ".ash_history"
        }
    ' "$MTP_BLACKLIST" > "$MTP_FILTER.tmp" &&
       chmod 0644 "$MTP_FILTER.tmp" &&
       mv -f "$MTP_FILTER.tmp" "$MTP_FILTER" &&
       mount --bind "$MTP_FILTER" "$MTP_BLACKLIST"; then
        :
    else
        rm -f "$MTP_FILTER.tmp"
        echo "Failed to apply Luigi MTP privacy exclusions" >&2
    fi
fi

# Fix broken XTRA_CA_PATH in /vendor/etc/gps.conf so xtra-daemon can verify HTTPS certs
if [ -f /vendor/etc/gps.conf ] && [ -d /etc/ssl/certs ]; then
    sed 's|^XTRA_CA_PATH=.*|XTRA_CA_PATH=/etc/ssl/certs|' /vendor/etc/gps.conf > /var/lib/luigi-fixes/gps.conf || true
    [ -s /var/lib/luigi-fixes/gps.conf ] && mount --bind /var/lib/luigi-fixes/gps.conf /vendor/etc/gps.conf || true
fi

# Copy Android 14 APEX ICU libs into hybris system/lib64 so libmedia.so satisfies bionic namespace checks
for lib in libandroidicu.so libicuuc.so libicui18n.so; do
    if [ -f "/apex/com.android.i18n/lib64/$lib" ] && [ ! -f "/usr/libexec/droid-hybris/system/lib64/$lib" ]; then
        cp -a "/apex/com.android.i18n/lib64/$lib" "/usr/libexec/droid-hybris/system/lib64/$lib" || true
    fi
done

# Ensure configfs gadget structure exists for usb-moded
mkdir -p /config /sys/kernel/config
mountpoint -q /sys/kernel/config || mount -t configfs none /sys/kernel/config || true
mountpoint -q /config || mount -t configfs none /config || true
mkdir -p /sys/kernel/config/usb_gadget/g1/strings/0x409 /sys/kernel/config/usb_gadget/g1/configs/c.1/strings/0x409 /sys/kernel/config/usb_gadget/g1/functions/rndis.usb0 || true

# Apply Luigi's service and USB settings over files owned by their upstream RPMs.
# This runs before Android init and usb-moded through droid-dynparts.service.
apply_luigi_override() {
    source_file="/usr/share/luigi/overrides/$1"
    target_file="$2"
    if [ ! -f "$source_file" ] || [ ! -f "$target_file" ]; then
        echo "Luigi override missing: $source_file or $target_file" >&2
        return 1
    fi
    if mountpoint -q "$target_file"; then
        return 0
    fi
    mount --bind "$source_file" "$target_file"
}
for rc in minimediaservice.rc minisfservice.rc servicemanager.rc; do
    apply_luigi_override "android/$rc" "/usr/libexec/droid-hybris/system/etc/init/$rc" ||
        echo "Failed to apply Luigi override for $rc" >&2
done
apply_luigi_override "usb/developer_mode-android.ini" "/etc/usb-moded/dyn-modes/developer_mode-android.ini" ||
    echo "Failed to apply Luigi Developer mode override" >&2

# Luigi uses the device-specific developer mode. Keep the packaged duplicate
# outside the mode directory so usb-moded lists the mode only once.
if [ -f /etc/usb-moded/dyn-modes/developer_mode-android.ini ] && \
   [ -f /etc/usb-moded/dyn-modes/developer_mode.ini ]; then
    mv -f /etc/usb-moded/dyn-modes/developer_mode.ini /etc/usb-moded/developer_mode.ini.stock || true
fi

# Migrate the old configfs override while retaining saved USB preferences.
USB_SETTINGS=/var/lib/usb-moded/usb-moded.ini
if [ -f "$USB_SETTINGS" ] && grep -q '^gadget_conf_directory[[:space:]]*=[[:space:]]*configs/b\.1[[:space:]]*$' "$USB_SETTINGS"; then
    [ -e "$USB_SETTINGS.pre-luigi" ] || cp -p "$USB_SETTINGS" "$USB_SETTINGS.pre-luigi" || true
    sed 's/^\(gadget_conf_directory[[:space:]]*=[[:space:]]*\)configs\/b\.1[[:space:]]*$/\1configs\/c.1/' "$USB_SETTINGS" > "$USB_SETTINGS.tmp" &&
        cat "$USB_SETTINGS.tmp" > "$USB_SETTINGS" || true
    rm -f "$USB_SETTINGS.tmp"
fi

# WLAN starts in luigi-wlan-init.service after Android hardware startup.
# Unblock Bluetooth.
which rfkill >/dev/null 2>&1 && rfkill unblock bluetooth || true
