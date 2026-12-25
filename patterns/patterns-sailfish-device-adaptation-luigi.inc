# Feel free to disable non-critical HA parts during devel by commenting lines out
# Generated in hadk by executing: rpm/dhd/helpers/add_new_device.sh

%package -n patterns-sailfish-device-adaptation-luigi
Summary: Jolla HW Adaptation luigi
Requires: droid-hal-luigi
Requires: droid-hal-luigi-img-boot
Requires: droid-hal-luigi-kernel-modules
Requires: droid-config-luigi-sailfish
Requires: droid-config-luigi-pulseaudio-settings
Requires: droid-config-luigi-policy-settings
Requires: droid-config-luigi-preinit-plugin
Requires: droid-config-luigi-flashing
Requires: droid-config-luigi-bluez5
Requires: droid-hal-version-luigi

# Hybris packages
Requires: libhybris-libEGL
Requires: libhybris-libGLESv2
Requires: libhybris-libwayland-egl

# Sensors
Requires: hybris-libsensorfw-qt5

# Vibra
Requires: ngfd-plugin-native-vibrator
Requires: libngf-qt5-qtfeedback

# Needed for /dev/touchscreen symlink
Requires: qt5-plugin-generic-evdev

Requires: pulseaudio-modules-droid
Requires: pulseaudio-modules-droid-hidl

# The -dummy-af is needed for newer devices that run the main
# audiosystem-passthrough in qti mode (e.g. >=Android 9 Qualcomm),
# to fix non-responding Camera app and/or voice during a phone call:
#Requires: audiosystem-passthrough-dummy-af

# for audio recording to work:
Requires: qt5-qtmultimedia-plugin-mediaservice-gstmediacapture

# These need to be per-device due to differing backends (fbdev, eglfs, hwc, ..?)
Requires: qt5-qtwayland-wayland_egl
Requires: qt5-qpa-hwcomposer-plugin
Requires: qtscenegraph-adaptation

# For hybris devices with droidmedia, see HADK pdf for more information
Requires: gstreamer1.0-droid
Obsoletes: gmp-droid

# This is needed for notification LEDs
Requires: mce-plugin-libhybris

# USB mode controller
Requires: usb-moded

# Bluetooth (Android 8+ HIDL bridge)
Requires: bluebinder

# Cellular / RIL (Android 14 QTI binder bridge)
Requires: ofono-binder-plugin
Requires: ofono-binder-plugin-ext-qti
Requires: dummy_netd

# hammerhead, grouper, and maguro use this in scripts, so include for all
Requires: rfkill

# enable device lock, fingerprint daemon, and allow to select untrusted software
Requires: sailfish-devicelock-fpd
Requires: sailfish-fpd
Requires: sailfish-fpd-slave-binder

# Flashlight / torch (Android Camera HAL backed)
Requires: droidmedia-flashlight
Requires: jolla-settings-system-flashlight

# Stock Sailfish settings & features
Requires: jolla-settings-networking-multisim
Requires: jolla-settings-networking-ethernet
Requires: jolla-settings-system-packages
Requires: jolla-settings-sync
Requires: jolla-settings-system-about-resolution
Requires: jolla-settings-accounts-extensions-email

# Stock Sailfish apps
Requires: jolla-calculator
Requires: jolla-calendar
Requires: jolla-notes
Requires: jolla-email
Requires: jolla-mediaplayer
Requires: sailfish-filemanager
Requires: sailfish-weather
Requires: sailfish-weather-backend-openmeteo
Requires: sailfish-office

# Default Sailfish ambiences
Requires: sailfish-content-ambiences-default-air
Requires: sailfish-content-ambiences-default-breeze
Requires: sailfish-content-ambiences-default-earth
Requires: sailfish-content-ambiences-default-fire
Requires: sailfish-content-ambiences-default-flare
Requires: sailfish-content-ambiences-default-ruska
Requires: sailfish-content-ambiences-default-sailfish5
Requires: sailfish-content-ambiences-default-sailfish5-2
Requires: sailfish-content-ambiences-default-water

# Enable home encryption (keep disabled until doing a clean LUKS /home install)
#Requires: sailfish-device-encryption

# For GPS
Requires: geoclue-provider-hybris

# For FM radio on some QCOM devices
#Requires: qt5-qtmultimedia-plugin-mediaservice-irisradio
#Requires: jolla-mediaplayer-radio

# NFC support
# 1. binder plugin requires Android 8 or a newer base
# 2. pn54x plugin talks directly to pn54x driver
# These plugins are mutually exclusive, you need to pick one:
#Requires: nfcd-binder-plugin
#Requires: nfcd-pn54x-plugin

%description -n patterns-sailfish-device-adaptation-luigi
Pattern with packages for luigi HW Adaptation

%files -n patterns-sailfish-device-adaptation-luigi
