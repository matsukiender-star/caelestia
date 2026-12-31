#include "kwinworkspacestate.hpp"

#include <QDBusConnection>
#include <QDBusInterface>
#include <QDBusMessage>
#include <QDBusMetaType>
#include <QDBusPendingCallWatcher>
#include <QDBusPendingReply>
#include <QDBusServiceWatcher>
#include <QDebug>
#include <QGuiApplication>
#include <QLocalServer>
#include <QLocalSocket>
#include <QScreen>
#include <QStandardPaths>
#include <QTimer>
#include <algorithm>

namespace caelestia::services {

QDBusArgument& operator<<(QDBusArgument& argument, const KWinDesktopData& data) {
    argument.beginStructure();
    argument << data.position << data.id << data.name;
    argument.endStructure();
    return argument;
}

const QDBusArgument& operator>>(const QDBusArgument& argument, KWinDesktopData& data) {
    argument.beginStructure();
    argument >> data.position >> data.id >> data.name;
    argument.endStructure();
    return argument;
}

static KWinWorkspaceState* s_instance = nullptr;

KWinWorkspaceState* KWinWorkspaceState::instance() {
    return s_instance;
}

KWinWorkspaceState* KWinWorkspaceState::ensureInstance() {
    if (!s_instance)
        s_instance = new KWinWorkspaceState;
    return s_instance;
}

KWinWorkspaceState* KWinWorkspaceState::create(QQmlEngine* engine, QJSEngine* jsEngine) {
    Q_UNUSED(engine)
    Q_UNUSED(jsEngine)
    KWinWorkspaceState* const state = ensureInstance();
    QQmlEngine::setObjectOwnership(state, QQmlEngine::CppOwnership);
    return state;
}

int KWinWorkspaceState::indexForId(const QString& id) const {
    for (int i = 0; i < m_desktops.size(); ++i) {
        if (m_desktops[i].id == id) {
            return i + 1;
        }
    }
    return -1;
}

QString KWinWorkspaceState::uuidForIndex(int index) const {
    int pos = index - 1;
    if (pos >= 0 && pos < m_desktops.size()) {
        return m_desktops[pos].id;
    }
    return QString();
}

uint KWinWorkspaceState::rows() const {
    return m_rows;
}

double KWinWorkspaceState::swipeOffset() const {
    return m_swipeOffset;
}

QVariantMap KWinWorkspaceState::swipeOffsetByOutput() const {
    return m_swipeOffsetByOutput;
}

bool KWinWorkspaceState::showingDesktop() const {
    return m_showingDesktop;
}

QString KWinWorkspaceState::currentActivity() const {
    return m_currentActivity;
}

KWinWorkspaceState::KWinWorkspaceState(QObject* parent)
    : QObject(parent) {
    s_instance = this;
    qDBusRegisterMetaType<KWinDesktopData>();
    qDBusRegisterMetaType<QList<KWinDesktopData>>();

    QDBusConnection bus = QDBusConnection::sessionBus();
    bus.connect(QStringLiteral("org.kde.KWin"), QStringLiteral("/VirtualDesktopManager"),
        QStringLiteral("org.kde.KWin.VirtualDesktopManager"), QStringLiteral("desktopCreated"), this,
        SLOT(onDesktopCreated(QString, caelestia::services::KWinDesktopData)));
    bus.connect(QStringLiteral("org.kde.KWin"), QStringLiteral("/VirtualDesktopManager"),
        QStringLiteral("org.kde.KWin.VirtualDesktopManager"), QStringLiteral("desktopRemoved"), this,
        SLOT(onDesktopRemoved(QString)));
    bus.connect(QStringLiteral("org.kde.KWin"), QStringLiteral("/VirtualDesktopManager"),
        QStringLiteral("org.kde.KWin.VirtualDesktopManager"), QStringLiteral("desktopDataChanged"), this,
        SLOT(onDesktopDataChanged(QString, caelestia::services::KWinDesktopData)));
    bus.connect(QStringLiteral("org.kde.KWin"), QStringLiteral("/VirtualDesktopManager"),
        QStringLiteral("org.kde.KWin.VirtualDesktopManager"), QStringLiteral("currentChanged"), this,
        SLOT(onCurrentChanged(QString)));
    bus.connect(QStringLiteral("org.kde.KWin"), QStringLiteral("/VirtualDesktopManager"),
        QStringLiteral("org.kde.KWin.VirtualDesktopManager"), QStringLiteral("countChanged"), this,
        SLOT(onCountChanged(uint)));
    bus.connect(QStringLiteral("org.kde.KWin"), QStringLiteral("/VirtualDesktopManager"),
        QStringLiteral("org.kde.KWin.VirtualDesktopManager"), QStringLiteral("rowsChanged"), this,
        SLOT(onRowsChanged(uint)));

    bus.connect(QStringLiteral("org.kde.KWin"), QStringLiteral("/KWin"), QStringLiteral("org.kde.KWin"),
        QStringLiteral("showingDesktopChanged"), this, SLOT(onShowingDesktopChanged(bool)));
    bus.connect(QStringLiteral("org.kde.KWin"), QStringLiteral("/KWin"),
        QStringLiteral("org.freedesktop.DBus.Properties"), QStringLiteral("PropertiesChanged"), this,
        SLOT(onKWinPropertiesChanged(QString, QVariantMap, QStringList)));

    bus.connect(QStringLiteral("org.kde.ActivityManager"), QStringLiteral("/ActivityManager/Activities"),
        QStringLiteral("org.kde.ActivityManager.Activities"), QStringLiteral("CurrentActivityChanged"), this,
        SLOT(onCurrentActivityChanged(QString)));

    // A compositor that went away takes its per-output state with it, and one that comes
    // back starts with its own: nothing it said before can be trusted.
    auto* const kwinWatcher = new QDBusServiceWatcher(QStringLiteral("org.kde.KWin"), bus,
        QDBusServiceWatcher::WatchForRegistration | QDBusServiceWatcher::WatchForUnregistration, this);
    connect(kwinWatcher, &QDBusServiceWatcher::serviceUnregistered, this, &KWinWorkspaceState::clearOutputState);
    connect(kwinWatcher, &QDBusServiceWatcher::serviceRegistered, this, [this] {
        fetchInitialState();
        emit kwinReturned();
    });

    if (qGuiApp) {
        connect(qGuiApp, &QGuiApplication::screenRemoved, this, [this](const QScreen* screen) {
            forgetOutput(screen->name());
        });
    }

    updateActiveId();
    fetchInitialState();
    setupTrackerServer();
}

KWinWorkspaceState::~KWinWorkspaceState() {
    if (m_trackerServer) {
        m_trackerServer->close();
        m_trackerServer->deleteLater();
    }
    if (s_instance == this) {
        s_instance = nullptr;
    }
}

void KWinWorkspaceState::forgetOutput(const QString& output) {
    if (m_activeByOutput.remove(output) > 0)
        emit activeByOutputChanged();
    if (m_swipeOffsetByOutput.remove(output) > 0)
        emit swipeOffsetByOutputChanged();
}

void KWinWorkspaceState::clearOutputState() {
    if (!m_activeByOutput.isEmpty()) {
        m_activeByOutput.clear();
        emit activeByOutputChanged();
    }
    if (!m_swipeOffsetByOutput.isEmpty()) {
        m_swipeOffsetByOutput.clear();
        emit swipeOffsetByOutputChanged();
    }
    if (!qFuzzyIsNull(m_swipeOffset)) {
        m_swipeOffset = 0.0;
        emit swipeOffsetChanged();
    }
}

void KWinWorkspaceState::setupTrackerServer() {
    const QString socketPath = QStandardPaths::writableLocation(QStandardPaths::RuntimeLocation) +
                               QStringLiteral("/caelestia-workspace-tracker");

    // Another shell that answers owns the socket: taking it would leave that shell without
    // the effect. Stay connected to it, and try again when it goes away.
    auto* const owner = new QLocalSocket(this);
    owner->connectToServer(socketPath);
    if (owner->waitForConnected(200)) {
        qInfo() << "KWinWorkspaceState: another shell already serves the workspace tracker";
        connect(owner, &QLocalSocket::disconnected, this, [this, owner] {
            owner->deleteLater();
            setupTrackerServer();
        });
        return;
    }
    delete owner;

    if (!m_trackerServer)
        m_trackerServer = new QLocalServer(this);
    // Only a socket nobody answers is left here.
    QLocalServer::removeServer(socketPath);

    qDebug() << "KWinWorkspaceState: Setting up tracker server at" << socketPath;

    if (m_trackerServer->listen(socketPath)) {
        connect(m_trackerServer, &QLocalServer::newConnection, this, [this]() {
            qDebug() << "KWinWorkspaceState: New connection to tracker server";
            QLocalSocket* clientSocket = m_trackerServer->nextPendingConnection();
            connect(clientSocket, &QLocalSocket::readyRead, this, [this, clientSocket]() {
                constexpr quint32 kMagic = 0x43414557;
                struct DesktopReport {
                    quint32 magic;
                    qint32 desktop;
                    float x;
                    float y;
                    char output[64];
                };
                static_assert(sizeof(DesktopReport) == 80, "must match the effect's layout byte for byte");

                struct LegacyTransition {
                    int desktop;
                    float x;
                    float y;
                };

                m_trackerClient = clientSocket;
                while (clientSocket->bytesAvailable() >= static_cast<qint64>(sizeof(LegacyTransition))) {
                    quint32 magic = 0;
                    clientSocket->peek(reinterpret_cast<char*>(&magic), sizeof(magic));

                    if (magic == kMagic) {
                        if (clientSocket->bytesAvailable() < static_cast<qint64>(sizeof(DesktopReport))) {
                            break;
                        }
                        DesktopReport report;
                        clientSocket->read(reinterpret_cast<char*>(&report), sizeof(report));
                        report.output[sizeof(report.output) - 1] = '\0';

                        const QString output = QString::fromUtf8(report.output);
                        const double offset = static_cast<double>(report.x);

                        if (!output.isEmpty()) {
                            if (report.desktop > 0) {
                                if (m_activeByOutput.value(output).toInt() != report.desktop) {
                                    m_activeByOutput.insert(output, report.desktop);
                                    emit activeByOutputChanged();
                                }
                            }
                            if (!qFuzzyCompare(m_swipeOffsetByOutput.value(output).toDouble() + 1.0, offset + 1.0)) {
                                m_swipeOffsetByOutput.insert(output, offset);
                                emit swipeOffsetByOutputChanged();
                            }
                        } else {
                            if (report.desktop > 0) {
                                const QString uuid = uuidForIndex(report.desktop);
                                if (!uuid.isEmpty() && m_currentUuid != uuid) {
                                    m_currentUuid = uuid;
                                    updateActiveId();
                                }
                            }
                            if (!qFuzzyCompare(m_swipeOffset + 1.0, offset + 1.0)) {
                                m_swipeOffset = offset;
                                emit swipeOffsetChanged();
                            }
                        }
                    } else {
                        LegacyTransition payload;
                        clientSocket->read(reinterpret_cast<char*>(&payload), sizeof(payload));
                        if (payload.desktop > 0) {
                            const QString uuid = uuidForIndex(payload.desktop);
                            if (!uuid.isEmpty() && m_currentUuid != uuid) {
                                m_currentUuid = uuid;
                                updateActiveId();
                            }
                        }
                        const double offset = static_cast<double>(payload.x);
                        if (!qFuzzyCompare(m_swipeOffset + 1.0, offset + 1.0)) {
                            m_swipeOffset = offset;
                            emit swipeOffsetChanged();
                        }
                    }
                }
            });
            connect(clientSocket, &QLocalSocket::disconnected, this, [this, clientSocket] {
                // The effect is gone, maybe in the middle of a gesture: fall back to activeId.
                if (m_trackerClient == clientSocket) {
                    m_trackerClient = nullptr;
                    clearOutputState();
                }
                clientSocket->deleteLater();
            });
        });
    } else {
        qDebug() << "Failed to start workspace tracker server:" << m_trackerServer->errorString();
    }
}

void KWinWorkspaceState::fetchProperties(
    const QString& path, const QString& interface, std::function<void(const QVariantMap&)> apply) {
    QDBusMessage msg = QDBusMessage::createMethodCall(QStringLiteral("org.kde.KWin"), path,
        QStringLiteral("org.freedesktop.DBus.Properties"), QStringLiteral("GetAll"));
    msg << interface;
    auto* const watcher = new QDBusPendingCallWatcher(QDBusConnection::sessionBus().asyncCall(msg), this);
    connect(watcher, &QDBusPendingCallWatcher::finished, this,
        [this, path, interface, apply = std::move(apply)](QDBusPendingCallWatcher* call) {
            call->deleteLater();
            const QDBusPendingReply<QVariantMap> reply = *call;
            if (reply.isValid()) {
                apply(reply.value());
                return;
            }
            // Without KWin the service watcher takes over. A KWin that is there but not ready
            // is asked again; until it answers, the last good state stays.
            if (reply.error().type() != QDBusError::ServiceUnknown) {
                QTimer::singleShot(2000, this, [this, path, interface, apply] {
                    fetchProperties(path, interface, apply);
                });
            }
        });
    // NOLINTNEXTLINE(clang-analyzer-cplusplus.NewDeleteLeaks): the watcher is parented to this object.
}

void KWinWorkspaceState::fetchInitialState() {
    fetchProperties(QStringLiteral("/VirtualDesktopManager"), QStringLiteral("org.kde.KWin.VirtualDesktopManager"),
        [this](const QVariantMap& properties) {
            const QVariant desktops = properties.value(QStringLiteral("desktops"));
            if (desktops.canConvert<QDBusArgument>()) {
                QList<KWinDesktopData> list;
                desktops.value<QDBusArgument>() >> list;
                if (!list.isEmpty())
                    m_desktops = std::move(list);
            }
            m_currentUuid = properties.value(QStringLiteral("current")).toString();
            onRowsChanged(properties.value(QStringLiteral("rows")).toUInt());
            updateActiveId();
        });
    fetchProperties(
        QStringLiteral("/KWin"), QStringLiteral("org.kde.KWin"), [this](const QVariantMap& properties) {
            if (properties.contains(QStringLiteral("showingDesktop")))
                updateShowingDesktop(properties.value(QStringLiteral("showingDesktop")).toBool());
        });

    // Asynchronous, because the bus may have to start the activity manager first.
    const auto activityMsg = QDBusMessage::createMethodCall(QStringLiteral("org.kde.ActivityManager"),
        QStringLiteral("/ActivityManager/Activities"), QStringLiteral("org.kde.ActivityManager.Activities"),
        QStringLiteral("CurrentActivity"));
    auto* activityCall = new QDBusPendingCallWatcher(QDBusConnection::sessionBus().asyncCall(activityMsg), this);
    connect(activityCall, &QDBusPendingCallWatcher::finished, this, [this](QDBusPendingCallWatcher* call) {
        const QDBusPendingReply<QString> activity = *call;
        if (activity.isValid())
            onCurrentActivityChanged(activity.value());
        call->deleteLater();
    });

    // NOLINTNEXTLINE(clang-analyzer-cplusplus.NewDeleteLeaks): the watcher is parented to this object.
}

void KWinWorkspaceState::onShowingDesktopChanged(bool showing) {
    updateShowingDesktop(showing);
}

void KWinWorkspaceState::onCurrentActivityChanged(const QString& activity) {
    if (activity != m_currentActivity) {
        m_currentActivity = activity;
        emit currentActivityChanged();
    }
}

void KWinWorkspaceState::onKWinPropertiesChanged(
    const QString& interface, const QVariantMap& changedProps, const QStringList& invalidatedProps) {
    Q_UNUSED(interface)
    Q_UNUSED(invalidatedProps)
    if (changedProps.contains(QStringLiteral("showingDesktop"))) {
        updateShowingDesktop(changedProps.value(QStringLiteral("showingDesktop")).toBool());
    }
}

void KWinWorkspaceState::updateShowingDesktop(bool showing) {
    if (showing != m_showingDesktop) {
        m_showingDesktop = showing;
        emit showingDesktopChanged();
    }
}

void KWinWorkspaceState::updateActiveId() {
    int maxPos = 0;
    for (const auto& d : std::as_const(m_desktops)) {
        if (d.position > maxPos)
            maxPos = d.position;
    }

    QVector<const KWinDesktopData*> buckets(maxPos + 1, nullptr);
    for (const auto& d : std::as_const(m_desktops)) {
        if (d.position >= 0 && d.position <= maxPos)
            buckets[d.position] = &d;
    }

    m_uuidToIndex.clear();
    m_uuidToIndex.reserve(m_desktops.size());
    QList<KWinDesktopData> sorted;
    sorted.reserve(m_desktops.size());
    for (const auto* d : std::as_const(buckets)) {
        if (d) {
            m_uuidToIndex.insert(d->id, static_cast<int>(sorted.size()) + 1);
            sorted.append(*d);
        }
    }
    m_desktops = std::move(sorted);

    const int newActiveId = m_uuidToIndex.value(m_currentUuid, 1);

    if (m_activeId != newActiveId) {
        m_activeId = newActiveId;
        emit activeIdChanged();
    }

    emit workspacesChanged();
}

QVariantMap KWinWorkspaceState::activeByOutput() const {
    return m_activeByOutput;
}

int KWinWorkspaceState::activeId() const {
    return m_activeId;
}

QVariantList KWinWorkspaceState::workspaces() const {
    QVariantList list;
    for (int i = 0; i < m_desktops.size(); ++i) {
        const auto& d = m_desktops[i];
        if (d.id.isEmpty())
            continue;
        list.append(QVariantMap{ { QStringLiteral("id"), d.id },
            { QStringLiteral("name"), d.name.isEmpty() ? QString::number(i + 1) : d.name },
            { QStringLiteral("index"), i + 1 }, { QStringLiteral("active"), (d.id == m_currentUuid) } });
    }
    return list;
}

QString KWinWorkspaceState::resolveDesktopUuid(const QString& id) const {
    // Numeric ids select by position (Meta+N -> setDesktop(N)). Resolve those
    // before names so a desktop custom-named "3" cannot shadow the actual
    // third desktop.
    const bool numeric = id.toInt() > 0;
    for (const auto& d : m_desktops) {
        if (d.id == id) {
            return d.id;
        }
        if (numeric && QString::number(d.position + 1) == id) {
            return d.id;
        }
    }
    for (const auto& d : m_desktops) {
        if (d.name == id) {
            return d.id;
        }
    }
    return QString();
}

void KWinWorkspaceState::switchTo(const QString& id, const QString& output) {
    const QString targetUuid = resolveDesktopUuid(id);

    if (targetUuid.isEmpty())
        return;
    if (output.isEmpty()) {
        switchEverywhere(targetUuid);
        return;
    }

    QDBusMessage msg = QDBusMessage::createMethodCall(QStringLiteral("org.kde.KWin"),
        QStringLiteral("/Caelestia/Workspaces"), QStringLiteral("org.caelestia.Workspaces"),
        QStringLiteral("SetDesktop"));
    msg << output << indexForId(targetUuid);
    auto* const watcher = new QDBusPendingCallWatcher(QDBusConnection::sessionBus().asyncCall(msg), this);
    connect(watcher, &QDBusPendingCallWatcher::finished, this, [this, targetUuid](QDBusPendingCallWatcher* call) {
        call->deleteLater();
        if (!call->isError())
            return;
        // The effect comes and goes with KWin, so this is asked on every switch. A timeout
        // does not say the switch did not happen, so only a missing effect falls back.
        switch (call->error().type()) {
        case QDBusError::UnknownObject:
        case QDBusError::UnknownInterface:
        case QDBusError::UnknownMethod:
            qWarning() << "KWinWorkspaceState: the workspace-tracker effect is not loaded; "
                          "switching the active output's desktop";
            switchEverywhere(targetUuid);
            break;
        default:
            qWarning() << "KWinWorkspaceState: SetDesktop failed:" << call->error().message();
        }
    });
    // NOLINTNEXTLINE(clang-analyzer-cplusplus.NewDeleteLeaks): the watcher is parented to this object.
}

void KWinWorkspaceState::switchEverywhere(const QString& uuid) {
    QDBusMessage msg =
        QDBusMessage::createMethodCall(QStringLiteral("org.kde.KWin"), QStringLiteral("/VirtualDesktopManager"),
            QStringLiteral("org.freedesktop.DBus.Properties"), QStringLiteral("Set"));
    msg << QStringLiteral("org.kde.KWin.VirtualDesktopManager") << QStringLiteral("current")
        << QVariant::fromValue(QDBusVariant(uuid));
    QDBusConnection::sessionBus().call(msg, QDBus::NoBlock);
}

void KWinWorkspaceState::setDesktop(int desktopId) {
    switchTo(QString::number(desktopId));
}

void KWinWorkspaceState::nextDesktop() {
    QDBusMessage msg = QDBusMessage::createMethodCall(QStringLiteral("org.kde.KWin"), QStringLiteral("/KWin"),
        QStringLiteral("org.kde.KWin"), QStringLiteral("nextDesktop"));
    QDBusConnection::sessionBus().call(msg, QDBus::NoBlock);
}

void KWinWorkspaceState::previousDesktop() {
    QDBusMessage msg = QDBusMessage::createMethodCall(QStringLiteral("org.kde.KWin"), QStringLiteral("/KWin"),
        QStringLiteral("org.kde.KWin"), QStringLiteral("previousDesktop"));
    QDBusConnection::sessionBus().call(msg, QDBus::NoBlock);
}

void KWinWorkspaceState::setShowingDesktop(bool showing) {
    QDBusMessage msg = QDBusMessage::createMethodCall(QStringLiteral("org.kde.KWin"), QStringLiteral("/KWin"),
        QStringLiteral("org.kde.KWin"), QStringLiteral("showDesktop"));
    msg << showing;
    QDBusConnection::sessionBus().call(msg, QDBus::NoBlock);
}

void KWinWorkspaceState::createWorkspace(const QString& name) {
    QDBusMessage msg =
        QDBusMessage::createMethodCall(QStringLiteral("org.kde.KWin"), QStringLiteral("/VirtualDesktopManager"),
            QStringLiteral("org.kde.KWin.VirtualDesktopManager"), QStringLiteral("createDesktop"));
    msg << std::numeric_limits<uint32_t>::max() << name;
    QDBusConnection::sessionBus().call(msg, QDBus::NoBlock);
}

void KWinWorkspaceState::removeWorkspace(const QString& id) {
    const QString targetUuid = resolveDesktopUuid(id);

    if (!targetUuid.isEmpty()) {
        QDBusMessage msg =
            QDBusMessage::createMethodCall(QStringLiteral("org.kde.KWin"), QStringLiteral("/VirtualDesktopManager"),
                QStringLiteral("org.kde.KWin.VirtualDesktopManager"), QStringLiteral("removeDesktop"));
        msg << targetUuid;
        QDBusConnection::sessionBus().call(msg, QDBus::NoBlock);
    }
}

void KWinWorkspaceState::onDesktopCreated(const QString& id, const caelestia::services::KWinDesktopData& desktopData) {
    bool exists = false;
    for (auto& d : m_desktops) {
        if (d.id == id) {
            d = desktopData;
            exists = true;
            break;
        }
    }
    if (!exists) {
        m_desktops.append(desktopData);
    }
    updateActiveId();
}

void KWinWorkspaceState::onDesktopRemoved(const QString& id) {
    for (int i = 0; i < m_desktops.size(); ++i) {
        if (m_desktops[i].id == id) {
            m_desktops.removeAt(i);
            break;
        }
    }
    updateActiveId();
}

void KWinWorkspaceState::onDesktopDataChanged(
    const QString& id, const caelestia::services::KWinDesktopData& desktopData) {
    for (auto& d : m_desktops) {
        if (d.id == id) {
            d = desktopData;
            break;
        }
    }
    updateActiveId();
}

void KWinWorkspaceState::onCurrentChanged(const QString& id) {
    m_currentUuid = id;
    updateActiveId();
}

void KWinWorkspaceState::onCountChanged(uint count) {}

void KWinWorkspaceState::onRowsChanged(uint rows) {
    if (rows > 0 && rows != m_rows) {
        m_rows = rows;
        emit rowsChanged();
    }
}

} // namespace caelestia::services
