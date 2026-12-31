// SPDX-License-Identifier: GPL-3.0-only
#include "NmQt.hpp"

#include <NetworkManagerQt/AccessPoint>
#include <NetworkManagerQt/ActiveConnection>
#include <NetworkManagerQt/Connection>
#include <NetworkManagerQt/ConnectionSettings>
#include <NetworkManagerQt/Device>
#include <NetworkManagerQt/Manager>
#include <NetworkManagerQt/Settings>
#include <NetworkManagerQt/Utils>
#include <NetworkManagerQt/WiredDevice>
#include <NetworkManagerQt/WirelessDevice>
#include <NetworkManagerQt/WirelessNetwork>
#include <NetworkManagerQt/WirelessSecuritySetting>
#include <NetworkManagerQt/WirelessSetting>
#include <QDBusConnection>
#include <QDBusPendingCallWatcher>
#include <QDBusPendingReply>
#include <QHash>
#include <QHostAddress>
#include <QJSEngine>
#include <QList>
#include <QLoggingCategory>
#include <QSet>
#include <QSharedPointer>
#include <algorithm>

#include "HotspotController.hpp"
#include "nmqtlookup.hpp"

Q_LOGGING_CATEGORY(lcNmQt, "caelestia.services.nmqt", QtInfoMsg)

