#include "modules.h"

#include <QDBusArgument>
#include <QDBusConnection>
#include <QDBusInterface>
#include <QDBusReply>
#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QJsonArray>
#include <QJsonDocument>
#include <QRegularExpression>
#include <QSerialPortInfo>
#include <QTimer>
#include <QVersionNumber>

#include "espota.h"

namespace {
// USB bridges and the ESP32's own USB: Silicon Labs CP210x, WCH CH340/CH9102,
// FTDI, Espressif (S2/S3/C3/C6 USB serial/JTAG)
const QList<quint16> kVendors = {0x10C4, 0x1A86, 0x0403, 0x303A};

QDBusConnection bus()
{
    return qEnvironmentVariableIsSet("OZARK_SESSION_BUS") ? QDBusConnection::sessionBus()
                                                          : QDBusConnection::systemBus();
}

QVariantMap to_map(const QVariant &value)
{
    if (value.canConvert<QDBusArgument>())
        return qdbus_cast<QVariantMap>(value.value<QDBusArgument>());
    return value.toMap();
}

// /dev/serial/by-id names survive replugging; fall back to the plain device
QString stable_name(const QSerialPortInfo &port)
{
    const QString real = QFileInfo(port.systemLocation()).canonicalFilePath();
    const QDir dir("/dev/serial/by-id");
    for (const QFileInfo &link : dir.entryInfoList(QDir::System | QDir::Files | QDir::NoDotAndDotDot))
        if (link.canonicalFilePath() == real)
            return link.absoluteFilePath();
    return port.systemLocation();
}

bool newer_than(const QString &bundled, const QString &running)
{
    if (running.isEmpty())
        return true;  // unknown: offer it
    const QVersionNumber a = QVersionNumber::fromString(bundled), b = QVersionNumber::fromString(running);
    if (a.isNull() || b.isNull())
        return bundled != running;
    return a > b;
}
}  // namespace

Modules::Modules(const QString &bundle_dir, QObject *parent)
    : QObject(parent)
    , bundle_dir(bundle_dir)
{
    connect(&finder, &Finder::finished, this, &Modules::on_found);
    load_bundles();
}

// <dir>/<id>/manifest.json:
// {"id": "lighting", "name": "Lighting controller", "version": "3.1.0", "chip": "esp32",
//  "flash": [{"offset": "0x0", "file": "lighting-3.1.0.bin"}],   esptool, over USB
//  "ota": "lighting-3.1.0-app.bin",                              ArduinoOTA, over Wi-Fi
//  "password": "",                                               the board's OTA password
//  "match": {"service": "lighting" | "vehicle", "mdns": "ozark-obd"}}
// A board is listed only when it's recognised as one of these; it's only ever
// written with its own.
void Modules::load_bundles()
{
    bundles.clear();
    const QDir root(bundle_dir);
    for (const QString &sub : root.entryList(QDir::Dirs | QDir::NoDotAndDotDot)) {
        const QDir dir(root.filePath(sub));
        QFile file(dir.filePath("manifest.json"));
        if (!file.open(QIODevice::ReadOnly))
            continue;
        const QJsonObject m = QJsonDocument::fromJson(file.readAll()).object();
        Bundle b;
        b.id = m.value("id").toString(sub);
        b.name = m.value("name").toString(b.id);
        b.version = m.value("version").toString();
        b.chip = m.value("chip").toString("auto");
        b.password = m.value("password").toString();
        b.dir = dir.absolutePath();
        b.match = m.value("match").toObject();
        bool all = true;
        for (const QJsonValue &part : m.value("flash").toArray()) {
            const QString f = part.toObject().value("file").toString();
            all &= !f.isEmpty() && dir.exists(f);
            b.flash.append({part.toObject().value("offset").toString("0x0"), dir.filePath(f)});
        }
        if (!all)
            b.flash.clear();  // an image missing: not for USB
        const QString ota = m.value("ota").toString();
        if (!ota.isEmpty() && dir.exists(ota))
            b.ota = dir.filePath(ota);
        bundles[b.id] = b;
    }
}

QVariantMap Modules::ask(const QString &service, const QString &path, const QString &interface) const
{
    QDBusInterface iface(service, path, interface, bus());
    iface.setTimeout(1500);
    if (!iface.isValid())
        return {};
    const QDBusReply<QVariantMap> reply = iface.call("GetStatus");
    return reply.isValid() ? reply.value() : QVariantMap();
}

