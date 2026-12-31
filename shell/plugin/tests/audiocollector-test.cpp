// Stands in for a PipeWire daemon that takes the connection and drops it.
#include <QLocalServer>
#include <QLocalSocket>
#include <QTemporaryDir>
#include <QtTest/qtest.h>

#include "audiocollector.hpp"

using caelestia::services::AudioCollector;

class AudioCollectorTest : public QObject {
    Q_OBJECT

    QTemporaryDir m_runtime;

private slots:
    void initTestCase() {
        for (const char* const name : { "PIPEWIRE_RUNTIME_DIR", "XDG_RUNTIME_DIR", "XDG_CONFIG_HOME" })
            qputenv(name, m_runtime.path().toUtf8());
        qunsetenv("PIPEWIRE_REMOTE");
    }

    void aLostDaemonIsTriedAgainWhileSomeoneListens() {
        auto& collector = AudioCollector::instance();
        QObject listener;
        collector.ref(&listener); // no daemon at all yet
        QTest::qWait(300);

        QLocalServer daemon;
        int connections = 0;
        connect(&daemon, &QLocalServer::newConnection, &daemon, [&] {
            ++connections;
            daemon.nextPendingConnection()->abort();
        });
        QVERIFY(daemon.listen(m_runtime.filePath(QStringLiteral("pipewire-0"))));
        QTRY_VERIFY_WITH_TIMEOUT(connections >= 2, 8000);

        collector.unref(&listener);
        const int before = connections;
        QTest::qWait(2500);
        QCOMPARE(connections, before);
    }
};

QTEST_GUILESS_MAIN(AudioCollectorTest)
#include "audiocollector-test.moc"