namespace caelestia::services {

using namespace nm;

namespace {

constexpr int kScanWatchdogMs = 15000;

NetworkManager::WirelessSecuritySetting::KeyMgmt personalKeyMgmtFor(const NetworkManager::AccessPoint::Ptr& ap) {
    using KeyMgmt = NetworkManager::WirelessSecuritySetting::KeyMgmt;
    if (!ap)
        return KeyMgmt::WpaPsk;

    const auto rsn = ap->rsnFlags();
    const auto wpa = ap->wpaFlags();
    const bool psk =
        rsn.testFlag(NetworkManager::AccessPoint::KeyMgmtPsk) || wpa.testFlag(NetworkManager::AccessPoint::KeyMgmtPsk);
    const bool sae = rsn.testFlag(NetworkManager::AccessPoint::KeyMgmtSAE);

    if (psk)
        return KeyMgmt::WpaPsk;
    if (sae)
        return KeyMgmt::SAE;
    return KeyMgmt::WpaNone;
}

QString securityLabelForAccessPoint(const NetworkManager::AccessPoint::Ptr& ap) {
    const auto wpaFlags = ap->wpaFlags();
    const auto rsnFlags = ap->rsnFlags();
    if (wpaFlags || rsnFlags) {
        if (rsnFlags.testFlag(NetworkManager::AccessPoint::KeyMgmtSAE) &&
            rsnFlags.testFlag(NetworkManager::AccessPoint::KeyMgmtPsk))
            return QStringLiteral("WPA2/WPA3");
        if (rsnFlags.testFlag(NetworkManager::AccessPoint::KeyMgmtSAE))
            return QStringLiteral("WPA3");
        if (rsnFlags)
            return QStringLiteral("WPA2");
        if (wpaFlags)
            return QStringLiteral("WPA");
        return QStringLiteral("encrypted");
    }
    if (ap->capabilities().testFlag(NetworkManager::AccessPoint::Privacy))
        return QStringLiteral("WEP");
    return {};
}

bool shouldReplaceAccessPoint(const QVariant& existingEntry, bool isActive, int strength) {
    const auto existing = existingEntry.toMap();
    if (existing.value(QStringLiteral("active")).toBool())
        return false;
    return isActive || strength > existing.value(QStringLiteral("strength")).toInt();
}

bool networkEntryBefore(const QVariant& a, const QVariant& b) {
    const auto ma = a.toMap();
    const auto mb = b.toMap();
    const bool aActive = ma.value(QStringLiteral("active")).toBool();
    const bool bActive = mb.value(QStringLiteral("active")).toBool();
    if (aActive != bActive)
        return aActive;
    return ma.value(QStringLiteral("strength")).toInt() > mb.value(QStringLiteral("strength")).toInt();
}

} // namespace

NmQt::NmQt(QObject* parent)
    : QObject(parent)
    , m_hotspot(new HotspotController(this)) {

    connect(m_hotspot, &HotspotController::profileAdded, this, &NmQt::refreshSavedConnections);
    connect(m_hotspot, &HotspotController::stateChanged, this, [this] {
        emit isConnectedChanged();
        emit activeChanged();
    });

    m_scanWatchdog = new QTimer(this);
    m_scanWatchdog->setSingleShot(true);
    connect(m_scanWatchdog, &QTimer::timeout, this, [this] {
        if (!m_scanning)
            return;
        qCWarning(lcNmQt) << "rescanWifi: scan timed out, clearing stuck scanning state";
        m_scanning = false;
        emit scanningChanged();
    });

    auto* notifier = NetworkManager::notifier();
    if (!notifier) {
        qCWarning(lcNmQt) << "NetworkManager notifier unavailable — is NetworkManager running?";
        return;
    }

    connect(notifier, &NetworkManager::Notifier::wirelessEnabledChanged, this, &NmQt::onWirelessEnabledChanged);
    connect(notifier, &NetworkManager::Notifier::wirelessHardwareEnabledChanged, this,
        &NmQt::onWirelessHardwareEnabledChanged);

    connect(notifier, &NetworkManager::Notifier::deviceAdded, this, &NmQt::onNetworkDevicesChanged);
    connect(notifier, &NetworkManager::Notifier::deviceRemoved, this, &NmQt::onNetworkDevicesChanged);

    connect(notifier, &NetworkManager::Notifier::activeConnectionsChanged, this, &NmQt::onActiveConnectionsChanged);

    connect(notifier, &NetworkManager::Notifier::serviceAppeared, this, &NmQt::onNetworkManagerReady);
    connect(notifier, &NetworkManager::Notifier::isStartingUpChanged, this, &NmQt::onNetworkManagerReady);

    if (auto* settingsNotifier = NetworkManager::settingsNotifier()) {
        connect(
            settingsNotifier, &NetworkManager::SettingsNotifier::connectionAdded, this, &NmQt::onConnectionsChanged);
        connect(
            settingsNotifier, &NetworkManager::SettingsNotifier::connectionRemoved, this, &NmQt::onConnectionsChanged);
    }

    m_wifiEnabled = NetworkManager::isWirelessEnabled();
    refreshDevices();
    refreshSavedConnections();
    refreshVpnConnections();
    refreshWirelessDeviceDetails();
    refreshEthernetDeviceDetails();

    m_initialised = true;

    qCInfo(lcNmQt) << "NmQt initialised (NetworkManagerQt D-Bus backend)";
}

NmQt::~NmQt() = default;

bool NmQt::isConnected() const {
    return NetworkManager::status() == NetworkManager::Status::Connected ||
           NetworkManager::status() == NetworkManager::Status::ConnectedLinkLocal ||
           NetworkManager::status() == NetworkManager::Status::ConnectedSiteOnly;
}

bool NmQt::wifiEnabled() const {
    return m_wifiEnabled;
}

bool NmQt::scanning() const {
    return m_scanning;
}

QString NmQt::connectingSsid() const {
    return m_connectingSsid;
}

QVariantList NmQt::networks() const {
    return m_networks;
}

QVariantMap NmQt::active() const {
    return m_active;
}

QStringList NmQt::savedConnections() const {
    return m_savedConnections;
}

QStringList NmQt::savedConnectionSsids() const {
    return m_savedConnectionSsids;
}

HotspotController* NmQt::hotspot() const {
    return m_hotspot;
}

QVariantList NmQt::savedConnectionProfiles() const {
    return m_savedConnectionProfiles;
}

QVariantMap NmQt::activeEthernet() const {
    return m_activeEthernet;
}

QVariantList NmQt::ethernetDevices() const {
    return m_ethernetDevices;
}

QVariantList NmQt::vpnConnections() const {
    return m_vpnConnections;
}

QVariantMap NmQt::activeVpn() const {
    return m_activeVpn;
}

QString NmQt::vpnPendingConnection() const {
    return m_vpnPendingConnection;
}

QVariantMap NmQt::wirelessDeviceDetails() const {
    return m_wirelessDeviceDetails;
}

QVariantMap NmQt::ethernetDeviceDetails() const {
    return m_ethernetDeviceDetails;
}

void NmQt::getNetworks(QJSValue callback) {
    refreshNetworks();
    if (callback.isCallable()) {
        auto arr = qjsEngine(this)->toScriptValue(m_networks);
        callback.call({ arr });
    }
}

void NmQt::connectToNetwork(const QString& ssid, const QString& password, const QString& bssid, QJSValue callback) {
    const NetworkManager::WirelessDevice::Ptr wifiDev = findWirelessDevice();
    if (!wifiDev) {
        qCWarning(lcNmQt) << "connectToNetwork: no wireless device found";
        invokeCallback(callback, false, {}, QStringLiteral("No wireless device"), -1);
        return;
    }

    NetworkManager::AccessPoint::Ptr targetAp;
    for (const auto& apPath : wifiDev->accessPoints()) {
        const auto ap = wifiDev->findAccessPoint(apPath);
        if (!ap || ap->ssid() != ssid)
            continue;
        if (!bssid.isEmpty()) {
            if (ap->hardwareAddress().compare(bssid, Qt::CaseInsensitive) == 0) {
                targetAp = ap;
                break;
            }
            continue;
        }
        if (!targetAp || ap->signalStrength() > targetAp->signalStrength())
            targetAp = ap;
    }

    const bool apIsOpen = targetAp && !targetAp->wpaFlags() && !targetAp->rsnFlags() &&
                          !targetAp->capabilities().testFlag(NetworkManager::AccessPoint::Privacy);

    const NetworkManager::Connection::Ptr existingConn = connectionsForSsid(ssid).value(0);

    if (existingConn && password.isEmpty()) {
        activateProfile(existingConn, wifiDev, callback);
        return;
    }

    if (existingConn && !password.isEmpty()) {
        // Update the saved profile's PSK in place instead of duplicating it.
        const auto securitySetting = existingConn->settings()
                                         ->setting(NetworkManager::Setting::SettingType::WirelessSecurity)
                                         .dynamicCast<NetworkManager::WirelessSecuritySetting>();
        if (securitySetting) {
            securitySetting->setPsk(password);
            existingConn->update(existingConn->settings()->toMap());
            activateProfile(existingConn, wifiDev, callback);
            return;
        }
        // else: profile has no security section — fall through and create a fresh one.
    }

    if (password.isEmpty() && !apIsOpen) {
        qCInfo(lcNmQt) << "connectToNetwork:" << ssid << "needs password";
        m_connectingSsid.clear();
        emit connectingSsidChanged();
        invokeCallback(callback, false, {}, QStringLiteral("Secrets were required, but not provided"), -1, true);
        return;
    }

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
    wirelessSetting->setInitialized(true);

    QString specificObject;
    if (!bssid.isEmpty())
        wirelessSetting->setBssid(NetworkManager::macAddressFromString(bssid));
    if (targetAp)
        specificObject = targetAp->uni();

    if (!password.isEmpty()) {
        auto securitySetting = settings.setting(NetworkManager::Setting::SettingType::WirelessSecurity)
                                   .dynamicCast<NetworkManager::WirelessSecuritySetting>();
        if (!securitySetting) {
            invokeCallback(callback, false, {}, QStringLiteral("Could not create wireless security settings"), -1);
            return;
        }

        const auto keyMgmt = personalKeyMgmtFor(targetAp);
        if (keyMgmt == NetworkManager::WirelessSecuritySetting::WpaNone) {
            invokeCallback(
                callback, false, {}, QStringLiteral("The network's security is not supported (no PSK or SAE)"), -1);
            return;
        }
        securitySetting->setKeyMgmt(keyMgmt);
        securitySetting->setPsk(password);
        securitySetting->setInitialized(true);
        wirelessSetting->setSecurity(securitySetting->name());
    }
    // else: open network (apIsOpen) — no wireless-security setting needed.

    QDBusPendingReply<QDBusObjectPath, QDBusObjectPath> reply =
        NetworkManager::addAndActivateConnection(settings.toMap(), wifiDev->uni(), specificObject);
    m_connectingSsid = ssid;
    emit connectingSsidChanged();

    auto* watcher = new QDBusPendingCallWatcher(reply, this);
    connect(watcher, &QDBusPendingCallWatcher::finished, this, [this, ssid, callback](QDBusPendingCallWatcher* w) {
        w->deleteLater();
        QDBusPendingReply<QDBusObjectPath, QDBusObjectPath> r = *w;
        if (r.isError()) {
            qCWarning(lcNmQt) << "addAndActivateConnection failed:" << r.error().message();
            m_connectingSsid.clear();
            emit connectingSsidChanged();
            const auto& errMsg = r.error().message();
            bool needsPw = errMsg.contains(QStringLiteral("Secrets")) || errMsg.contains(QStringLiteral("password")) ||
                           errMsg.contains(QStringLiteral("802-11-wireless-security"));
            invokeCallback(callback, false, {}, errMsg, -1, needsPw);
        } else {
            m_connectingSsid.clear();
            emit connectingSsidChanged();
            invokeCallback(callback, true, QStringLiteral("Connection created and activated"));
        }
    });
}

void NmQt::connectToNetworkWithPasswordCheck(
    const QString& ssid, bool isSecure, QJSValue callback, const QString& bssid) {
    if (!isSecure) {
        connectToNetwork(ssid, QString(), bssid, callback);
        return;
    }

    const bool hasSavedConn = !connectionsForSsid(ssid).isEmpty();

    if (hasSavedConn) {
        connectToNetwork(ssid, QString(), bssid, callback);
    } else {
        invokeCallback(callback, false, {}, QStringLiteral("Secrets were required, but not provided"), -1, true);
    }
}

void NmQt::disconnectFromNetwork() {
    const auto activeConns = NetworkManager::activeConnectionsPaths();
    for (const auto& path : activeConns) {
        NetworkManager::ActiveConnection::Ptr ac = NetworkManager::findActiveConnection(path);
        if (!ac)
            continue;

        bool isWireless = false;
        for (const auto& devicePath : ac->devices()) {
            const auto dev = NetworkManager::findNetworkInterface(devicePath);
            if (dev && dev->type() == NetworkManager::Device::Wifi) {
                isWireless = true;
                break;
            }
        }

        if (isWireless) {
            NetworkManager::deactivateConnection(path);
            return;
        }
    }

    if (const auto wifiDev = findWirelessDevice())
        wifiDev->disconnectInterface();
}

void NmQt::enableWifi(bool enabled, QJSValue callback) {
    NetworkManager::setWirelessEnabled(enabled);
    invokeCallback(callback, true, QStringLiteral("OK"));
}

void NmQt::toggleWifi(QJSValue callback) {
    enableWifi(!m_wifiEnabled, callback);
}

void NmQt::rescanWifi() {
    if (m_scanning) {
        qCInfo(lcNmQt) << "rescanWifi: already scanning, request queued";
        return;
    }

    NetworkManager::WirelessDevice::Ptr wifiDev;
    for (const auto& dev : NetworkManager::networkInterfaces()) {
        auto wd = dev.dynamicCast<NetworkManager::WirelessDevice>();
        if (wd) {
            wifiDev = wd;
            m_wirelessDeviceUni = dev->uni();
            break;
        }
    }

    if (!wifiDev) {
        qCWarning(lcNmQt) << "rescanWifi: no wireless device found";
        return;
    }

    m_scanning = true;
    emit scanningChanged();
    m_scanWatchdog->start(kScanWatchdogMs);

    connect(wifiDev.data(), &NetworkManager::WirelessDevice::lastScanChanged, this, &NmQt::onScanFinished,
        Qt::UniqueConnection);

    auto reply = wifiDev->requestScan();
    auto* watcher = new QDBusPendingCallWatcher(reply, this);
    connect(watcher, &QDBusPendingCallWatcher::finished, this, [this](QDBusPendingCallWatcher* w) {
        QDBusPendingReply<> result = *w;
        w->deleteLater();
        if (result.isError()) {
            qCWarning(lcNmQt) << "rescanWifi failed:" << result.error().message();
            m_scanning = false;
            emit scanningChanged();
        }
    });
}

void NmQt::getWirelessDeviceDetails(const QString& interfaceName, QJSValue callback) {
    refreshWirelessDeviceDetails(interfaceName);
    if (callback.isCallable()) {
        auto engine = qjsEngine(this);
        auto obj = engine->toScriptValue(m_wirelessDeviceDetails);
        callback.call({ obj });
    }
}

void NmQt::onWirelessEnabledChanged(bool enabled) {
    m_wifiEnabled = enabled;
    emit wifiEnabledChanged();
    m_hotspot->refresh();
}

void NmQt::onWirelessHardwareEnabledChanged(bool enabled) {
    if (!enabled) {
        m_wifiEnabled = false;
        emit wifiEnabledChanged();
    }
    m_hotspot->refresh();
}

void NmQt::onNetworkDevicesChanged() {
    refreshDevices();
    refreshNetworks();
    m_hotspot->refresh();
}

void NmQt::onActiveConnectionsChanged() {
    refreshNetworks();
    refreshDevices();
    refreshVpnConnections();
    refreshSavedConnections();
    m_hotspot->refresh();
    emit isConnectedChanged();
}

void NmQt::onConnectionsChanged() {
    refreshSavedConnections();
    refreshVpnConnections();
    m_hotspot->refresh();
}

void NmQt::onDeviceStateChanged(NetworkManager::Device::State newState, NetworkManager::Device::State oldState,
    NetworkManager::Device::StateChangeReason /*reason*/) {
    Q_UNUSED(oldState)
    const bool wasConnecting = (oldState == NetworkManager::Device::State::NeedAuth ||
                                oldState == NetworkManager::Device::State::ConfiguringHardware ||
                                oldState == NetworkManager::Device::State::ConfiguringIp);

    if (wasConnecting) {
        m_connectingSsid.clear();
        emit connectingSsidChanged();
    }

    switch (newState) {
    case NetworkManager::Device::State::Activated:
        refreshNetworks();
        refreshWirelessDeviceDetails();
        refreshEthernetDeviceDetails();
        break;
    case NetworkManager::Device::State::Failed:
        if (auto* dev = qobject_cast<NetworkManager::Device*>(sender())) {
            auto* wd = qobject_cast<NetworkManager::WirelessDevice*>(dev);
            if (wd) {
                emit connectionFailed(wd->activeAccessPoint() ? wd->activeAccessPoint()->ssid() : QString());
            }
        }
        break;
    default:
        break;
    }

    emit isConnectedChanged();
}

void NmQt::onScanFinished(const QDateTime& /*dateTime*/) {
    m_scanWatchdog->stop();
    m_scanning = false;
    emit scanningChanged();
    refreshNetworks();
}

void NmQt::onAccessPointAppeared(const QString& /*apPath*/) {
    refreshNetworks();
}

void NmQt::onAccessPointDisappeared(const QString& /*apPath*/) {
    refreshNetworks();
}

void NmQt::onActiveAccessPointStrengthChanged(int strength) {
    const auto* ap = m_strengthAp.data();
    if (!ap)
        return;

    const QString ssid = ap->ssid();
    if (ssid.isEmpty())
        return;

    bool networksUpdated = false;
    for (auto& networkEntry : m_networks) {
        auto network = networkEntry.toMap();
        if (network.value(QStringLiteral("ssid")).toString() != ssid)
            continue;
        if (network.value(QStringLiteral("strength")).toInt() != strength) {
            network[QStringLiteral("strength")] = strength;
            networkEntry = network;
            networksUpdated = true;
        }
        break;
    }

    bool activeUpdated = false;
    if (m_active.value(QStringLiteral("ssid")).toString() == ssid &&
        m_active.value(QStringLiteral("strength")).toInt() != strength) {
        m_active[QStringLiteral("strength")] = strength;
        activeUpdated = true;
    }

    if (networksUpdated)
        emit networksChanged();
    if (activeUpdated)
        emit activeChanged();
}

void NmQt::onNetworkManagerReady() {
    refreshDevices();
    refreshSavedConnections();
    refreshVpnConnections();
    refreshWirelessDeviceDetails();
    refreshEthernetDeviceDetails();
    emit isConnectedChanged();
}

void NmQt::refreshNetworks() {
    NetworkManager::WirelessDevice::Ptr wifiDev;
    for (const auto& dev : NetworkManager::networkInterfaces()) {
        auto wd = dev.dynamicCast<NetworkManager::WirelessDevice>();
        if (wd) {
            wifiDev = wd;
            m_wirelessDeviceUni = dev->uni();
            break;
        }
    }

    if (!wifiDev) {
        clearNetworks();
        return;
    }

    connect(
        wifiDev.data(), &NetworkManager::Device::stateChanged, this, &NmQt::onDeviceStateChanged, Qt::UniqueConnection);
    connect(wifiDev.data(), &NetworkManager::WirelessDevice::accessPointAppeared, this, &NmQt::onAccessPointAppeared,
        Qt::UniqueConnection);
    connect(wifiDev.data(), &NetworkManager::WirelessDevice::accessPointDisappeared, this,
        &NmQt::onAccessPointDisappeared, Qt::UniqueConnection);

    syncActiveAccessPointStrength(wifiDev);

    QVariantMap activeAp;
    const QVariantList newList = buildNetworkList(wifiDev, activeAp);

    if (m_networks != newList) {
        m_networks = newList;
        emit networksChanged();
    }

    if (m_active != activeAp) {
        m_active = activeAp;
        emit activeChanged();
    }

    if (!m_connectingSsid.isEmpty() && m_active.value(QStringLiteral("ssid")).toString() == m_connectingSsid) {
        m_connectingSsid.clear();
        emit connectingSsidChanged();
    }
}

void NmQt::clearNetworks() {
    if (m_strengthAp) {
        disconnect(m_strengthAp.data(), nullptr, this, nullptr);
        m_strengthAp = nullptr;
    }
    if (!m_networks.isEmpty()) {
        m_networks.clear();
        emit networksChanged();
    }
    if (!m_active.isEmpty()) {
        m_active.clear();
        emit activeChanged();
    }
}

void NmQt::syncActiveAccessPointStrength(const NetworkManager::WirelessDevice::Ptr& wifiDev) {
    const auto strengthAp = wifiDev->activeAccessPoint();
    if (m_strengthAp.data() == strengthAp.data())
        return;
    if (m_strengthAp)
        disconnect(m_strengthAp.data(), nullptr, this, nullptr);
    m_strengthAp = strengthAp.data();
    if (strengthAp)
        connect(strengthAp.data(), &NetworkManager::AccessPoint::signalStrengthChanged, this,
            &NmQt::onActiveAccessPointStrengthChanged);
}

QVariantList NmQt::buildNetworkList(const NetworkManager::WirelessDevice::Ptr& wifiDev, QVariantMap& activeAp) {
    QVariantList newList;
    QHash<QString, int> networkIndexes;
    const auto activeAccessPoint = wifiDev->activeAccessPoint();
    const QString activeUni = activeAccessPoint ? activeAccessPoint->uni() : QString();

    for (const auto& apPath : wifiDev->accessPoints()) {
        const NetworkManager::AccessPoint::Ptr ap = wifiDev->findAccessPoint(apPath);
        if (!ap || ap->ssid().isEmpty())
            continue;

        const int strength = ap->signalStrength();
        const bool isActive = !activeUni.isEmpty() && activeUni == apPath;
        const auto map = buildApMap(ap->ssid(), ap->hardwareAddress(), strength, static_cast<int>(ap->frequency()),
            isActive, securityLabelForAccessPoint(ap));
        const int existingIndex = networkIndexes.value(ap->ssid(), -1);
        if (existingIndex < 0) {
            networkIndexes.insert(ap->ssid(), newList.size());
            newList.append(map);
        } else if (shouldReplaceAccessPoint(newList.at(existingIndex), isActive, strength)) {
            newList[existingIndex] = map;
        }

        if (isActive)
            activeAp = map;
    }

    std::ranges::sort(newList, networkEntryBefore);
    return newList;
}

void NmQt::refreshDevices() {
    refreshEthernetDevices();
    refreshNetworks();
}

void NmQt::refreshWirelessDeviceDetails(const QString& interfaceName) {
    NetworkManager::WirelessDevice::Ptr wifiDev;
    if (!interfaceName.isEmpty()) {
        auto dev = NetworkManager::findNetworkInterface(interfaceName);
        if (!dev)
            dev = NetworkManager::findDeviceByIpFace(interfaceName);
        wifiDev = dev.dynamicCast<NetworkManager::WirelessDevice>();
    } else {
        for (const auto& dev : NetworkManager::networkInterfaces()) {
            auto wd = dev.dynamicCast<NetworkManager::WirelessDevice>();
            if (wd && dev->state() == NetworkManager::Device::State::Activated) {
                wifiDev = wd;
                break;
            }
        }
    }

    if (!wifiDev) {
        m_wirelessDeviceDetails = {};
        emit wirelessDeviceDetailsChanged();
        return;
    }

    QVariantMap details;
    details[QStringLiteral("ipAddress")] = {};
    details[QStringLiteral("gateway")] = {};
    details[QStringLiteral("dns")] = QVariantList();
    details[QStringLiteral("subnet")] = {};
    details[QStringLiteral("macAddress")] = wifiDev->hardwareAddress();
    details[QStringLiteral("interface")] = wifiDev->interfaceName();

    const auto activeConns = NetworkManager::activeConnectionsPaths();
    for (const auto& path : activeConns) {
        auto ac = NetworkManager::findActiveConnection(path);
        if (!ac || !ac->devices().contains(wifiDev->uni()))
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

    if (m_wirelessDeviceDetails != details) {
        m_wirelessDeviceDetails = details;
        emit wirelessDeviceDetailsChanged();
    }
}

QVariantMap NmQt::buildApMap(
    const QString& ssid, const QString& bssid, int strength, int frequency, bool active, const QString& security) {
    QVariantMap map;
    map[QStringLiteral("ssid")] = ssid;
    map[QStringLiteral("bssid")] = bssid;
    map[QStringLiteral("strength")] = strength;
    map[QStringLiteral("frequency")] = frequency;
    map[QStringLiteral("active")] = active;
    map[QStringLiteral("security")] = security;
    map[QStringLiteral("isSecure")] = !security.isEmpty();
    return map;
}

void NmQt::invokeCallback(
    QJSValue callback, bool success, const QString& output, const QString& error, int exitCode, bool needsPassword) {
    if (!callback.isCallable())
        return;

    auto* engine = qjsEngine(this);
    if (!engine)
        return;

    auto result = engine->newObject();
    result.setProperty(QStringLiteral("success"), success);
    result.setProperty(QStringLiteral("output"), output);
    result.setProperty(QStringLiteral("error"), error);
    result.setProperty(QStringLiteral("exitCode"), exitCode);
    result.setProperty(QStringLiteral("needsPassword"), needsPassword);

    callback.call({ result });
}

} // namespace caelestia::services
