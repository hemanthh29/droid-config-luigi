#!/bin/sh
set -e
SLOT=$(sed -n "s/.*androidboot\.slot_suffix=\([^ ]*\).*/\1/p" /proc/cmdline)
if [ "$SLOT" = "_b" ]; then
    SLOT_NUM=1; MODEM_DEV=/dev/sde25; BT_DEV=/dev/sde26; DSP_DEV=/dev/sde28
else
    SLOT="_a"; SLOT_NUM=0; MODEM_DEV=/dev/sde4; BT_DEV=/dev/sde5; DSP_DEV=/dev/sde7
fi
/usr/sbin/dmsetup mknodes || true
/usr/sbin/dmsetup create --concise "$(/usr/sbin/parse-android-dynparts /dev/sda14 $SLOT_NUM)"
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

# Overlay official Realme Goodix G_3956 TA firmware (missing from LineageOS 21 base)
if [ -f /var/lib/luigi-goodixfp/upper/goodixfp.mdt ] && ! mountpoint -q /odm/vendor/firmware; then
    mount -t overlay overlay -o lowerdir=/odm/vendor/firmware,upperdir=/var/lib/luigi-goodixfp/upper,workdir=/var/lib/luigi-goodixfp/work /odm/vendor/firmware || true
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
