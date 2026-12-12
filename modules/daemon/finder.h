#pragma once

#include <QHostAddress>
#include <QMap>
#include <QObject>
#include <QTimer>
#include <QUdpSocket>
#include <QVariantMap>

// Finds ESP32 boards on the head unit's networks (hotspot, Ethernet) that take
// updates over Wi-Fi: the Arduino core's ArduinoOTA announces each as
// "<hostname>._arduino._tcp" over mDNS, with its port (3232) and TXT records
// (board=..., and fw=<version> from Ozark firmware that adds it).
class Finder : public QObject {
    Q_OBJECT
public:
    struct Board {
        QString address;
        QString name;  // the mDNS hostname, e.g. "ozark-obd"
        quint16 port = 3232;
        QVariantMap txt;
    };

    explicit Finder(QObject *parent = nullptr);
    void find();  // finished() follows, about 2.5 s later

signals:
    void finished(const QList<Finder::Board> &boards);

private:
    void query();
    void onReadyRead();

    QUdpSocket socket;
    QTimer timer;
    QTimer repeat;  // a second query, for answers lost on Wi-Fi
    QMap<QString, Board> found;  // address -> board
};
