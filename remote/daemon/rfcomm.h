#pragma once

#include <QDBusObjectPath>
#include <QDBusUnixFileDescriptor>
#include <QList>
#include <QObject>
#include <QPair>
#include <QPointer>
#include <QTimer>
#include <QVariantMap>

class Remote;
class Session;

// Phones over Bluetooth Classic (BR/EDR): an RFCOMM channel, registered with
// BlueZ as a profile (org.bluez.ProfileManager1) under
//   7a6f0010-5a3b-4c1e-9f2d-0c8e4b1a6d20
// so the app finds it by that UUID (SDP). Android only: iPhones don't let apps
// use Bluetooth Classic serial. Faster than Bluetooth LE (EDR), which matters
// for update files while wireless Android Auto has the radio's Wi-Fi.
// The phone must be paired with the radio (Settings > Bluetooth); the app
// then pairs with a code as over Wi-Fi and Bluetooth LE.
// A stream: each JSON message ends with a newline. Any number of phones.
class ClassicTransport : public QObject {
    Q_OBJECT

   public:
    static const QString kUuid;

    ClassicTransport(Remote &remote, QObject *parent = nullptr);
    void start();

    // From BlueZ, through the profile object
    void new_connection(const QDBusObjectPath &device, const QDBusUnixFileDescriptor &fd, const QVariantMap &properties);
    void request_disconnection(const QDBusObjectPath &device);
    void released();

   private:
    Remote &remote;
    bool registered = false;
    QTimer retry;
    // Phones connected, with their BlueZ device path
    QList<QPair<QPointer<Session>, QString>> sessions;

    void register_profile();
    QString adapter_address();
};
