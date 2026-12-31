// SPDX-License-Identifier: GPL-3.0-only
#include <NetworkManagerQt/Connection>
#include <NetworkManagerQt/ConnectionSettings>
#include <NetworkManagerQt/IpAddress>
#include <NetworkManagerQt/Ipv4Setting>
#include <NetworkManagerQt/Manager>
#include <NetworkManagerQt/Settings>
#include <NetworkManagerQt/Utils>
#include <NetworkManagerQt/WirelessDevice>
#include <NetworkManagerQt/WirelessSecuritySetting>
#include <NetworkManagerQt/WirelessSetting>
#include <QDBusPendingCallWatcher>
#include <QDBusPendingReply>
#include <QHostAddress>
#include <QSet>
#include <QSharedPointer>

#include "NmQt.hpp"
#include "nmqtlookup.hpp"

namespace caelestia::services {

using namespace nm;

void NmQt::activateProfile(
    const NetworkManager::Connection::Ptr& conn, const NetworkManager::WirelessDevice::Ptr& device, QJSValue callback) {
    const QString ssid = QString::fromUtf8(ssidOf(conn));
    if (!ssid.isEmpty()) {
        m_connectingSsid = ssid;
        emit connectingSsidChanged();
    }

    QDBusPendingReply<QDBusObjectPath> reply =
        NetworkManager::activateConnection(conn->path(), device->uni(), QString());
    auto* watcher = new QDBusPendingCallWatcher(reply, this);
    connect(watcher, &QDBusPendingCallWatcher::finished, this, [this, ssid, callback](QDBusPendingCallWatcher* w) {
        w->deleteLater();
        QDBusPendingReply<QDBusObjectPath> r = *w;
        if (!ssid.isEmpty()) {
            m_connectingSsid.clear();
            emit connectingSsidChanged();
        }
        if (r.isError()) {
            qCWarning(lcNmQt) << "activateConnection failed:" << r.error().message();
            invokeCallback(callback, false, {}, r.error().message(), -1);
        } else {
            invokeCallback(callback, true, QStringLiteral("Connection activated"));
        }
    });
}

void NmQt::connectToNetworkByUuid(const QString& uuid, QJSValue callback) {
    if (uuid.isEmpty()) {
        invokeCallback(callback, false, {}, QStringLiteral("No connection UUID specified"), -1);
        return;
    }

    const NetworkManager::Connection::Ptr target = findConnectionByUuid(uuid);

    if (!target || !target->settings()) {
        invokeCallback(callback, false, {}, QStringLiteral("No connection found for UUID"), -1);
        return;
    }

    const NetworkManager::WirelessDevice::Ptr wifiDev = findWirelessDevice();
    if (!wifiDev) {
        qCWarning(lcNmQt) << "connectToNetworkByUuid: no wireless device found";
        invokeCallback(callback, false, {}, QStringLiteral("No wireless device"), -1);
        return;
    }

    activateProfile(target, wifiDev, callback);
}

void NmQt::forgetNetwork(const QString& ssid, QJSValue callback) {
    const auto matches = connectionsForSsid(ssid);

    if (matches.isEmpty()) {
        invokeCallback(callback, false, {}, QStringLiteral("No connection found for SSID"), -1);
        return;
    }

    auto remaining = QSharedPointer<int>(new int(matches.size()));
    auto failed = QSharedPointer<QString>(new QString);
    for (const auto& conn : matches) {
        QDBusPendingReply<> reply = conn->remove();
        auto* watcher = new QDBusPendingCallWatcher(reply, this);
        connect(watcher, &QDBusPendingCallWatcher::finished, this,
            [this, callback, remaining, failed](QDBusPendingCallWatcher* w) {
                if (w->isError() && failed->isEmpty())
                    *failed = w->error().message();
                w->deleteLater();
                if (--*remaining > 0)
                    return;
                refreshSavedConnections();
                if (failed->isEmpty())
                    invokeCallback(callback, true, QStringLiteral("Deleted"));
                else
                    invokeCallback(callback, false, {}, *failed, -1);
            });
    }
}

void NmQt::forgetNetworkByUuid(const QString& uuid, QJSValue callback) {
    if (uuid.isEmpty()) {
        invokeCallback(callback, false, {}, QStringLiteral("No connection UUID specified"), -1);
        return;
    }

    const NetworkManager::Connection::Ptr target = findConnectionByUuid(uuid);

    if (!target) {
        invokeCallback(callback, false, {}, QStringLiteral("No connection found for UUID"), -1);
        return;
    }

    QDBusPendingReply<> reply = target->remove();
    auto* watcher = new QDBusPendingCallWatcher(reply, this);
    connect(watcher, &QDBusPendingCallWatcher::finished, this, [this, callback](QDBusPendingCallWatcher* w) {
        w->deleteLater();
        if (w->isError()) {
            refreshSavedConnections();
            invokeCallback(callback, false, {}, w->error().message(), -1);
            return;
        }
        refreshSavedConnections();
        invokeCallback(callback, true, QStringLiteral("Deleted"));
    });
}

void NmQt::loadSavedConnections(QJSValue callback) {
    refreshSavedConnections();
    if (callback.isCallable()) {
        auto arr = qjsEngine(this)->toScriptValue(m_savedConnectionProfiles);
        callback.call({ arr });
    }
}

bool NmQt::hasSavedProfile(const QString& ssid) const {
    if (ssid.isEmpty())
        return false;

    if (!m_active.isEmpty() && m_active.value(QStringLiteral("ssid")).toString() == ssid)
        return true;

    const auto ssidLower = ssid.toLower().trimmed();
    for (const auto& saved : m_savedConnectionSsids) {
        if (saved.toLower().trimmed() == ssidLower)
            return true;
    }

    for (const auto& conn : m_savedConnections) {
        if (conn.toLower().trimmed() == ssidLower)
            return true;
    }

    return false;
}

void NmQt::getIpv4Config(const QString& connectionId, QJSValue callback) {
    if (!callback.isCallable())
        return;

    auto* engine = qjsEngine(this);
    if (!engine)
        return;

    const auto conn = findConnectionByName(connectionId);
    if (!conn) {
        callback.call({ QJSValue() });
        return;
    }

    auto cfg = engine->newObject();
    cfg.setProperty(QStringLiteral("method"), QStringLiteral("auto"));
    cfg.setProperty(QStringLiteral("address"), QString());
    cfg.setProperty(QStringLiteral("gateway"), QString());
    cfg.setProperty(QStringLiteral("dns"), QString());
    cfg.setProperty(QStringLiteral("ignoreAutoDns"), false);
    cfg.setProperty(QStringLiteral("autoconnect"), conn->settings()->autoconnect());

    const auto ipv4 = conn->settings()
                          ->setting(NetworkManager::Setting::SettingType::Ipv4)
                          .dynamicCast<NetworkManager::Ipv4Setting>();
    if (!ipv4) {
        callback.call({ cfg });
        return;
    }

    if (ipv4->method() == NetworkManager::Ipv4Setting::Manual) {
        cfg.setProperty(QStringLiteral("method"), QStringLiteral("manual"));
    } else if (ipv4->method() == NetworkManager::Ipv4Setting::Automatic && ipv4->ignoreAutoDns()) {
        cfg.setProperty(QStringLiteral("method"), QStringLiteral("auto-dns"));
    }

    const auto addrs = ipv4->addresses();
    if (!addrs.isEmpty()) {
        QString addr = addrs.first().ip().toString();
        if (addrs.first().prefixLength() > 0)
            addr += QStringLiteral("/") + QString::number(addrs.first().prefixLength());
        cfg.setProperty(QStringLiteral("address"), addr);
    }
    if (!ipv4->gateway().isEmpty())
        cfg.setProperty(QStringLiteral("gateway"), ipv4->gateway());

    QStringList dns;
    for (const auto& d : ipv4->dns())
        dns << d.toString();
    cfg.setProperty(QStringLiteral("dns"), dns.join(QStringLiteral(", ")));
    cfg.setProperty(QStringLiteral("ignoreAutoDns"), ipv4->ignoreAutoDns());

    callback.call({ cfg });
}

void NmQt::setIpv4Config(const QString& connectionId, const QVariantMap& config, QJSValue callback) {
    const auto conn = findConnectionByName(connectionId);
    if (!conn) {
        invokeCallback(callback, false, {}, QStringLiteral("Connection not found"), -1);
        return;
    }
    auto settings = conn->settings();
    if (!settings) {
        invokeCallback(callback, false, {}, QStringLiteral("No connection settings"), -1);
        return;
    }

    const QString method = config.value(QStringLiteral("method")).toString();
    const QString addressStr = config.value(QStringLiteral("address")).toString().trimmed();
    const QString gatewayStr = config.value(QStringLiteral("gateway")).toString().trimmed();
    const QString dnsStr = config.value(QStringLiteral("dns")).toString().trimmed();

    auto ipv4 =
        settings->setting(NetworkManager::Setting::SettingType::Ipv4).dynamicCast<NetworkManager::Ipv4Setting>();
    if (!ipv4) {
        invokeCallback(callback, false, {}, QStringLiteral("No IPv4 setting"), -1);
        return;
    }

    if (method == QLatin1String("manual")) {
        ipv4->setMethod(NetworkManager::Ipv4Setting::Manual);

        QString ip = addressStr;
        int prefix = 24;
        const int slash = addressStr.indexOf(QLatin1Char('/'));
        if (slash >= 0) {
            ip = addressStr.left(slash);
            bool ok = false;
            const int p = addressStr.mid(slash + 1).toInt(&ok);
            if (ok)
                prefix = p;
        }

        NetworkManager::IpAddress addr;
        addr.setIp(QHostAddress(ip));
        addr.setPrefixLength(prefix);
        if (!gatewayStr.isEmpty())
            addr.setGateway(QHostAddress(gatewayStr));
        ipv4->setAddresses({ addr });
        ipv4->setGateway(gatewayStr);
    } else {
        ipv4->setMethod(NetworkManager::Ipv4Setting::Automatic);
        ipv4->setAddresses({});
        ipv4->setGateway(QString());
    }

    const bool customDns = method == QLatin1String("manual") || method == QLatin1String("auto-dns");
    QList<QHostAddress> dnsList;
    if (customDns && !dnsStr.isEmpty()) {
        const auto parts = dnsStr.split(QLatin1Char(','), Qt::SkipEmptyParts);
        for (const auto& part : parts) {
            const QHostAddress a(part.trimmed());
            if (!a.isNull())
                dnsList << a;
        }
    }
    ipv4->setDns(dnsList);
    ipv4->setIgnoreAutoDns(customDns);

    QDBusPendingReply<> reply = conn->update(settings->toMap());
    auto* watcher = new QDBusPendingCallWatcher(reply, this);
    connect(watcher, &QDBusPendingCallWatcher::finished, this, [this, callback](QDBusPendingCallWatcher* w) {
        w->deleteLater();
        QDBusPendingReply<> r = *w;
        if (r.isError()) {
            invokeCallback(callback, false, {}, r.error().message(), -1);
            return;
        }
        invokeCallback(callback, true, QStringLiteral("IPv4 updated"));
    });
}

void NmQt::setAutoconnect(const QString& connectionId, bool enabled, QJSValue callback) {
    const auto conn = findConnectionByName(connectionId);
    if (!conn) {
        invokeCallback(callback, false, {}, QStringLiteral("Connection not found"), -1);
        return;
    }

    auto settings = conn->settings();
    settings->setAutoconnect(enabled);

    QDBusPendingReply<> reply = conn->update(settings->toMap());
    auto* watcher = new QDBusPendingCallWatcher(reply, this);
    connect(watcher, &QDBusPendingCallWatcher::finished, this, [this, callback](QDBusPendingCallWatcher* w) {
        w->deleteLater();
        QDBusPendingReply<> r = *w;
        if (r.isError()) {
            invokeCallback(callback, false, {}, r.error().message(), -1);
            return;
        }
        invokeCallback(callback, true, QStringLiteral("Autoconnect updated"));
    });
}

void NmQt::addHiddenNetwork(
    const QString& ssid, const QString& password, const QString& security, bool hidden, QJSValue callback) {
    if (ssid.isEmpty()) {
        invokeCallback(callback, false, {}, QStringLiteral("No SSID specified"), -1);
        return;
    }

    const NetworkManager::WirelessDevice::Ptr wifiDev = findWirelessDevice();
    if (!wifiDev) {
        invokeCallback(callback, false, {}, QStringLiteral("No wireless device"), -1);
        return;
    }

    const auto existing = findConnectionByName(ssid);
    if (existing) {
        m_connectingSsid = ssid;
        emit connectingSsidChanged();
        QDBusPendingReply<QDBusObjectPath> reply =
            NetworkManager::activateConnection(existing->path(), wifiDev->uni(), QString());
        auto* watcher = new QDBusPendingCallWatcher(reply, this);
        connect(watcher, &QDBusPendingCallWatcher::finished, this, [this, ssid, callback](QDBusPendingCallWatcher* w) {
            w->deleteLater();
            QDBusPendingReply<QDBusObjectPath> r = *w;
            if (r.isError()) {
                m_connectingSsid.clear();
                emit connectingSsidChanged();
                invokeCallback(callback, false, {}, r.error().message(), -1);
            } else {
                m_connectingSsid.clear();
                emit connectingSsidChanged();
                invokeCallback(callback, true, QStringLiteral("Connection activated"));
            }
        });
        return;
    }

    const bool secure = !security.isEmpty() && security != QLatin1String("none") && !password.isEmpty();

    NetworkManager::ConnectionSettings settings(NetworkManager::ConnectionSettings::Wireless);
    settings.setId(ssid);
    settings.setUuid(NetworkManager::ConnectionSettings::createNewUuid());

    auto wirelessSetting =
        settings.setting(NetworkManager::Setting::SettingType::Wireless).dynamicCast<NetworkManager::WirelessSetting>();
    if (!wirelessSetting) {
        invokeCallback(callback, false, {}, QStringLiteral("Could not create wireless settings"), -1);
        return;
    }

    wirelessSetting->setSsid(ssid.toUtf8());
    wirelessSetting->setMode(NetworkManager::WirelessSetting::Infrastructure);
    if (hidden)
        wirelessSetting->setHidden(true);
    wirelessSetting->setInitialized(true);

    if (secure) {
        auto securitySetting = settings.setting(NetworkManager::Setting::SettingType::WirelessSecurity)
                                   .dynamicCast<NetworkManager::WirelessSecuritySetting>();
        if (!securitySetting) {
            invokeCallback(callback, false, {}, QStringLiteral("Could not create security settings"), -1);
            return;
        }
        securitySetting->setKeyMgmt(NetworkManager::WirelessSecuritySetting::WpaPsk);
        securitySetting->setPsk(password);
        securitySetting->setInitialized(true);
        wirelessSetting->setSecurity(securitySetting->name());
    }

    QDBusPendingReply<QDBusObjectPath, QDBusObjectPath> reply =
        NetworkManager::addAndActivateConnection(settings.toMap(), wifiDev->uni(), QString());
    m_connectingSsid = ssid;
    emit connectingSsidChanged();

    auto* watcher = new QDBusPendingCallWatcher(reply, this);
    connect(watcher, &QDBusPendingCallWatcher::finished, this, [this, ssid, callback](QDBusPendingCallWatcher* w) {
        w->deleteLater();
        QDBusPendingReply<QDBusObjectPath, QDBusObjectPath> r = *w;
        if (r.isError()) {
            m_connectingSsid.clear();
            emit connectingSsidChanged();
            invokeCallback(callback, false, {}, r.error().message(), -1);
        } else {
            m_connectingSsid.clear();
            emit connectingSsidChanged();
            refreshSavedConnections();
            invokeCallback(callback, true, QStringLiteral("Hidden network added"));
        }
    });
}

void NmQt::refreshSavedConnections() {
    QStringList connNames;
    QStringList ssids;
    QVariantList profiles;

    QSet<QString> activeUuids;
    for (const auto& path : NetworkManager::activeConnectionsPaths()) {
        const auto ac = NetworkManager::findActiveConnection(path);
        if (ac)
            activeUuids.insert(ac->uuid());
    }

    for (const auto& conn : connectionsWithSettings()) {
        connNames.append(conn->name());

        const QString ssid = QString::fromUtf8(ssidOf(conn));
        if (ssid.isEmpty())
            continue;

        ssids.append(ssid);

        QString keyMgmt;
        const auto sec = conn->settings()->setting(NetworkManager::Setting::SettingType::WirelessSecurity);
        if (sec) {
            const auto* secSetting = static_cast<NetworkManager::WirelessSecuritySetting*>(sec.data());
            keyMgmt = keyMgmtToString(secSetting->keyMgmt());
        }
        if (keyMgmt.isEmpty())
            keyMgmt = QStringLiteral("none");

        QVariantMap profile;
        profile[QStringLiteral("ssid")] = ssid;
        profile[QStringLiteral("id")] = conn->name();
        profile[QStringLiteral("uuid")] = conn->uuid();
        profile[QStringLiteral("path")] = conn->path();
        profile[QStringLiteral("security")] = keyMgmt;
        profile[QStringLiteral("active")] = activeUuids.contains(conn->uuid());
        profiles.append(profile);
    }

    if (m_savedConnections != connNames) {
        m_savedConnections = connNames;
        emit savedConnectionsChanged();
    }

    if (m_savedConnectionSsids != ssids) {
        m_savedConnectionSsids = ssids;
        emit savedConnectionSsidsChanged();
    }

    if (m_savedConnectionProfiles != profiles) {
        m_savedConnectionProfiles = profiles;
        emit savedConnectionProfilesChanged();
    }
}

} // namespace caelestia::services
