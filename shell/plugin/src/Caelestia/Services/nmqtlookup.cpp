// SPDX-License-Identifier: GPL-3.0-only
#include "nmqtlookup.hpp"

#include <NetworkManagerQt/ConnectionSettings>
#include <NetworkManagerQt/Manager>
#include <NetworkManagerQt/Settings>
#include <NetworkManagerQt/WirelessSetting>
#include <QFileInfo>

namespace caelestia::services::nm {

bool isPhysicalInterface(const QString& name) {
    static const bool sysClassNetPresent = QFileInfo(QStringLiteral("/sys/class/net")).isDir();
    if (!sysClassNetPresent) {
        return true;
    }
    return QFileInfo::exists(QStringLiteral("/sys/class/net/%1/device").arg(name));
}

QString keyMgmtToString(NetworkManager::WirelessSecuritySetting::KeyMgmt k) {
    switch (k) {
    case NetworkManager::WirelessSecuritySetting::Ieee8021x:
        return QStringLiteral("ieee8021x");
    case NetworkManager::WirelessSecuritySetting::WpaPsk:
        return QStringLiteral("wpa-psk");
    case NetworkManager::WirelessSecuritySetting::WpaEap:
        return QStringLiteral("wpa-eap");
    case NetworkManager::WirelessSecuritySetting::WpaEapSuiteB192:
        return QStringLiteral("wpa-eap-suite-b-192");
    case NetworkManager::WirelessSecuritySetting::SAE:
        return QStringLiteral("sae");
    case NetworkManager::WirelessSecuritySetting::OWE:
        return QStringLiteral("owe");
    case NetworkManager::WirelessSecuritySetting::Wep:
        return QStringLiteral("wep");
    case NetworkManager::WirelessSecuritySetting::WpaNone:
        return QStringLiteral("wpa-none");
    default:
        return QString();
    }
}

QByteArray ssidOf(const NetworkManager::Connection::Ptr& conn) {
    if (!conn || !conn->settings())
        return {};

    const auto ws = conn->settings()->setting(NetworkManager::Setting::SettingType::Wireless);
    if (!ws)
        return {};

    const auto* wireless = static_cast<NetworkManager::WirelessSetting*>(ws.data());
    return wireless->ssid();
}

QList<NetworkManager::Connection::Ptr> connectionsWithSettings() {
    QList<NetworkManager::Connection::Ptr> conns;
    for (const auto& conn : NetworkManager::listConnections()) {
        if (conn && conn->settings())
            conns.append(conn);
    }
    return conns;
}

QList<NetworkManager::Connection::Ptr> connectionsForSsid(const QString& ssid) {
    QList<NetworkManager::Connection::Ptr> matches;
    for (const auto& conn : connectionsWithSettings()) {
        if (ssidOf(conn) == ssid.toUtf8())
            matches.append(conn);
    }
    return matches;
}

NetworkManager::Connection::Ptr findConnectionByUuid(const QString& uuid) {
    if (uuid.isEmpty())
        return {};

    for (const auto& conn : connectionsWithSettings()) {
        if (conn->uuid() == uuid)
            return conn;
    }
    return {};
}

NetworkManager::Connection::Ptr findConnectionByName(const QString& name) {
    if (name.isEmpty())
        return {};

    for (const auto& conn : connectionsWithSettings()) {
        if (conn->uuid() == name)
            return conn;
        if (conn->settings()->id() == name)
            return conn;
        if (ssidOf(conn) == name.toUtf8())
            return conn;
    }
    return {};
}

NetworkManager::WirelessDevice::Ptr findWirelessDevice() {
    for (const auto& dev : NetworkManager::networkInterfaces()) {
        if (auto wd = dev.dynamicCast<NetworkManager::WirelessDevice>())
            return wd;
    }
    return {};
}

} // namespace caelestia::services::nm
