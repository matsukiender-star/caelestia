// SPDX-License-Identifier: GPL-3.0-only
#include <NetworkManagerQt/ActiveConnection>
#include <NetworkManagerQt/Connection>
#include <NetworkManagerQt/ConnectionSettings>
#include <NetworkManagerQt/Manager>
#include <NetworkManagerQt/Settings>
#include <QDBusPendingCallWatcher>
#include <QDBusPendingReply>
#include <QSet>

#include "NmQt.hpp"
#include "nmqtlookup.hpp"

namespace caelestia::services {

using namespace nm;

void NmQt::connectVpn(const QString& connectionName, QJSValue callback) {
    if (connectionName.isEmpty()) {
        invokeCallback(callback, false, {}, QStringLiteral("No VPN connection name specified"), -1);
        return;
    }

    m_vpnPendingConnection = connectionName;
    emit vpnPendingConnectionChanged();

    const auto connPaths = NetworkManager::listConnections();
    for (const auto& conn : connPaths) {
        if (conn && (conn->name() == connectionName || conn->uuid() == connectionName)) {
            QDBusPendingReply<QDBusObjectPath> reply =
                NetworkManager::activateConnection(conn->path(), QString(), QString());
            auto* watcher = new QDBusPendingCallWatcher(reply, this);
            connect(watcher, &QDBusPendingCallWatcher::finished, this,
                [this, connectionName, callback](QDBusPendingCallWatcher* w) {
                    w->deleteLater();
                    QDBusPendingReply<QDBusObjectPath> r = *w;
                    invokeCallback(callback, !r.isError(), r.isError() ? QString() : QStringLiteral("Connected"),
                        r.isError() ? r.error().message() : QString());
                    if (m_vpnPendingConnection == connectionName) {
                        m_vpnPendingConnection.clear();
                        emit vpnPendingConnectionChanged();
                    }
                    refreshVpnConnections();
                });
            return;
        }
    }

    invokeCallback(callback, false, {}, QStringLiteral("VPN connection not found"), -1);
    m_vpnPendingConnection.clear();
    emit vpnPendingConnectionChanged();
}

void NmQt::disconnectVpn(const QString& connectionName, QJSValue callback) {
    if (connectionName.isEmpty()) {
        invokeCallback(callback, false, {}, QStringLiteral("No VPN connection name specified"), -1);
        return;
    }

    m_vpnPendingConnection = connectionName;
    emit vpnPendingConnectionChanged();

    const auto activeConns = NetworkManager::activeConnectionsPaths();
    for (const auto& path : activeConns) {
        NetworkManager::ActiveConnection::Ptr ac = NetworkManager::findActiveConnection(path);
        if (ac && (ac->id() == connectionName || ac->uuid() == connectionName)) {
            NetworkManager::deactivateConnection(path);
            invokeCallback(callback, true, QStringLiteral("Disconnected"));
            if (m_vpnPendingConnection == connectionName) {
                m_vpnPendingConnection.clear();
                emit vpnPendingConnectionChanged();
            }
            refreshVpnConnections();
            return;
        }
    }

    invokeCallback(callback, false, {}, QStringLiteral("VPN connection not active"), -1);
    m_vpnPendingConnection.clear();
    emit vpnPendingConnectionChanged();
}

void NmQt::loadVpnConnections(QJSValue callback) {
    refreshVpnConnections();
    if (callback.isCallable()) {
        auto arr = qjsEngine(this)->toScriptValue(m_vpnConnections);
        callback.call({ arr });
    }
}

void NmQt::refreshVpnConnections() {
    QVariantList vpnList;
    QVariantMap activeVpn;

    QSet<QString> activeVpnNames;
    const auto activeConns = NetworkManager::activeConnectionsPaths();
    for (const auto& path : activeConns) {
        auto ac = NetworkManager::findActiveConnection(path);
        if (!ac)
            continue;
        auto conn = ac->connection();
        if (conn && conn->settings()) {
            auto vs = conn->settings()->setting(NetworkManager::Setting::SettingType::Vpn);
            auto wg = conn->settings()->setting(NetworkManager::Setting::SettingType::WireGuard);
            if (vs || wg) {
                activeVpnNames.insert(ac->id().toLower().trimmed());
            }
        }
    }

    const auto connPaths = NetworkManager::listConnections();
    for (const auto& conn : connPaths) {
        if (!conn || !conn->settings())
            continue;

        auto vs = conn->settings()->setting(NetworkManager::Setting::SettingType::Vpn);
        auto wg = conn->settings()->setting(NetworkManager::Setting::SettingType::WireGuard);
        if (!vs && !wg)
            continue;

        QVariantMap info;
        info[QStringLiteral("name")] = conn->name();
        info[QStringLiteral("type")] = QStringLiteral("vpn");
        info[QStringLiteral("connected")] = activeVpnNames.contains(conn->name().toLower().trimmed());
        vpnList.append(info);

        if (info[QStringLiteral("connected")].toBool())
            activeVpn = info;
    }

    std::sort(vpnList.begin(), vpnList.end(), [](const QVariant& a, const QVariant& b) {
        auto ma = a.toMap();
        auto mb = b.toMap();
        if (ma.value(QStringLiteral("connected")).toBool() != mb.value(QStringLiteral("connected")).toBool())
            return ma.value(QStringLiteral("connected")).toBool();
        return ma.value(QStringLiteral("name")).toString() < mb.value(QStringLiteral("name")).toString();
    });

    if (m_vpnConnections != vpnList) {
        m_vpnConnections = vpnList;
        emit vpnConnectionsChanged();
    }

    if (m_activeVpn != activeVpn) {
        m_activeVpn = activeVpn;
        emit activeVpnChanged();
    }
}

} // namespace caelestia::services
