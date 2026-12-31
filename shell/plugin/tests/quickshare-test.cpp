// Drives Quick Share over loopback. It never announces anything: the listener is opened
// directly, and the system bus Avahi and BlueZ live on is out of reach.
#include <QSignalSpy>
#include <QStandardPaths>
#include <QTcpServer>
#include <QTcpSocket>
#include <QTemporaryDir>
#include <QTimer>
#include <QtEndian>
#include <QtTest/qtest.h>

#include "quickshare_service.hpp"
#include "ukey.pb.h"

using caelestia::services::QuickShareConnection;
using caelestia::services::QuickShareCrypto;
using caelestia::services::QuickShareService;
using location::nearby::connections::OfflineFrame;
using location::nearby::connections::PayloadTransferFrame;

namespace {

template <typename Message> QByteArray bytes(const Message& message) {
    return QByteArray::fromStdString(message.SerializeAsString());
}

/// A sender that says exactly what a test tells it to.
class RawPeer {
public:
    explicit RawPeer(quint16 port) {
        m_crypto.initClient();
        m_socket.connectToHost(QHostAddress::LocalHost, port);
    }

    void write(const QByteArray& frame) {
        const quint32 length = qToBigEndian(static_cast<quint32>(frame.size()));
        m_socket.write(reinterpret_cast<const char*>(&length), 4);
        m_socket.write(frame);
    }

    bool handshake() {
        OfflineFrame request;
        request.set_version(OfflineFrame::V1);
        request.mutable_v1()->set_type(location::nearby::connections::V1Frame::CONNECTION_REQUEST);
        request.mutable_v1()->mutable_connection_request()->set_endpoint_name("raw");
        write(bytes(request));
        write(m_crypto.generateClientInit());
        const QByteArray finished = m_crypto.processServerInit(read());
        if (finished.isEmpty())
            return false;
        write(finished);
        OfflineFrame response;
        response.set_version(OfflineFrame::V1);
        response.mutable_v1()->set_type(location::nearby::connections::V1Frame::CONNECTION_RESPONSE);
        write(bytes(response));
        return true;
    }

    QByteArray read() {
        const auto ready = [this] {
            return m_socket.bytesAvailable() >= 4 &&
                   m_socket.bytesAvailable() >= 4 + qFromBigEndian<quint32>(m_socket.peek(4).constData());
        };
        if (!QTest::qWaitFor(ready, 3000))
            return {};
        const auto length = qFromBigEndian<quint32>(m_socket.read(4).constData());
        return m_socket.read(length);
    }

    void sendPayload(
        qint64 id, PayloadTransferFrame::PayloadHeader::PayloadType type, const QByteArray& body, qint64 total) {
        OfflineFrame frame;
        frame.set_version(OfflineFrame::V1);
        frame.mutable_v1()->set_type(location::nearby::connections::V1Frame::PAYLOAD_TRANSFER);
        auto* const packet = frame.mutable_v1()->mutable_payload_transfer();
        packet->set_packet_type(PayloadTransferFrame::DATA);
        packet->mutable_payload_header()->set_id(id);
        packet->mutable_payload_header()->set_type(type);
        packet->mutable_payload_header()->set_total_size(total);
        packet->mutable_payload_chunk()->set_offset(0);
        packet->mutable_payload_chunk()->set_flags(1);
        packet->mutable_payload_chunk()->set_body(body.toStdString());
        write(m_crypto.sealDeviceToDevice(m_sequence++, bytes(frame)));
    }

    void introduce(const std::string& name, qint64 size) {
        sharing::nearby::Frame paired;
        paired.set_version(sharing::nearby::Frame::V1);
        paired.mutable_v1()->set_type(sharing::nearby::V1Frame::PAIRED_KEY_RESULT);
        paired.mutable_v1()->mutable_paired_key_result()->set_status(sharing::nearby::PairedKeyResultFrame::UNABLE);
        sendPayload(1, PayloadTransferFrame::PayloadHeader::BYTES, bytes(paired), 0);

        sharing::nearby::Frame frame;
        frame.set_version(sharing::nearby::Frame::V1);
        frame.mutable_v1()->set_type(sharing::nearby::V1Frame::INTRODUCTION);
        auto* const file = frame.mutable_v1()->mutable_introduction()->add_file_metadata();
        file->set_name(name);
        file->set_size(size);
        file->set_payload_id(3);
        sendPayload(2, PayloadTransferFrame::PayloadHeader::BYTES, bytes(frame), 0);
    }

