import QtQuick
import QtQuick.Controls
import qs.Common
import qs.Services
import qs.Widgets
import qs.Modules.Plugins
import "parsers.js" as Parsers

PluginComponent {
    id: root

    // ---- Configurable (from settings) ----
    readonly property string mullvadBin: (pluginData.binaryPath && pluginData.binaryPath.length > 0) ? pluginData.binaryPath : "mullvad"
    readonly property int pollSeconds: Math.max(2, parseInt(pluginData.pollInterval || "5") || 5)
    readonly property bool showLocationInPill: pluginData.showLocationInPill === undefined ? true : pluginData.showLocationInPill
    readonly property bool showIpInPopout: pluginData.showIp === undefined ? true : pluginData.showIp

    // ---- Live state ----
    property string vpnState: "unknown"
    property string country: ""
    property string city: ""
    property string ipv4: ""
    property string hostname: ""
    property bool mullvadExit: false
    property bool lockedDown: false
    property string errorMsg: ""

    property bool killSwitch: false
    property bool autoConnect: false
    property bool lanSharing: false

    property string accountNumber: ""
    property string accountExpires: ""
    property string deviceName: ""
    property var daysLeft: null

    property var relayList: []
    property bool relaysLoading: false
    property bool busy: false

    readonly property bool isConnected: vpnState === "connected"
    readonly property bool isTransitioning: vpnState === "connecting" || vpnState === "disconnecting"

    function statusColor() {
        if (vpnState === "connected")
            return Theme.success;
        if (isTransitioning)
            return Theme.warning;
        if (vpnState === "error")
            return Theme.error;
        return Theme.surfaceVariantText;
    }

    function statusIcon() {
        if (vpnState === "connected")
            return "vpn_lock";
        if (isTransitioning)
            return "sync";
        if (vpnState === "error")
            return "gpp_bad";
        return "vpn_key_off";
    }

    function pillText() {
        if (vpnState === "connected")
            return showLocationInPill ? (city || country || "Connected") : "On";
        if (vpnState === "connecting")
            return "Connecting…";
        if (vpnState === "disconnecting")
            return "…";
        if (vpnState === "error")
            return "Blocked";
        return "Off";
    }

    // ---- Command plumbing ----
    function run(idSuffix, args, cb) {
        Proc.runCommand("mullvadVpn." + idSuffix, [mullvadBin].concat(args), function (stdout, exitCode) {
            if (cb)
                cb(stdout, exitCode);
        }, 0);
    }

    function refreshStatus() {
        run("status", ["status", "-j"], function (stdout, exitCode) {
            if (exitCode !== 0)
                return;
            var s = Parsers.parseStatus(stdout);
            root.vpnState = s.state;
            root.country = s.country;
            root.city = s.city;
            root.ipv4 = s.ipv4;
            root.hostname = s.hostname;
            root.mullvadExit = s.mullvadExit;
            root.lockedDown = s.lockedDown;
            root.errorMsg = s.errorMsg;
        });
    }

    function refreshSettings() {
        var combined = mullvadBin + " lockdown-mode get; " + mullvadBin + " auto-connect get; " + mullvadBin + " lan get; " + mullvadBin + " account get";
        Proc.runCommand("mullvadVpn.settings", ["sh", "-c", combined], function (stdout, exitCode) {
            if (exitCode !== 0 && !stdout)
                return;
            var lines = stdout.split("\n");
            for (var i = 0; i < lines.length; i++) {
                var line = lines[i];
                var m;
                if ((m = line.match(/Block traffic.*:\s*(on|off)/i)))
                    root.killSwitch = m[1].toLowerCase() === "on";
                else if ((m = line.match(/Autoconnect:\s*(on|off)/i)))
                    root.autoConnect = m[1].toLowerCase() === "on";
                else if ((m = line.match(/Local network sharing.*:\s*(allow|block)/i)))
                    root.lanSharing = m[1].toLowerCase() === "allow";
            }
            var acct = Parsers.parseAccount(stdout);
            root.accountNumber = acct.account;
            root.accountExpires = acct.expires;
            root.deviceName = acct.device;
            root.daysLeft = acct.daysLeft;
        }, 0);
    }

    function refreshRelays() {
        root.relaysLoading = true;
        run("relayList", ["relay", "list"], function (stdout, exitCode) {
            root.relaysLoading = false;
            if (exitCode !== 0)
                return;
            root.relayList = Parsers.parseRelayList(stdout);
        });
    }

    function refreshAll() {
        refreshStatus();
        refreshSettings();
    }

    // ---- Actions ----
    function connectVpn() {
        root.busy = true;
        ToastService.showInfo("Mullvad: connecting…");
        run("connect", ["connect"], function () {
            root.busy = false;
            refreshStatus();
        });
    }

    function disconnectVpn() {
        root.busy = true;
        run("disconnect", ["disconnect"], function () {
            root.busy = false;
            refreshStatus();
        });
    }

    function reconnectVpn() {
        root.busy = true;
        ToastService.showInfo("Mullvad: reconnecting…");
        run("reconnect", ["reconnect"], function () {
            root.busy = false;
            refreshStatus();
        });
    }

    function toggleConnection() {
        if (isConnected || isTransitioning)
            disconnectVpn();
        else
            connectVpn();
    }

    function setLocation(args, label) {
        root.busy = true;
        ToastService.showInfo("Mullvad: " + (label || "setting location") + "…");
        run("setLocation", ["relay", "set", "location"].concat(args), function (stdout, exitCode) {
            root.busy = false;
            if (exitCode !== 0) {
                ToastService.showError ? ToastService.showError("Mullvad: failed to set location") : ToastService.showInfo("Mullvad: failed to set location");
                return;
            }
            if (root.isConnected)
                reconnectVpn();
            else
                connectVpn();
        });
    }

    function setKillSwitch(on) {
        root.killSwitch = on;
        run("killSwitch", ["lockdown-mode", "set", on ? "on" : "off"], function () {
            refreshSettings();
            refreshStatus();
        });
    }

    function setAutoConnect(on) {
        root.autoConnect = on;
        run("autoConnect", ["auto-connect", "set", on ? "on" : "off"], function () {
            refreshSettings();
        });
    }

    function setLan(on) {
        root.lanSharing = on;
        run("lan", ["lan", "set", on ? "allow" : "block"], function () {
            refreshSettings();
        });
    }

    Component.onCompleted: {
        refreshAll();
        refreshRelays();
    }

    Timer {
        id: statusTimer
        interval: root.pollSeconds * 1000
        repeat: true
        running: true
        onTriggered: root.refreshStatus()
    }

    Timer {
        id: settingsTimer
        interval: 60000
        repeat: true
        running: true
        onTriggered: root.refreshSettings()
    }

    // ---- Control Center integration ----
    ccWidgetIcon: statusIcon()
    ccWidgetPrimaryText: "Mullvad"
    ccWidgetSecondaryText: {
        if (isConnected)
            return city || country || "Connected";
        if (isTransitioning)
            return Parsers.stateLabel(vpnState);
        return "Disconnected";
    }
    ccWidgetIsActive: isConnected
    onCcWidgetToggled: toggleConnection()

    ccDetailContent: Component {
        Column {
            width: parent.width
            spacing: Theme.spacingS

            StyledText {
                text: Parsers.stateLabel(root.vpnState) + (root.isConnected && root.city ? " · " + root.city : "")
                color: root.statusColor()
                font.pixelSize: Theme.fontSizeMedium
                font.weight: Font.Medium
            }

            StyledText {
                visible: root.ipv4.length > 0
                text: root.ipv4
                color: Theme.surfaceVariantText
                font.pixelSize: Theme.fontSizeSmall
            }

            DankButton {
                width: parent.width
                text: root.isConnected ? "Disconnect" : "Connect"
                iconName: root.isConnected ? "link_off" : "vpn_lock"
                backgroundColor: root.isConnected ? Theme.error : Theme.primary
                textColor: root.isConnected ? Theme.errorText ?? Theme.surfaceText : Theme.primaryText
                onClicked: root.toggleConnection()
            }
        }
    }

    // ---- Bar pills ----
    horizontalBarPill: Component {
        Row {
            spacing: Theme.spacingXS

            DankIcon {
                name: root.statusIcon()
                color: root.statusColor()
                font.pixelSize: root.iconSize
                anchors.verticalCenter: parent.verticalCenter

                RotationAnimator on rotation {
                    running: root.isTransitioning
                    from: 0
                    to: 360
                    duration: 1000
                    loops: Animation.Infinite
                }
            }

            StyledText {
                text: root.pillText()
                color: root.statusColor()
                font.pixelSize: Theme.fontSizeMedium
                font.weight: root.isConnected ? Font.Medium : Font.Normal
                anchors.verticalCenter: parent.verticalCenter
            }
        }
    }

    verticalBarPill: Component {
        Column {
            spacing: Theme.spacingXS

            DankIcon {
                name: root.statusIcon()
                color: root.statusColor()
                font.pixelSize: Theme.iconSize - 6
                anchors.horizontalCenter: parent.horizontalCenter

                RotationAnimator on rotation {
                    running: root.isTransitioning
                    from: 0
                    to: 360
                    duration: 1000
                    loops: Animation.Infinite
                }
            }
        }
    }

    popoutWidth: 400
    popoutHeight: 620

    popoutContent: Component {
        PopoutComponent {
            id: pop
            headerText: "Mullvad VPN"
            detailsText: ""
            showCloseButton: true

            Component.onCompleted: {
                root.refreshAll();
                if (!root.relayList || root.relayList.length === 0)
                    root.refreshRelays();
            }

            // Everything below the header lives in this fixed-height container so
            // the location list can flex to fill remaining space.
            Item {
                width: parent.width
                height: root.popoutHeight - pop.headerHeight - pop.detailsHeight - Theme.spacingS

                // --- Status card ---
                StyledRect {
                    id: statusCard
                    anchors.top: parent.top
                    width: parent.width
                    height: statusCol.implicitHeight + Theme.spacingM * 2
                    radius: Theme.cornerRadius
                    color: Theme.surfaceContainerHigh

                    Rectangle {
                        anchors.left: parent.left
                        anchors.top: parent.top
                        anchors.bottom: parent.bottom
                        width: 4
                        radius: 2
                        color: root.statusColor()
                    }

                    Column {
                        id: statusCol
                        anchors.fill: parent
                        anchors.margins: Theme.spacingM
                        anchors.leftMargin: Theme.spacingM + 6
                        spacing: 2

                        Row {
                            spacing: Theme.spacingS
                            DankIcon {
                                name: root.statusIcon()
                                color: root.statusColor()
                                font.pixelSize: Theme.iconSize
                                anchors.verticalCenter: parent.verticalCenter
                            }
                            StyledText {
                                text: Parsers.stateLabel(root.vpnState)
                                color: root.statusColor()
                                font.pixelSize: Theme.fontSizeLarge + 2
                                font.weight: Font.Bold
                                anchors.verticalCenter: parent.verticalCenter
                            }
                            StyledText {
                                visible: root.lockedDown
                                text: "· kill switch"
                                color: Theme.surfaceVariantText
                                font.pixelSize: Theme.fontSizeSmall
                                anchors.verticalCenter: parent.verticalCenter
                            }
                        }

                        StyledText {
                            text: {
                                var parts = [];
                                if (root.country)
                                    parts.push(root.country);
                                if (root.city)
                                    parts.push(root.city);
                                var loc = parts.join(", ");
                                if (!loc)
                                    return root.isConnected ? "Connected" : "Not connected";
                                return loc;
                            }
                            color: Theme.surfaceText
                            font.pixelSize: Theme.fontSizeMedium
                        }

                        StyledText {
                            visible: root.showIpInPopout && root.ipv4.length > 0
                            text: root.ipv4 + (root.isConnected ? (root.mullvadExit ? "  · Mullvad" : "  · not Mullvad") : "  · your IP")
                            color: root.isConnected && root.mullvadExit ? Theme.success : Theme.surfaceVariantText
                            font.pixelSize: Theme.fontSizeSmall
                        }

                        StyledText {
                            visible: root.hostname.length > 0
                            text: "Server: " + root.hostname
                            color: Theme.surfaceVariantText
                            font.pixelSize: Theme.fontSizeSmall
                        }

                        StyledText {
                            visible: root.vpnState === "error" && root.errorMsg.length > 0
                            text: root.errorMsg
                            color: Theme.error
                            font.pixelSize: Theme.fontSizeSmall
                            width: statusCol.width
                            wrapMode: Text.WordWrap
                        }
                    }
                }

                // --- Connect / Disconnect / Reconnect ---
                Row {
                    id: actionRow
                    anchors.top: statusCard.bottom
                    anchors.topMargin: Theme.spacingM
                    width: parent.width
                    spacing: Theme.spacingS

                    DankButton {
                        width: root.isConnected ? parent.width - 48 - Theme.spacingS : parent.width
                        buttonHeight: 44
                        text: root.isConnected ? "Disconnect" : (root.isTransitioning ? "Cancel" : "Connect")
                        iconName: root.isConnected ? "link_off" : "vpn_lock"
                        backgroundColor: root.isConnected || root.isTransitioning ? Theme.error : Theme.primary
                        textColor: root.isConnected || root.isTransitioning ? (Theme.errorText ?? Theme.surfaceText) : Theme.primaryText
                        enabled: !root.busy
                        onClicked: root.toggleConnection()
                    }

                    StyledRect {
                        visible: root.isConnected
                        width: 48
                        height: 44
                        radius: Theme.cornerRadius
                        color: reconnectArea.containsMouse ? Theme.primaryHover : Theme.surfaceContainerHigh
                        DankIcon {
                            anchors.centerIn: parent
                            name: "refresh"
                            color: Theme.primary
                            font.pixelSize: Theme.iconSize - 2
                        }
                        MouseArea {
                            id: reconnectArea
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.reconnectVpn()
                        }
                    }
                }

                // --- Quick toggles ---
                Row {
                    id: toggleRow
                    anchors.top: actionRow.bottom
                    anchors.topMargin: Theme.spacingM
                    width: parent.width
                    spacing: Theme.spacingS

                    property real chipWidth: (width - spacing * 2) / 3

                    Repeater {
                        model: [
                            {key: "kill", icon: "security", label: "Kill switch", active: root.killSwitch},
                            {key: "auto", icon: "bolt", label: "Auto-connect", active: root.autoConnect},
                            {key: "lan", icon: "lan", label: "Local network", active: root.lanSharing}
                        ]
                        delegate: StyledRect {
                            width: toggleRow.chipWidth
                            height: 64
                            radius: Theme.cornerRadius
                            color: modelData.active ? Theme.primarySelected : Theme.surfaceContainerHigh

                            Column {
                                anchors.centerIn: parent
                                spacing: 4
                                width: parent.width
                                DankIcon {
                                    name: modelData.icon
                                    color: modelData.active ? Theme.primary : Theme.surfaceVariantText
                                    font.pixelSize: Theme.iconSize - 2
                                    anchors.horizontalCenter: parent.horizontalCenter
                                }
                                StyledText {
                                    text: modelData.label
                                    color: modelData.active ? Theme.primary : Theme.surfaceVariantText
                                    font.pixelSize: Theme.fontSizeSmall - 1
                                    width: parent.width - 4
                                    horizontalAlignment: Text.AlignHCenter
                                    elide: Text.ElideRight
                                    anchors.horizontalCenter: parent.horizontalCenter
                                }
                            }

                            MouseArea {
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    if (modelData.key === "kill")
                                        root.setKillSwitch(!root.killSwitch);
                                    else if (modelData.key === "auto")
                                        root.setAutoConnect(!root.autoConnect);
                                    else
                                        root.setLan(!root.lanSharing);
                                }
                            }
                        }
                    }
                }

                // --- Location search ---
                DankTextField {
                    id: searchField
                    anchors.top: toggleRow.bottom
                    anchors.topMargin: Theme.spacingM
                    width: parent.width
                    leftIconName: "search"
                    placeholderText: "Search location…"
                }

                StyledText {
                    id: relayHint
                    anchors.top: searchField.bottom
                    anchors.topMargin: Theme.spacingXS
                    visible: root.relaysLoading || (root.relayList.length === 0)
                    text: root.relaysLoading ? "Loading relays…" : "No relays — tap refresh"
                    color: Theme.surfaceVariantText
                    font.pixelSize: Theme.fontSizeSmall
                }

                // --- Location list ---
                StyledRect {
                    id: listContainer
                    anchors.top: searchField.bottom
                    anchors.topMargin: Theme.spacingS
                    anchors.bottom: accountFooter.top
                    anchors.bottomMargin: Theme.spacingS
                    width: parent.width
                    radius: Theme.cornerRadius
                    color: Theme.surfaceContainer
                    clip: true

                    function filtered() {
                        var q = searchField.text.toLowerCase().trim();
                        if (!q)
                            return root.relayList;
                        var out = [];
                        for (var i = 0; i < root.relayList.length; i++) {
                            if (root.relayList[i].search.indexOf(q) !== -1)
                                out.push(root.relayList[i]);
                        }
                        return out;
                    }

                    ListView {
                        id: locationList
                        anchors.fill: parent
                        anchors.margins: Theme.spacingXS
                        clip: true
                        spacing: 2
                        model: listContainer.filtered()
                        boundsBehavior: Flickable.StopAtBounds

                        delegate: Rectangle {
                            width: locationList.width
                            height: 38
                            radius: Theme.cornerRadius
                            property bool current: root.isConnected && (modelData.isCountry ? (root.country.toLowerCase() === modelData.label.toLowerCase()) : (root.city.toLowerCase() === modelData.label.toLowerCase()))
                            color: rowArea.containsMouse ? Theme.primaryHover : (current ? Theme.primaryBackground : "transparent")

                            Row {
                                anchors.left: parent.left
                                anchors.leftMargin: modelData.isCountry ? Theme.spacingS : Theme.spacingS + Theme.spacingL
                                anchors.verticalCenter: parent.verticalCenter
                                spacing: Theme.spacingS

                                DankIcon {
                                    name: modelData.isCountry ? "public" : "location_city"
                                    color: current ? Theme.primary : Theme.surfaceVariantText
                                    font.pixelSize: Theme.iconSizeSmall
                                    anchors.verticalCenter: parent.verticalCenter
                                }
                                StyledText {
                                    text: modelData.label
                                    color: current ? Theme.primary : Theme.surfaceText
                                    font.pixelSize: Theme.fontSizeMedium
                                    font.weight: modelData.isCountry ? Font.Medium : Font.Normal
                                    anchors.verticalCenter: parent.verticalCenter
                                }
                            }

                            StyledText {
                                anchors.right: parent.right
                                anchors.rightMargin: Theme.spacingS
                                anchors.verticalCenter: parent.verticalCenter
                                text: modelData.isCountry ? (modelData.relayCount + "") : modelData.code
                                color: Theme.surfaceVariantText
                                font.pixelSize: Theme.fontSizeSmall - 1
                            }

                            MouseArea {
                                id: rowArea
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: root.setLocation(modelData.args, modelData.label)
                            }
                        }

                        ScrollBar.vertical: ScrollBar {
                            policy: locationList.contentHeight > locationList.height ? ScrollBar.AsNeeded : ScrollBar.AlwaysOff
                        }
                    }
                }

                // --- Account footer ---
                Item {
                    id: accountFooter
                    anchors.bottom: parent.bottom
                    width: parent.width
                    height: 28

                    StyledText {
                        anchors.left: parent.left
                        anchors.verticalCenter: parent.verticalCenter
                        text: root.deviceName ? root.deviceName : "Mullvad account"
                        color: Theme.surfaceVariantText
                        font.pixelSize: Theme.fontSizeSmall
                    }

                    StyledText {
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        visible: root.daysLeft !== null
                        text: root.daysLeft !== null ? (root.daysLeft + " days left") : ""
                        color: (root.daysLeft !== null && root.daysLeft < 5) ? Theme.error : Theme.surfaceVariantText
                        font.pixelSize: Theme.fontSizeSmall
                    }
                }
            }
        }
    }
}
