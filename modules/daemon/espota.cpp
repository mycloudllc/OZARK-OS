#include "espota.h"

#include <QCryptographicHash>
#include <QTcpSocket>

namespace {
constexpr int kFlash = 0;  // espota.py: FLASH = 0 (SPIFFS = 100), AUTH = 200
constexpr int kAuth = 200;
constexpr int kChunk = 1024;

QByteArray md5hex(const QByteArray &data)
{
    return QCryptographicHash::hash(data, QCryptographicHash::Md5).toHex();
}
}  // namespace

EspOta::EspOta(const QString &address, quint16 port, const QByteArray &image, const QString &password,
               QObject *parent)
    : QObject(parent)
    , address(address)
    , port(port)
    , image(image)
    , md5(md5hex(image))
    , password(password)
{
    timeout.setSingleShot(true);
    connect(&udp, &QUdpSocket::readyRead, this, &EspOta::onInviteReply);
    connect(&server, &QTcpServer::newConnection, this, &EspOta::onConnection);
}

void EspOta::start()
{
    // The board connects back to this port once it accepts the invitation
    if (!server.listen(QHostAddress::AnyIPv4, 0))
        return fail("Couldn't open a port for the board to connect to");
    if (!udp.bind(QHostAddress(QHostAddress::AnyIPv4), 0))
        return fail("Couldn't open a UDP port");
    connect(&timeout, &QTimer::timeout, this, [this] {
        if (++tries < 10 && !board)
            return invite();  // espota.py retries the invitation too
        fail(board ? "The board stopped answering" : "The board didn't answer: is it on and running ArduinoOTA?");
    });
    invite();
}

void EspOta::invite()
{
    const QByteArray message = QByteArray::number(kFlash) + ' ' + QByteArray::number(server.serverPort()) + ' ' +
                               QByteArray::number(image.size()) + ' ' + md5 + '\n';
    udp.writeDatagram(message, address, port);
    timeout.start(1000);
}

void EspOta::onInviteReply()
{
    while (udp.hasPendingDatagrams()) {
        QByteArray data(int(udp.pendingDatagramSize()), '\0');
        udp.readDatagram(data.data(), data.size());
        data = data.trimmed();
        if (data == "OK") {
            timeout.start(10000);  // now the board connects to us
            continue;
        }
        if (data.startsWith("AUTH") && !authed) {
            if (password.isEmpty())
                return fail("The board wants an OTA password");
            const QByteArray nonce = data.mid(5).trimmed();
            const QByteArray cnonce = md5hex("firmware.bin" + QByteArray::number(image.size()) + md5 +
                                             address.toString().toUtf8());
            const QByteArray result = md5hex(md5hex(password.toUtf8()) + ':' + nonce + ':' + cnonce);
            udp.writeDatagram(QByteArray::number(kAuth) + ' ' + cnonce + ' ' + result + '\n', address, port);
            authed = true;
            timeout.start(10000);
            continue;
        }
        if (authed && data != "OK")
            return fail("The board refused the OTA password");
    }
}

void EspOta::onConnection()
{
    if (board) {
        delete server.nextPendingConnection();
        return;
    }
    board = server.nextPendingConnection();
    server.close();
    connect(board, &QTcpSocket::readyRead, this, [this] {
        reply += board->readAll();
        // Each chunk is acknowledged; "OK" after the last means the image took
        if (sent >= image.size()) {
            if (reply.contains("OK")) {
                done = true;
                timeout.stop();
                emit progress(100);
                emit finished(true, QString());
                board->close();
            }
            return;  // still checking; a board that rejects the image hangs up
        }
        reply.clear();
        sendChunk();
    });
    connect(board, &QTcpSocket::disconnected, this, [this] {
        if (!done)
            fail("The board hung up before the update finished");
    });
    sendChunk();
}

void EspOta::sendChunk()
{
    const QByteArray chunk = image.mid(int(sent), kChunk);
    if (chunk.isEmpty())
        return;
    board->write(chunk);
    sent += chunk.size();
    emit progress(int(sent * 100 / image.size()));
    // The board writes to flash between chunks; the last can take a while (it checks the MD5)
    timeout.start(sent >= image.size() ? 60000 : 10000);
}

void EspOta::fail(const QString &message)
{
    if (done)
        return;
    done = true;
    timeout.stop();
    if (board)
        board->abort();
    emit finished(false, message);
}