    QTcpSocket& socket() { return m_socket; }

    QuickShareCrypto& crypto() { return m_crypto; }

private:
    QTcpSocket m_socket;
    QuickShareCrypto m_crypto;
    int m_sequence = 1;
};

} // namespace

class QuickShareTest : public QObject {
    Q_OBJECT

    QTemporaryDir m_home;

    static quint16 listen(QuickShareService& service) {
        auto* const server = service.findChild<QTcpServer*>();
        return server && server->listen(QHostAddress::LocalHost, 0) ? server->serverPort() : 0;
    }

    static QString downloaded(const QString& name) {
        return QStandardPaths::writableLocation(QStandardPaths::DownloadLocation) + u'/' + name;
    }

private slots:
    void initTestCase() {
        qputenv("DBUS_SYSTEM_BUS_ADDRESS", "unix:path=/nonexistent");
        qputenv("HOME", m_home.path().toUtf8());
        qputenv("XDG_STATE_HOME", m_home.path().toUtf8());
        qputenv("XDG_CONFIG_HOME", m_home.path().toUtf8());
    }

    void oneCommitmentAndOneTry() {
        QuickShareCrypto client;
        client.initClient();
        const QByteArray init = client.generateClientInit();

        QuickShareCrypto server;
        server.initServer();
        const QByteArray serverInit = server.processClientInit(init);
        QVERIFY(!serverInit.isEmpty());
        QVERIFY2(server.processClientInit(init).isEmpty(), "a second CLIENT_INIT is another try at the code");
        QVERIFY(server.processClientFinished(client.processServerInit(serverInit)));
        QCOMPARE(server.pinCode(), client.pinCode());

        securegcm::Ukey2Message message;
        securegcm::Ukey2ClientInit body;
        QVERIFY(message.ParseFromString(init.toStdString()) && body.ParseFromString(message.message_data()));
        *body.add_cipher_commitments() = body.cipher_commitments(0);
        message.set_message_data(body.SerializeAsString());
        QuickShareCrypto other;
        other.initServer();
        QVERIFY2(other.processClientInit(bytes(message)).isEmpty(), "two commitments let the peer choose its key late");
    }

    void theRolesDoNotSwap() {
        QuickShareCrypto client;
        client.initClient();
        QuickShareCrypto otherClient;
        otherClient.initClient();
        QVERIFY(client.processClientInit(otherClient.generateClientInit()).isEmpty());

        QuickShareCrypto server;
        server.initServer();
        QuickShareCrypto otherServer;
        otherServer.initServer();
        QVERIFY(server.processServerInit(otherServer.processClientInit(client.generateClientInit())).isEmpty());
    }

    void anAcceptedFileArrivesWhole() {
        QuickShareService service;
        const quint16 port = listen(service);
        QVERIFY(port);
        QFile file(m_home.filePath(QStringLiteral("whole.bin")));
        QVERIFY(file.open(QIODevice::WriteOnly));
        const QByteArray content(3 * 1024 * 1024 + 7, 'x');
        file.write(content);
        file.close();

        QSignalSpy requested(&service, &QuickShareService::incomingTransferRequested);
        QSignalSpy pin(&service, &QuickShareService::incomingTransferPinReady);
        QSignalSpy finished(&service, &QuickShareService::incomingTransferFinished);
        QuickShareConnection sender(QStringLiteral("127.0.0.1"), port);
        connect(&sender, &QuickShareConnection::stateChanged, &sender, [&](QuickShareConnection::State state) {
            if (state == QuickShareConnection::ConnectionAccepted)
                sender.sendFile(file.fileName());
        });
        QTRY_COMPARE(requested.size(), 1);
        QCOMPARE(pin.last().first().toString(), sender.pinCode());
        sender.confirmSend();
        service.acceptIncomingTransfer();
        QTRY_COMPARE(finished.size(), 1);
        QVERIFY(finished.first().first().toBool());
        QFile received(downloaded(QStringLiteral("whole.bin")));
        QVERIFY(received.open(QIODevice::ReadOnly));
        QCOMPARE(received.readAll(), content);
    }

