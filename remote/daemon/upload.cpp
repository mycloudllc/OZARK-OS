#include "upload.h"

#include <QDebug>
#include <QDir>
#include <QFileInfo>
#include <QProcess>
#include <QStorageInfo>

#include "remoted.h"

namespace {
// An upload nobody sends to for this long is dropped
constexpr int kIdleMs = 60 * 1000;
// Room to leave on the data partition besides the file
constexpr qint64 kSpareBytes = 64 * 1024 * 1024;
}  // namespace

UpdateUpload::UpdateUpload(QObject *parent)
    : QObject(parent)
{
    this->idle.setSingleShot(true);
    connect(&this->idle, &QTimer::timeout, this, [this] { this->cancel("nothing sent for a minute"); });
}

bool UpdateUpload::handles(const QString &method)
{
    return method == "system.update.upload.begin" || method == "system.update.upload.chunk" ||
           method == "system.update.upload.finish" || method == "system.update.upload.cancel";
}

// Where ozark-update keeps its download: the data partition when it's mounted
QString UpdateUpload::directory()
{
    const QString dir = QStorageInfo("/data").rootPath() == "/data" ? "/data/ozark-update" : "/var/lib/ozark-update";
    QDir().mkpath(dir);
    return dir;
}

void UpdateUpload::call(Session *session, const QString &method, const QVariantMap &params, Done done, Fail fail)
{
    if (method == "system.update.upload.begin")
        this->begin(session, params, done, fail);
    else if (method == "system.update.upload.chunk")
        this->chunk(session, params, done, fail);
    else if (method == "system.update.upload.finish")
        this->finish(session, done, fail);
    else {
        if (this->owner == session && !this->importing)
            this->cancel("cancelled from the phone");
        done(QVariantMap{{"ok", true}});
    }
}

void UpdateUpload::session_closed(Session *session)
{
    if (this->owner == session && !this->importing)
        this->cancel("the phone disconnected");
}

void UpdateUpload::begin(Session *session, const QVariantMap &params, Done done, Fail fail)
{
    if (session->transport != "wifi") {
        fail("unavailable", "Send update files over the radio's Wi-Fi: Bluetooth is too slow for them");
        return;
    }
    if (this->importing || (this->owner && this->owner != session)) {
        fail("busy", "Another update file is being sent to the radio");
        return;
    }
    // A new begin from the same phone starts over
    if (this->owner == session)
        this->cancel("started again");

    const QString name = QFileInfo(params.value("name").toString()).fileName().left(128);
    const qint64 size = params.value("size").toLongLong();
    if (!name.endsWith(".swu", Qt::CaseInsensitive)) {
        fail("bad_params", "Ozark OS update files end in .swu");
        return;
    }
    if (size <= 0 || size > kMaxSize) {
        fail("bad_params", "size: the file's size in bytes, up to 2 GB");
        return;
    }
    const QString dir = directory();
    const QStorageInfo storage(dir);
    if (storage.bytesAvailable() < size + kSpareBytes) {
        fail("failed", QString("Not enough room on the radio (%1 MB free)").arg(storage.bytesAvailable() / 1048576));
        return;
    }
    this->file.setFileName(dir + "/upload.part");
    if (!this->file.open(QFile::WriteOnly | QFile::Truncate)) {
        fail("failed", "Can't write the file on the radio: " + this->file.errorString());
        return;
    }
    this->owner = session;
    this->name = name;
    this->size = size;
    this->received = 0;
    this->hash.reset();
    this->idle.start(kIdleMs);
    qInfo().noquote() << "[update] Receiving" << name << size << "bytes";
    done(QVariantMap{{"chunk", kChunk}, {"max_chunk", kChunk}});
}

void UpdateUpload::chunk(Session *session, const QVariantMap &params, Done done, Fail fail)
{
    if (this->owner != session || !this->file.isOpen()) {
        fail("no_upload", "Start with system.update.upload.begin");
        return;
    }
    const qint64 offset = params.value("offset").toLongLong();
    const QByteArray data = QByteArray::fromBase64(params.value("data").toString().toLatin1());
    if (offset != this->received) {
        fail("bad_params", QString("offset: expected %1").arg(this->received));
        return;
    }
    if (data.isEmpty() || data.size() > kChunk || this->received + data.size() > this->size) {
        fail("bad_params", QString("data: 1 to %1 bytes (base64), no more than the size given").arg(kChunk));
        return;
    }
    if (this->file.write(data) != data.size()) {
        const QString why = this->file.errorString();
        this->cancel("write failed");
        fail("failed", "Writing on the radio failed: " + why);
        return;
    }
    this->hash.addData(data);
    this->received += data.size();
    this->idle.start(kIdleMs);
    done(QVariantMap{{"received", this->received}});
}

void UpdateUpload::finish(Session *session, Done done, Fail fail)
{
    if (this->owner != session || !this->file.isOpen()) {
        fail("no_upload", "Start with system.update.upload.begin");
        return;
    }
    if (this->received != this->size) {
        fail("bad_params", QString("Only %1 of %2 bytes arrived").arg(this->received).arg(this->size));
        return;
    }
    this->idle.stop();
    this->file.flush();
    this->file.close();
    const QString sha256 = QString::fromLatin1(this->hash.result().toHex());
    const QString path = this->file.fileName();
    this->importing = true;
    qInfo().noquote() << "[update] Received" << this->name << "sha256" << sha256;

    // ozark-update checks it's an update for this radio, newer than what runs, and stages it
    auto process = new QProcess(this);
    process->setProgram("ozark-update");
    process->setArguments({"import", path, this->name});
    connect(process, QOverload<int, QProcess::ExitStatus>::of(&QProcess::finished), this,
            [this, process, done, fail, sha256, path](int code, QProcess::ExitStatus status) {
        process->deleteLater();
        this->importing = false;
        this->owner = nullptr;
        if (status != QProcess::NormalExit || code != 0) {
            QFile::remove(path);
            const QString err = QString::fromUtf8(process->readAllStandardError()).trimmed().section('\n', -1);
            qInfo().noquote() << "[update] Not staged:" << err;
            fail("failed", err.isEmpty() ? "The radio couldn't use this file" : err);
            return;
        }
        QVariantMap result{{"sha256", sha256}};
        for (const QString &line : QString::fromUtf8(process->readAllStandardOutput()).split('\n', Qt::SkipEmptyParts)) {
            const int eq = line.indexOf('=');
            if (eq > 0)
                result.insert(line.left(eq), line.mid(eq + 1));
        }
        qInfo().noquote() << "[update] Staged version" << result.value("version").toString();
        done(result);
    });
    connect(process, &QProcess::errorOccurred, this, [this, process, fail, path](QProcess::ProcessError e) {
        if (e != QProcess::FailedToStart)
            return;
        process->deleteLater();
        this->importing = false;
        this->owner = nullptr;
        QFile::remove(path);
        fail("unavailable", "ozark-update isn't installed");
    });
    // Reading a big file's sw-description is quick; leave room for a slow card
    QTimer::singleShot(120000, process, [process] { process->kill(); });
    process->start();
}

void UpdateUpload::cancel(const QString &why)
{
    this->idle.stop();
    if (this->file.isOpen())
        this->file.close();
    if (!this->file.fileName().isEmpty())
        QFile::remove(this->file.fileName());
    if (this->owner)
        qInfo().noquote() << "[update] Dropped" << this->name << QString("(%1)").arg(why);
    this->owner = nullptr;
    this->received = 0;
}