void Modules::scan_usb()
{
    // Who has which port open: the lighting controller's and the OBD reader's
    const QVariantMap light = ask("org.ozark.Lighting1", "/org/ozark/Lighting1", "org.ozark.Lighting1");
    const QString light_device = QFileInfo(light.value("device").toString()).canonicalFilePath();
    const QVariantMap obd = to_map(ask("org.ozark.Vehicle1", "/org/ozark/Vehicle1", "org.ozark.Vehicle1").value("obd"));
    const QString obd_link = obd.value("link").toString();

    QMap<QString, Module> found;
    for (const QSerialPortInfo &port : QSerialPortInfo::availablePorts()) {
        const bool esp = (port.hasVendorIdentifier() && kVendors.contains(port.vendorIdentifier())) ||
                         port.description().contains("CP210") || port.description().contains("CH34") ||
                         port.description().contains("JTAG");
        if (!esp)
            continue;
        Module m;
        m.location = stable_name(port);
        m.id = "usb:" + QFileInfo(m.location).fileName();
        m.transport = "usb";
        m.name = "ESP32 board";
        const QString real = QFileInfo(port.systemLocation()).canonicalFilePath();
        auto match = [this](const QString &service) {
            for (const Bundle &b : bundles)
                if (b.match.value("service").toString() == service)
                    return b.id;
            return QString();
        };
        // Only a board that says what it is, itself: the controller
        // ozark-lightd talks to once it has answered with its firmware version
        // (a port it merely has open could be anything), or a reader whose
        // ATI reply names Ozark ("ELM327 v1.5 Ozark OBD 1.2.0"; a plain
        // ELM327's "v1.5" is the chip's, and it isn't ours to write)
        if (!light_device.isEmpty() && real == light_device) {
            m.service = "ozark-lightd.service";
            m.firmware = light.value("firmware").toString();
            if (!m.firmware.isEmpty())
                m.kind = match("lighting");
        } else if (!obd_link.isEmpty() && obd_link.contains(port.portName())) {
            m.service = "ozark-vehicled.service";
            static const QRegularExpression ozark("Ozark\\D*(\\d+(\\.\\d+)+)", QRegularExpression::CaseInsensitiveOption);
            const QRegularExpressionMatch version = ozark.match(obd.value("adapter").toString());
            if (version.hasMatch()) {
                m.firmware = version.captured(1);
                m.kind = match("vehicle");
            }
        }
        fill_in(m);  // one just written, whose service hasn't reconnected yet
        // Any other board isn't listed: not until Ozark OS has a module
        // (modules/firmware/<id>/manifest.json) that recognises it
        if (!bundles.contains(m.kind))
            continue;
        m.name = bundles[m.kind].name;
        found[m.id] = m;
    }
    // Tests: a pty standing in for a board's port
    const QString test_port = qEnvironmentVariable("OZARK_TEST_USB");
    if (!test_port.isEmpty() && QFileInfo::exists(test_port)) {
        Module m;
        m.id = "usb:test";
        m.transport = "usb";
        m.location = test_port;
        m.name = "Lighting controller";
        m.kind = "lighting";
        m.firmware = written.contains(m.id) ? written[m.id].firmware : "3.0.0";
        found[m.id] = m;
    }
    // Keep USB modules being written (the port can vanish while the board resets)
    for (auto it = modules.begin(); it != modules.end(); ++it) {
        if (it->transport == "usb" && it->busy)
            found[it.key()] = *it;
        else if (it->transport == "usb" && found.contains(it.key()))
            found[it.key()].message = it->message;
        else if (it->transport == "wifi")
            found[it.key()] = *it;
    }
    modules = found;
}

void Modules::on_found(const QList<Finder::Board> &boards)
{
    QMap<QString, Module> wifi;
    for (const Finder::Board &board : boards) {
        Module m;
        m.id = "wifi:" + board.address;
        m.transport = "wifi";
        m.location = board.address;
        m.port = board.port;
        m.name = board.name;
        m.firmware = board.txt.value("fw").toString();
        // By the name the module's own firmware gives itself ("ozark-obd-…");
        // a board type (esp32dev) is any ESP32's, not a module's
        for (const Bundle &b : bundles) {
            const QString prefix = b.match.value("mdns").toString();
            if (!prefix.isEmpty() && board.name.startsWith(prefix, Qt::CaseInsensitive)) {
                m.kind = b.id;
                m.name = b.name;
                break;
            }
        }
        fill_in(m);
        if (!bundles.contains(m.kind))
            continue;  // not a module Ozark OS knows: not listed
        wifi[m.id] = m;
    }
    // Drop Wi-Fi boards that went away (not ones being written), keep results
    for (auto it = modules.begin(); it != modules.end();) {
        if (it->transport != "wifi") {
            ++it;
            continue;
        }
        if (it->busy)
            wifi[it.key()] = *it;
        else if (wifi.contains(it.key()))
            wifi[it.key()].message = it->message;
        it = modules.erase(it);
    }
    for (auto it = wifi.begin(); it != wifi.end(); ++it)
        modules[it.key()] = *it;
    emit Changed();
}