    void anotherPeerCannotReplaceTheRequest() {
        QuickShareService service;
        const quint16 port = listen(service);
        QSignalSpy requested(&service, &QuickShareService::incomingTransferRequested);
        QSignalSpy pin(&service, &QuickShareService::incomingTransferPinReady);
        QSignalSpy finished(&service, &QuickShareService::incomingTransferFinished);

        RawPeer first(port);
        QVERIFY(first.handshake());
        first.introduce("first.txt", 5);
        QTRY_COMPARE(requested.size(), 1);

        RawPeer second(port);
        QVERIFY(second.handshake());
        second.introduce("second.txt", 5);
        QTRY_COMPARE_WITH_TIMEOUT(second.socket().state(), QAbstractSocket::UnconnectedState, 5000);
        QCOMPARE(requested.size(), 1);
        QCOMPARE(pin.size(), 1);
        QCOMPARE(pin.first().first().toString(), first.crypto().pinCode());
        QCOMPARE(finished.size(), 0);

        service.acceptIncomingTransfer();
        first.sendPayload(3, PayloadTransferFrame::PayloadHeader::FILE, "hello", 5);
        QTRY_COMPARE(finished.size(), 1);
        QVERIFY(finished.first().first().toBool());
        QVERIFY(QFile::exists(downloaded(QStringLiteral("first.txt"))));
        QVERIFY(!QFile::exists(downloaded(QStringLiteral("second.txt"))));
    }

    void aFileThatEndsEarlyIsNotKept() {
        QuickShareService service;
        QSignalSpy requested(&service, &QuickShareService::incomingTransferRequested);
        QSignalSpy finished(&service, &QuickShareService::incomingTransferFinished);
        RawPeer peer(listen(service));
        QVERIFY(peer.handshake());
        peer.introduce("short.txt", 10);
        QTRY_COMPARE(requested.size(), 1);
        service.acceptIncomingTransfer();
        peer.sendPayload(3, PayloadTransferFrame::PayloadHeader::FILE, "hello", 10);
        QTRY_COMPARE(finished.size(), 1);
        QVERIFY(!finished.first().first().toBool());
        QVERIFY(!QFile::exists(downloaded(QStringLiteral("short.txt"))));
        QVERIFY(service.transferHistory().isEmpty() ||
                service.transferHistory().first().toMap().value(QStringLiteral("fileName")) !=
                    QStringLiteral("short.txt"));
    }

    void oneHostCannotTakeEverySlot() {
        QuickShareService service;
        const quint16 port = listen(service);
        RawPeer a(port);
        RawPeer b(port);
        QTRY_COMPARE(service.findChildren<QuickShareConnection*>().size(), 2);
        RawPeer c(port);
        QTRY_COMPARE(c.socket().state(), QAbstractSocket::UnconnectedState);
        QCOMPARE(service.findChildren<QuickShareConnection*>().size(), 2);

        a.socket().abort();
        QTRY_COMPARE_WITH_TIMEOUT(service.findChildren<QuickShareConnection*>().size(), 1, 5000);
        RawPeer d(port);
        QTRY_COMPARE(service.findChildren<QuickShareConnection*>().size(), 2);
    }

    void drippingBytesDoNotExtendTheHandshake() {
        QuickShareService service;
        RawPeer peer(listen(service));
        QTRY_COMPARE(service.findChildren<QuickShareConnection*>().size(), 1);
        const auto* const timer = service.findChild<QuickShareConnection*>()->findChild<QTimer*>();
        // The start of a 4096-byte frame that never gets there.
        for (const char byte : QByteArray("\0\0\x10\0\0", 5)) {
            peer.socket().write(&byte, 1);
            QTest::qWait(500);
        }
        QVERIFY(timer->isActive());
        // A coarse timer may be off by 5% of its 15 s either way.
        QVERIFY2(timer->remainingTime() < 13700, qPrintable(QString::number(timer->remainingTime())));
    }
};

QTEST_GUILESS_MAIN(QuickShareTest)
#include "quickshare-test.moc"
