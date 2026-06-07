import QtQuick
import qs.Common
import qs.Widgets
import qs.Modules.Plugins

PluginSettings {
    id: root
    pluginId: "mullvadVpn"

    StyledText {
        width: parent.width
        text: "Configure how the Mullvad VPN widget behaves. The Mullvad daemon (mullvad-daemon) and CLI must be installed and running."
        font.pixelSize: Theme.fontSizeMedium
        color: Theme.surfaceVariantText
        wrapMode: Text.WordWrap
    }

    StringSetting {
        settingKey: "binaryPath"
        label: "Mullvad CLI path"
        description: "Path to the mullvad binary (leave as 'mullvad' if it is on your PATH)"
        placeholder: "mullvad"
        defaultValue: "mullvad"
    }

    SelectionSetting {
        settingKey: "pollInterval"
        label: "Status refresh interval"
        description: "How often to poll the VPN tunnel state"
        options: [
            {label: "2 seconds", value: "2"},
            {label: "5 seconds", value: "5"},
            {label: "10 seconds", value: "10"},
            {label: "30 seconds", value: "30"}
        ]
        defaultValue: "5"
    }

    ToggleSetting {
        settingKey: "showLocationInPill"
        label: "Show location in bar"
        description: "Display the connected city/country in the bar pill (otherwise just On/Off)"
        defaultValue: true
    }

    ToggleSetting {
        settingKey: "showIp"
        label: "Show IP address"
        description: "Display the current public IP address in the popout"
        defaultValue: true
    }
}
