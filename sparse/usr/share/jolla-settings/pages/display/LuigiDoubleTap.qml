import QtQuick 2.0
import Sailfish.Silica 1.0
import Nemo.DBus 2.0
import com.jolla.settings 1.0

SettingsToggle {
    id: root

    property bool dt2wEnabled: true

    name: "Double-tap to wake"
    checked: dt2wEnabled
    icon.source: "image://theme/icon-m-display"

    DBusInterface {
        id: mce
        bus: DBus.SystemBus
        service: "com.nokia.mce"
        path: "/com/nokia/mce/request"
        iface: "com.nokia.mce.request"
    }

    Component.onCompleted: {
        mce.typedCall("get_config",
            [{ "type": "s", "value": "/system/osso/dsm/doubletap/mode" }],
            function(val) {
                root.dt2wEnabled = (val !== 0)
            })
    }

    onToggled: {
        var newMode = root.dt2wEnabled ? 0 : 1
        root.dt2wEnabled = !root.dt2wEnabled
        mce.typedCall("set_config", [
            { "type": "s", "value": "/system/osso/dsm/doubletap/mode" },
            { "type": "v", "value": { "type": "i", "value": newMode } }
        ])
    }
}
