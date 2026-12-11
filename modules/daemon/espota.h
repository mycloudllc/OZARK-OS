#pragma once

#include <QByteArray>
#include <QHostAddress>
#include <QObject>
#include <QTcpServer>
#include <QTimer>
#include <QUdpSocket>

class QTcpSocket;

// Sends a firmware image to an ESP32 running ArduinoOTA, as the Arduino core's
// espota.py does: an invitation over UDP (size and MD5, a password challenge
// if the board has one), then the board connects back over TCP and the image
// streams in 1 KB chunks, each acknowledged; "OK" at the end means it took.
class EspOta : public QObject {
    Q_OBJECT
public:
    EspOta(const QString &address, quint16 port, const QByteArray &image, const QString &password,
           QObject *parent = nullptr);
    void start();

signals:
    void progress(int percent);
    void finished(bool ok, const QString &message);

private:
    void invite();
    void onInviteReply();
    void onConnection();
    void sendChunk();
    void fail(const QString &message);

    QHostAddress address;
    quint16 port;
    QByteArray image;
    QByteArray md5;
    QString password;
    QUdpSocket udp;
    QTcpServer server;
    QTcpSocket *board = nullptr;
    QTimer timeout;
    int tries = 0;
    qint64 sent = 0;
    QByteArray reply;
    bool authed = false;
    bool done = false;
};