QString Modules::newer(const Module &module) const
{
    if (!bundles.contains(module.kind))
        return {};
    const Bundle &b = bundles[module.kind];
    const bool can = module.transport == "usb" ? !b.flash.isEmpty() : !b.ota.isEmpty();
    return can && newer_than(b.version, module.firmware) ? b.version : QString();
}

QVariantList Modules::List() const
{
    QVariantList list;
    for (const Module &m : modules) {
        list.append(QVariantMap{{"id", m.id},
                                {"name", m.name},
                                {"transport", m.transport},
                                {"location", m.location},
                                {"firmware", m.firmware},
                                {"kind", m.kind},
                                {"update", newer(m)},
                                {"busy", m.busy},
                                {"percent", m.percent},
                                {"stage", m.stage},
                                {"message", m.message}});
    }
    return list;
}

QVariantList Modules::Firmware() const
{
    QVariantList list;
    for (const Bundle &b : bundles)
        list.append(QVariantMap{{"id", b.id},
                                {"name", b.name},
                                {"version", b.version},
                                {"chip", b.chip},
                                {"usb", !b.flash.isEmpty()},
                                {"wifi", !b.ota.isEmpty()}});
    return list;
}

void Modules::Scan()
{
    load_bundles();  // a new image may have brought new firmware
    scan_usb();
    emit Changed();
    finder.find();
}

void Modules::Update(const QString &id, const QString &firmware)
{
    if (!modules.contains(id)) {
        emit Finished(id, false, "That module isn't connected any more");
        return;
    }
    Module &m = modules[id];
    if (m.busy)
        return;
    // Only the module's own firmware: a board gets nothing written that
    // isn't for it
    if (!firmware.isEmpty() && firmware != m.kind) {
        emit Finished(id, false, "That firmware isn't for this module");
        return;
    }
    const QString which = m.kind;
    if (!bundles.contains(which)) {
        emit Finished(id, false, "No firmware for this module in this version of Ozark OS");
        return;
    }
    const Bundle b = bundles[which];
    if (m.transport == "usb" && b.flash.isEmpty()) {
        emit Finished(id, false, b.name + ": no full image bundled for USB");
        return;
    }
    if (m.transport == "wifi" && b.ota.isEmpty()) {
        emit Finished(id, false, b.name + ": no OTA image bundled for Wi-Fi");
        return;
    }
    m.busy = true;
    m.message.clear();
    writing[id] = b;
    if (m.transport == "usb")
        flash_usb(m, b);
    else
        flash_wifi(m, b);
}

void Modules::progress(Module &module, int percent, const QString &stage)
{
    if (percent == module.percent && stage == module.stage)
        return;
    module.percent = percent;
    module.stage = stage;
    emit Progress(module.id, percent, stage);
}

// A board's own report wins; what was written fills in what it doesn't say
void Modules::fill_in(Module &m) const
{
    if (!written.contains(m.id))
        return;
    const Module &w = written[m.id];
    if (m.kind.isEmpty()) {
        m.kind = w.kind;
        m.name = w.name;
    }
    if (m.firmware.isEmpty())
        m.firmware = w.firmware;
}

void Modules::finish(const QString &id, bool ok, const QString &message)
{
    if (modules.contains(id)) {
        Module &m = modules[id];
        m.busy = false;
        m.percent = ok ? 100 : m.percent;
        m.stage.clear();
        m.message = ok ? "Updated" : message;
        if (ok && writing.contains(id)) {
            const Bundle &b = writing[id];
            m.kind = b.id;
            m.name = b.name;
            m.firmware = b.version;
            written[id] = m;
        }
    }
    writing.remove(id);
    emit Finished(id, ok, message);
    emit Changed();
    // Read the versions again once the board (and its service) are back
    QTimer::singleShot(ok ? 6000 : 2000, this, &Modules::Scan);
}

