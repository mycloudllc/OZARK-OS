#pragma once

#include <functional>

#include <QCryptographicHash>
#include <QFile>
#include <QObject>
#include <QPointer>
#include <QTimer>
#include <QVariantMap>

class Session;

// An update file sent from the phone in pieces (system.update.upload.*),
// one at a time for the whole radio, over Wi-Fi or Bluetooth (slower: there
// while wireless Android Auto holds the radio's Wi-Fi). Written next to ozark-update's own
// download, then handed to `ozark-update import`, which checks it and stages
// it like a download: Settings > Update on the radio then offers to install
// it. Installing itself stays on the radio, where its warning shows.
class UpdateUpload : public QObject {
    Q_OBJECT

   public:
    using Done = std::function<void(const QVariant &result)>;
    using Fail = std::function<void(const QString &code, const QString &message)>;

    // Raw bytes per piece: base64 of it, in JSON, stays under the 64 KiB message limit
    static constexpr int kChunk = 32 * 1024;
    // Bigger than any Ozark OS update
    static constexpr qint64 kMaxSize = qint64(2) * 1024 * 1024 * 1024;

    explicit UpdateUpload(QObject *parent = nullptr);

    // True for the methods this handles
    static bool handles(const QString &method);
    void call(Session *session, const QString &method, const QVariantMap &params, Done done, Fail fail);
    // The phone went away: drop its unfinished upload
    void session_closed(Session *session);

   private:
    QPointer<Session> owner;
    QFile file;
    QCryptographicHash hash{QCryptographicHash::Sha256};
    QString name;
    qint64 size = 0;
    qint64 received = 0;
    bool importing = false;
    QTimer idle;

    static QString directory();
    void begin(Session *session, const QVariantMap &params, Done done, Fail fail);
    void chunk(Session *session, const QVariantMap &params, Done done, Fail fail);
    void finish(Session *session, Done done, Fail fail);
    void cancel(const QString &why);
};
