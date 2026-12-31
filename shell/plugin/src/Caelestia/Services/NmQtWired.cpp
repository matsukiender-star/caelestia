// SPDX-License-Identifier: GPL-3.0-only
#include <NetworkManagerQt/ActiveConnection>
#include <NetworkManagerQt/Connection>
#include <NetworkManagerQt/ConnectionSettings>
#include <NetworkManagerQt/Device>
#include <NetworkManagerQt/Manager>
#include <NetworkManagerQt/Settings>
#include <NetworkManagerQt/WiredDevice>
#include <QDBusPendingCallWatcher>
#include <QDBusPendingReply>
#include <QFile>

#include "NmQt.hpp"
#include "nmqtlookup.hpp"

namespace caelestia::services {

using namespace nm;

void NmQt::connectEthernet(const QString& connectionName, const QString& interfaceName, QJSValue callback) {
    if (!connectionName.isEmpty()) {
        const auto connPaths = NetworkManager::listConnections();
        for (const auto& conn : connPaths) {
            if (conn && conn->name() == connectionName) {
                QDBusPendingReply<QDBusObjectPath> reply =
                    NetworkManager::activateConnection(conn->path(), interfaceName, QString());
                auto* watcher = new QDBusPendingCallWatcher(reply, this);
                connect(
                    watcher, &QDBusPendingCallWatcher::finished, this, [this, callback](QDBusPendingCallWatcher* w) {
                        w->deleteLater();
                        QDBusPendingReply<QDBusObjectPath> r = *w;
                        invokeCallback(callback, !r.isError(), r.isError() ? QString() : QStringLiteral("Connected"),
                            r.isError() ? r.error().message() : QString());
                        refreshEthernetDevices();
                    });
                return;
            }
        }
    }

    if (!interfaceName.isEmpty()) {
        auto dev = NetworkManager::findNetworkInterface(interfaceName);
        if (!dev)
            dev = NetworkManager::findDeviceByIpFace(interfaceName);
        if (dev) {
            const auto availableConnections = dev->availableConnections();
            if (!availableConnections.isEmpty()) {
                const auto connection = availableConnections.front();
                QDBusPendingReply<QDBusObjectPath> reply =
                    NetworkManager::activateConnection(connection->path(), dev->uni(), QString());
                auto* watcher = new QDBusPendingCallWatcher(reply, this);
                connect(
                    watcher, &QDBusPendingCallWatcher::finished, this, [this, callback](QDBusPendingCallWatcher* w) {
                        w->deleteLater();
                        QDBusPendingReply<QDBusObjectPath> r = *w;
                        invokeCallback(callback, !r.isError(), r.isError() ? QString() : QStringLiteral("Connected"),
                            r.isError() ? r.error().message() : QString());
                        refreshEthernetDevices();
                    });
                return;
            }
        }
    }

    invokeCallback(callback, false, {}, QStringLiteral("No connection name or interface specified"), -1);
}

void NmQt::disconnectEthernet(const QString& connectionName, QJSValue callback) {
    if (connectionName.isEmpty()) {
        invokeCallback(callback, false, {}, QStringLiteral("No connection name specified"), -1);
        return;
    }

    const auto activeConns = NetworkManager::activeConnectionsPaths();
    for (const auto& path : activeConns) {
        NetworkManager::ActiveConnection::Ptr ac = NetworkManager::findActiveConnection(path);
        if (!ac)
            continue;
        if (ac->id() == connectionName || ac->uuid() == connectionName) {
            NetworkManager::deactivateConnection(path);
            invokeCallback(callback, true, QStringLiteral("Disconnected"));
            refreshEthernetDevices();
            return;
        }
    }

    invokeCallback(callback, false, {}, QStringLiteral("Connection not active"), -1);
}

void NmQt::getEthernetDeviceDetails(const QString& interfaceName, QJSValue callback) {
    refreshEthernetDeviceDetails(interfaceName);
    if (callback.isCallable()) {
        auto engine = qjsEngine(this);
        auto obj = engine->toScriptValue(m_ethernetDeviceDetails);
        callback.call({ obj });
    }
}

QString NmQt::ethernetSpeed(const QString& interfaceName) const {
    if (interfaceName.isEmpty())
        return {};
    QFile f(QStringLiteral("/sys/class/net/%1/speed").arg(interfaceName));
    if (!f.open(QIODevice::ReadOnly))
        return {};
    bool ok = false;
    const int speed = QString::fromLatin1(f.readAll()).trimmed().toInt(&ok);
    if (!ok || speed <= 0)
        return {};
    return QStringLiteral("%1 Mb/s").arg(speed);
}

QString NmQt::ethernetDataUsage(const QString& interfaceName) const {
    if (interfaceName.isEmpty())
        return {};
    quint64 total = 0;
    const char* names[] = { "rx_bytes", "tx_bytes" };
    for (const char* name : names) {
        QFile f(QStringLiteral("/sys/class/net/%1/statistics/%2").arg(interfaceName, name));
        if (f.open(QIODevice::ReadOnly))
            total += QString::fromLatin1(f.readAll()).trimmed().toULongLong();
    }
    if (total == 0)
        return {};
    const QStringList units = { QStringLiteral("B"), QStringLiteral("KB"), QStringLiteral("MB"), QStringLiteral("GB"),
        QStringLiteral("TB") };
    double value = static_cast<double>(total);
    int i = 0;
    while (value >= 1024.0 && i < units.size() - 1) {
        value /= 1024.0;
        ++i;
    }
    return QString::number(value, 'f', (value < 10.0 && i > 0) ? 1 : 0) + QLatin1Char(' ') + units.at(i);
}

void NmQt::onEthernetDeviceStateChanged() {
    QMetaObject::invokeMethod(
        this,
        [this] {
            refreshEthernetDevices();
            emit isConnectedChanged();
        },
        Qt::QueuedConnection);
}

void NmQt::refreshEthernetDevices() {
    QVariantList devices;
    QVariantMap activeEth;

    for (const auto& dev : NetworkManager::networkInterfaces()) {
        if (!dev)
            continue;

        if (dev->type() != NetworkManager::Device::Ethernet)
            continue;

        if (!isPhysicalInterface(dev->interfaceName()))
            continue;

        connect(dev.data(), &NetworkManager::Device::stateChanged, this, &NmQt::onEthernetDeviceStateChanged,
            Qt::UniqueConnection);

        QVariantMap info;
        info[QStringLiteral("interface")] = dev->interfaceName();
        info[QStringLiteral("type")] = QStringLiteral("ethernet");
        info[QStringLiteral("state")] = static_cast<int>(dev->state());
        info[QStringLiteral("connected")] = (dev->state() == NetworkManager::Device::State::Activated);

        if (dev->state() == NetworkManager::Device::State::Activated) {
            const auto activeConns = NetworkManager::activeConnectionsPaths();
            for (const auto& path : activeConns) {
                auto ac = NetworkManager::findActiveConnection(path);
                if (ac && ac->devices().contains(dev->uni())) {
                    info[QStringLiteral("connection")] = ac->id();
                    break;
                }
            }
        }

        devices.append(info);

        if (info[QStringLiteral("connected")].toBool() && activeEth.isEmpty()) {
            activeEth = info;
        }
    }

    bool ethChanged = (m_ethernetDevices != devices);
    bool activeEthChanged = (m_activeEthernet != activeEth);

    if (ethChanged) {
        m_ethernetDevices = devices;
        emit ethernetDevicesChanged();
    }
    if (activeEthChanged) {
        m_activeEthernet = activeEth;
        emit activeEthernetChanged();
    }
}

void NmQt::refreshEthernetDeviceDetails(const QString& interfaceName) {
    NetworkManager::Device::Ptr ethDev;
    if (!interfaceName.isEmpty()) {
        ethDev = NetworkManager::findNetworkInterface(interfaceName);
        if (!ethDev)
            ethDev = NetworkManager::findDeviceByIpFace(interfaceName);
    } else {
        for (const auto& dev : NetworkManager::networkInterfaces()) {
            if (dev && dev->type() == NetworkManager::Device::Ethernet &&
                dev->state() == NetworkManager::Device::State::Activated) {
                ethDev = dev;
                break;
            }
        }
    }

    if (!ethDev) {
        m_ethernetDeviceDetails = {};
        emit ethernetDeviceDetailsChanged();
        return;
    }

    QVariantMap details;
    details[QStringLiteral("ipAddress")] = {};
    details[QStringLiteral("gateway")] = {};
    details[QStringLiteral("dns")] = QVariantList();
    details[QStringLiteral("subnet")] = {};
    const auto wiredDev = ethDev.dynamicCast<NetworkManager::WiredDevice>();
    details[QStringLiteral("macAddress")] = wiredDev ? wiredDev->hardwareAddress() : QString();

    const auto activeConns = NetworkManager::activeConnectionsPaths();
    for (const auto& path : activeConns) {
        auto ac = NetworkManager::findActiveConnection(path);
        if (!ac || !ac->devices().contains(ethDev->uni()))
            continue;

        auto ipv4Config = ac->ipV4Config();
        if (ipv4Config.isValid()) {
            if (!ipv4Config.addresses().isEmpty()) {
                const auto addr = ipv4Config.addresses().first();
                details[QStringLiteral("ipAddress")] = addr.ip().toString();
                details[QStringLiteral("subnet")] = addr.netmask().toString();
            }
            if (!ipv4Config.gateway().isEmpty())
                details[QStringLiteral("gateway")] = ipv4Config.gateway();

            QVariantList dnsList;
            for (const auto& ns : ipv4Config.nameservers())
                dnsList.append(ns.toString());
            details[QStringLiteral("dns")] = dnsList;
        }
        break;
    }

    if (m_ethernetDeviceDetails != details) {
        m_ethernetDeviceDetails = details;
        emit ethernetDeviceDetailsChanged();
    }
}

} // namespace caelestia::services
