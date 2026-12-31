// Runs under dbus-run-session with private-bus.conf: a stand-in for KWin answers on that bus.
#include <QDBusConnection>
#include <QDBusMessage>
#include <QDBusVirtualObject>
#include <QElapsedTimer>
#include <QFile>
#include <QLocalSocket>
#include <QTemporaryDir>
#include <QtTest/qtest.h>

#include "kwinworkspacestate.hpp"

using caelestia::services::KWinDesktopData;
using caelestia::services::KWinWorkspaceState;

class FakeKWin : public QDBusVirtualObject {
public:
    bool answers = true;
    bool effectLoaded = false;
    QList<KWinDesktopData> desktops{ { 0, QStringLiteral("a"), QStringLiteral("One") },
        { 1, QStringLiteral("b"), QStringLiteral("Two") } };
    QStringList switches;

    QString introspect(const QString&) const override { return {}; }

    bool handleMessage(const QDBusMessage& message, const QDBusConnection& bus) override {
        if (!answers) {
            message.setDelayedReply(true);
            return true;
        }
        if (message.path() == QLatin1String("/Caelestia/Workspaces")) {
            if (!effectLoaded)
                return false;
            switches.append(QStringLiteral("%1:%2").arg(
                message.arguments().value(0).toString(), message.arguments().value(1).toString()));
            return bus.send(message.createReply());
        }
        if (message.member() == QLatin1String("GetAll")) {
            QVariantMap properties;
            if (message.path() == QLatin1String("/VirtualDesktopManager")) {
                properties = { { QStringLiteral("desktops"), QVariant::fromValue(desktops) },
                    { QStringLiteral("current"), desktops.last().id }, { QStringLiteral("rows"), 2U } };
            }
            return bus.send(message.createReply(QVariant(properties)));
        }
        if (message.member() == QLatin1String("Set")) {
            switches.append(QStringLiteral("global"));
            return bus.send(message.createReply());
        }
        return false;
    }
};

class WorkspaceStateTest : public QObject {
    Q_OBJECT

    const QString kService = QStringLiteral("org.kde.KWin");

    QTemporaryDir m_runtime;
    FakeKWin m_kwin;
    QDBusConnection m_bus{ QString() };

    static QByteArray report(const char* output, qint32 desktop, float x) {
        struct {
            quint32 magic = 0x43414557;
            qint32 desktop;
            float x;
            float y = 0.0F;
            char output[64] = {};
        } data;

        data.desktop = desktop;
        data.x = x;
        qstrncpy(data.output, output, sizeof(data.output));
        return { reinterpret_cast<const char*>(&data), sizeof(data) };
    }

    QString socketPath() const { return m_runtime.filePath(QStringLiteral("caelestia-workspace-tracker")); }

private slots:
    void initTestCase() {
        qputenv("XDG_RUNTIME_DIR", m_runtime.path().toUtf8());
        m_bus = QDBusConnection::connectToBus(QDBusConnection::SessionBus, QStringLiteral("fake-kwin"));
        QVERIFY(m_bus.isConnected());
        QVERIFY2(m_bus.registerService(kService), "run this under dbus-run-session");
        QVERIFY(m_bus.registerVirtualObject(QStringLiteral("/"), &m_kwin, QDBusConnection::SubPath));
    }

    void init() {
        m_kwin.answers = true;
        m_kwin.effectLoaded = false;
        m_kwin.switches.clear();
    }

    void readsTheDesktops() {
        const KWinWorkspaceState state;
        QTRY_COMPARE(state.workspaces().size(), 2);
        QCOMPARE(state.activeId(), 2);
        QCOMPARE(state.rows(), 2U);
    }

    void aSilentKWinDoesNotHoldTheInterface() {
        m_kwin.answers = false;
        QElapsedTimer timer;
        timer.start();
        KWinWorkspaceState state;
        state.switchTo(QStringLiteral("1"), QStringLiteral("DP-1"));
        QVERIFY2(timer.elapsed() < 500, "nothing here may wait for the compositor");
    }

    void everySwitchAsksForTheEffectAgain() {
        KWinWorkspaceState state;
        QTRY_COMPARE(state.workspaces().size(), 2);
        state.switchTo(QStringLiteral("1"), QStringLiteral("DP-1"));
        QTRY_COMPARE(m_kwin.switches, QStringList{ QStringLiteral("global") });
        m_kwin.effectLoaded = true;
        state.switchTo(QStringLiteral("1"), QStringLiteral("DP-1"));
        QTRY_COMPARE(m_kwin.switches.last(), QStringLiteral("DP-1:1"));
        m_kwin.effectLoaded = false;
        state.switchTo(QStringLiteral("2"), QStringLiteral("DP-1"));
        QTRY_COMPARE(m_kwin.switches.size(), 3);
        QCOMPARE(m_kwin.switches.last(), QStringLiteral("global"));
    }

    void aKWinThatComesBackIsReadAgain() {
        KWinWorkspaceState state;
        QTRY_COMPARE(state.workspaces().size(), 2);
        QLocalSocket effect;
        effect.connectToServer(socketPath());
        effect.write(report("DP-1", 1, 0.0F));
        QTRY_COMPARE(state.activeByOutput().size(), 1);

        const auto before = m_kwin.desktops;
        QVERIFY(m_bus.unregisterService(kService));
        QTRY_VERIFY(state.activeByOutput().isEmpty());
        QCOMPARE(state.workspaces().size(), 2);
        m_kwin.desktops.append({ 2, QStringLiteral("c"), QStringLiteral("Three") });
        QVERIFY(m_bus.registerService(kService));
        QTRY_COMPARE(state.workspaces().size(), 3);
        QCOMPARE(state.activeId(), 3);
        m_kwin.desktops = before;
    }

    void losingTheEffectMidGestureClearsWhatItSaid() {
        const KWinWorkspaceState state;
        QLocalSocket effect;
        effect.connectToServer(socketPath());
        effect.write(report("DP-1", 1, 0.4F));
        effect.write(report("", 0, 0.4F));
        QTRY_VERIFY(state.swipeOffset() > 0.0);
        QCOMPARE(state.swipeOffsetByOutput().size(), 1);
        effect.disconnectFromServer();
        QTRY_COMPARE(state.swipeOffset(), 0.0);
        QVERIFY(state.swipeOffsetByOutput().isEmpty());
        QVERIFY(state.activeByOutput().isEmpty());
    }

    void aSecondShellLeavesTheSocketAlone() {
        auto* first = new KWinWorkspaceState;
        const KWinWorkspaceState second;
        QLocalSocket effect;
        effect.connectToServer(socketPath());
        effect.write(report("DP-1", 1, 0.0F));
        QTRY_COMPARE(first->activeByOutput().size(), 1);
        QVERIFY(second.activeByOutput().isEmpty());

        delete first;
        QLocalSocket reconnected;
        QTRY_VERIFY((reconnected.connectToServer(socketPath()), reconnected.waitForConnected(100)));
        reconnected.write(report("DP-1", 2, 0.0F));
        QTRY_COMPARE(second.activeByOutput().value(QStringLiteral("DP-1")).toInt(), 2);
    }

    void aSocketNobodyAnswersIsReplaced() {
        // A killed shell leaves its socket file behind; connecting to it is refused.
        QFile dead(socketPath());
        QVERIFY(dead.open(QIODevice::WriteOnly));
        dead.close();
        const KWinWorkspaceState state;
        QLocalSocket effect;
        effect.connectToServer(socketPath());
        QVERIFY(effect.waitForConnected(500));
    }
};

QTEST_GUILESS_MAIN(WorkspaceStateTest)
#include "workspacestate-test.moc"
