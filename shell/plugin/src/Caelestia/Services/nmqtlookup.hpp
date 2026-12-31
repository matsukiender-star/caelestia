// SPDX-License-Identifier: GPL-3.0-only
#pragma once

#include <NetworkManagerQt/Connection>
#include <NetworkManagerQt/WirelessDevice>
#include <NetworkManagerQt/WirelessSecuritySetting>
#include <QByteArray>
#include <QList>
#include <QLoggingCategory>
#include <QString>

Q_DECLARE_LOGGING_CATEGORY(lcNmQt)

// Finding connections and devices, shared by the parts of NmQt.
namespace caelestia::services::nm {

bool isPhysicalInterface(const QString& name);

QString keyMgmtToString(NetworkManager::WirelessSecuritySetting::KeyMgmt k);

/// The SSID a connection holds, as the raw bytes NetworkManager stores it as.
/// Empty for every connection type that is not wireless.
QByteArray ssidOf(const NetworkManager::Connection::Ptr& conn);

QList<NetworkManager::Connection::Ptr> connectionsWithSettings();

QList<NetworkManager::Connection::Ptr> connectionsForSsid(const QString& ssid);

/// Resolve one exact saved profile. Matching the connection id or the SSID as
/// well would land on whichever duplicate NetworkManager enumerates first.
NetworkManager::Connection::Ptr findConnectionByUuid(const QString& uuid);

NetworkManager::Connection::Ptr findConnectionByName(const QString& name);

NetworkManager::WirelessDevice::Ptr findWirelessDevice();

} // namespace caelestia::services::nm
