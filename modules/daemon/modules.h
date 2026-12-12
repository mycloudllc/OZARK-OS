#pragma once

// ozark-modulesd: updates the ESP32 boards connected to the head unit
// (org.ozark.Modules1 on the system bus).
//
// Modules are found on USB (a serial port from an ESP32's USB bridge or its
// own USB) and on Wi-Fi (boards running ArduinoOTA, found over mDNS). Each is
// matched with the firmware bundled in Ozark OS (/usr/share/ozark/modules/<id>/
// manifest.json and its image files): the lighting controller by the port
// ozark-lightd has open, the OBD reader by ozark-vehicled's, a Wi-Fi board by
// its mDNS name. USB boards are written with esptool (ozark-lightd or
// ozark-vehicled stopped meanwhile, as they hold the port); Wi-Fi boards with
// the ArduinoOTA protocol.

#include <QDBusContext>
#include <QJsonObject>
#include <QMap>
#include <QObject>
#include <QProcess>
#include <QVariantList>

#include "finder.h"

class Modules : public QObject, protected QDBusContext {
    Q_OBJECT
    Q_CLASSINFO("D-Bus Interface", "org.ozark.Modules1")

public:
    explicit Modules(const QString &bundle_dir, QObject *parent = nullptr);

public slots:
    // Each module: id, name, transport ("usb" or "wifi"), location (port or
    // address), firmware (its version, "" if unknown), kind (the bundled
    // firmware it runs, "" if unknown), update (the bundled version newer than
    // firmware, ""), busy, percent, stage, message (the last update's result)
    Q_SCRIPTABLE QVariantList List() const;
    // The bundled firmware: id, name, version, chip, usb (has a full image),
    // wifi (has an OTA image)
    Q_SCRIPTABLE QVariantList Firmware() const;
    // Look again: USB ports now, Wi-Fi in about 3 s; Changed() when done
    Q_SCRIPTABLE void Scan();
    // A Wi-Fi board that mDNS doesn't find, by address ("192.168.4.20" or
    // "192.168.4.20:3232")
    Q_SCRIPTABLE void AddAddress(const QString &address);
    // Write bundled firmware to a module; firmware "" means the one it runs
    // (kind). Progress() as it goes, Finished() at the end.
    Q_SCRIPTABLE void Update(const QString &id, const QString &firmware);

signals:
    Q_SCRIPTABLE void Changed();
    Q_SCRIPTABLE void Progress(const QString &id, int percent, const QString &stage);
    Q_SCRIPTABLE void Finished(const QString &id, bool ok, const QString &message);

private:
    struct Module {
        QString id, name, transport, location;
        QString firmware, kind;
        QString service;  // the systemd unit holding its port (USB), stopped while writing
        quint16 port = 3232;
        bool busy = false;
        int percent = 0;
        QString stage, message;
    };
    struct Bundle {
        QString id, name, version, chip, password, dir;
        QList<QPair<QString, QString>> flash;  // offset, file: the full image for esptool
        QString ota;                            // the app image for ArduinoOTA
        QJsonObject match;
    };

    void load_bundles();
    void scan_usb();
    void on_found(const QList<Finder::Board> &boards);
    QVariantMap ask(const QString &service, const QString &path, const QString &interface) const;
    QString newer(const Module &module) const;
    void progress(Module &module, int percent, const QString &stage);
    void finish(const QString &id, bool ok, const QString &message);
    void flash_usb(Module &module, const Bundle &bundle);
    void flash_wifi(Module &module, const Bundle &bundle);

    QString bundle_dir;
    QMap<QString, Bundle> bundles;
    QMap<QString, Module> modules;       // id -> module
    QMap<QString, Module> manual;        // Wi-Fi boards added by address
    // What was last written to each module: stands in for what a board doesn't
    // report yet (a USB board whose service hasn't reconnected, a Wi-Fi board
    // without a version in its mDNS record). id -> kind, name, firmware
    QMap<QString, Module> written;
    QMap<QString, Bundle> writing;       // id -> the firmware being written now
    void fill_in(Module &m) const;
    Finder finder;
};