// esptool, as on a PC; the service holding the port is stopped meanwhile.
// OZARK_ESPTOOL replaces the command (tests).
void Modules::flash_usb(Module &module, const Bundle &bundle)
{
    const QString id = module.id;
    const QString service = module.service;
    progress(module, 0, "Connecting");
    if (!service.isEmpty())
        QProcess::execute("systemctl", {"stop", service});

    QStringList command = qEnvironmentVariable("OZARK_ESPTOOL", "python3 -m esptool").split(' ', Qt::SkipEmptyParts);
    const QString program = command.takeFirst();
    QStringList args = command;
    args << "--chip" << bundle.chip << "--port" << QFileInfo(module.location).canonicalFilePath() << "--baud"
         << "460800" << "--before" << "default_reset" << "--after" << "hard_reset" << "write_flash" << "-z";
    for (const auto &part : bundle.flash)
        args << part.first << part.second;

    auto process = new QProcess(this);
    process->setProcessChannelMode(QProcess::MergedChannels);
    auto buffer = std::make_shared<QByteArray>();
    auto last = std::make_shared<QString>();
    auto file_index = std::make_shared<int>(0);
    const int files = bundle.flash.size();
    const QString version = bundle.version, kind = bundle.id;
    connect(process, &QProcess::readyRead, this, [=] {
        buffer->append(process->readAll());
        // esptool rewrites its progress line with \r
        const QList<QByteArray> lines = buffer->split('\n').join('\r').split('\r');
        *buffer = lines.last();
        static const QRegularExpression percent(R"(\((\d+) ?%\))");
        for (int i = 0; i + 1 < lines.size(); i++) {
            const QString line = QString::fromUtf8(lines[i]).trimmed();
            if (line.isEmpty() || !modules.contains(id))
                continue;
            *last = line;
            Module &m = modules[id];
            if (line.startsWith("Connecting"))
                progress(m, 0, "Connecting");
            else if (line.contains("Erasing") || line.startsWith("Compressed"))
                progress(m, m.percent, "Erasing");
            else if (line.startsWith("Wrote "))
                *file_index = std::min(*file_index + 1, files);
            const auto found = percent.match(line);
            if (found.hasMatch() && line.startsWith("Writing"))
                progress(m, std::min(99, (*file_index * 100 + found.captured(1).toInt()) / std::max(1, files)),
                         "Writing");
            if (line.contains("Hash of data verified"))
                progress(m, std::min(99, (*file_index) * 100 / std::max(1, files)), "Verifying");
        }
    });
    connect(process, QOverload<int, QProcess::ExitStatus>::of(&QProcess::finished), this,
            [=](int code, QProcess::ExitStatus status) {
                if (!service.isEmpty())
                    QProcess::execute("systemctl", {"start", service});
                const bool ok = status == QProcess::NormalExit && code == 0;
                if (ok && modules.contains(id)) {
                    modules[id].firmware = version;
                    modules[id].kind = kind;
                }
                finish(id, ok, ok ? QString() : (last->isEmpty() ? "esptool failed" : *last));
                process->deleteLater();
            });
    connect(process, &QProcess::errorOccurred, this, [=](QProcess::ProcessError error) {
        if (error != QProcess::FailedToStart)
            return;
        if (!service.isEmpty())
            QProcess::execute("systemctl", {"start", service});
        finish(id, false, "esptool isn't installed");
        process->deleteLater();
    });
    process->start(program, args);
}

void Modules::flash_wifi(Module &module, const Bundle &bundle)
{
    QFile file(bundle.ota);
    if (!file.open(QIODevice::ReadOnly)) {
        finish(module.id, false, "Couldn't read " + QFileInfo(bundle.ota).fileName());
        return;
    }
    const QString id = module.id;
    const QString version = bundle.version, kind = bundle.id;
    progress(module, 0, "Connecting");
    auto ota = new EspOta(module.location, module.port, file.readAll(), bundle.password, this);
    connect(ota, &EspOta::progress, this, [=](int percent) {
        if (modules.contains(id))
            progress(modules[id], std::min(99, percent), "Writing");
    });
    connect(ota, &EspOta::finished, this, [=](bool ok, const QString &message) {
        if (ok && modules.contains(id)) {
            modules[id].firmware = version;
            modules[id].kind = kind;
        }
        finish(id, ok, message);
        ota->deleteLater();
    });
    ota->start();
}
