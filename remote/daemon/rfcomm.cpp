#include "rfcomm.h"

#include <errno.h>
#include <fcntl.h>
#include <sys/socket.h>
#include <unistd.h>

#include <QDBusAbstractAdaptor>
#include <QDBusConnection>
#include <QDBusMessage>
#include <QDBusPendingCallWatcher>
#include <QDBusServiceWatcher>
#include <QDebug>
#include <QPointer>
#include <QSocketNotifier>

#include "bridge.h"
#include "remoted.h"

const QString ClassicTransport::kUuid = "7a6f0010-5a3b-4c1e-9f2d-0c8e4b1a6d20";

namespace {
const QString kProfilePath = "/org/ozark/Remote1/rfcomm";
// A message bigger than this (with no newline) is dropped, and the phone with it
constexpr int kMaxBuffer = 256 * 1024;

// /org/bluez/hci0/dev_AA_BB_.. -> AA:BB:..
QString address_of(const QString &device)
{
    return device.section('/', -1).mid(4).replace('_', ':');
}

// ---- One phone: the RFCOMM socket BlueZ hands over

class ClassicSession : public Session {
   public:
    ClassicSession(int fd, const QString &device, QObject *parent)
        : Session("classic", address_of(device), parent)
        , device(device)
        , fd(fd)
        , reader(fd, QSocketNotifier::Read)
        , writer(fd, QSocketNotifier::Write)
    {
        ::fcntl(fd, F_SETFL, ::fcntl(fd, F_GETFL) | O_NONBLOCK);
        this->writer.setEnabled(false);
        QObject::connect(&this->reader, &QSocketNotifier::activated, [this] { this->read_all(); });
        QObject::connect(&this->writer, &QSocketNotifier::activated, [this] { this->flush(); });
    }

    ~ClassicSession() override { this->shut(); }

    const QString device;

    void send(const QByteArray &message) override
    {
        if (this->fd < 0)
            return;
        this->out += message;
        this->out += '\n';
        this->flush();
    }

    void close() override
    {
        if (this->fd < 0)
            return;
        this->shut();
        emit closed();
    }

   private:
    int fd;
    QSocketNotifier reader, writer;
    QByteArray in, out;

    void read_all()
    {
        char chunk[16384];
        for (;;) {
            const ssize_t n = ::read(this->fd, chunk, sizeof chunk);
            if (n > 0) {
                this->in.append(chunk, int(n));
                continue;
            }
            if (n < 0 && (errno == EAGAIN || errno == EWOULDBLOCK))
                break;
            if (n < 0 && errno == EINTR)
                continue;
            this->close();  // 0: the phone hung up; < 0: the link failed
            return;
        }
        int end;
        while ((end = this->in.indexOf('\n')) >= 0) {
            const QByteArray message = this->in.left(end).trimmed();
            this->in.remove(0, end + 1);
            if (!message.isEmpty())
                emit received(message);
            if (this->fd < 0)
                return;
        }
        if (this->in.size() > kMaxBuffer) {
            qInfo() << "[classic] Message too long, disconnecting";
            this->close();
        }
    }

    void flush()
    {
        while (!this->out.isEmpty() && this->fd >= 0) {
            const ssize_t n = ::write(this->fd, this->out.constData(), size_t(this->out.size()));
            if (n > 0) {
                this->out.remove(0, int(n));
                continue;
            }
            if (n < 0 && errno == EINTR)
                continue;
            if (n < 0 && (errno == EAGAIN || errno == EWOULDBLOCK))
                break;
            this->close();
            return;
        }
        // Wait for room only while there's something left to send
        if (this->fd >= 0)
            this->writer.setEnabled(!this->out.isEmpty());
    }

    void shut()
    {
        if (this->fd < 0)
            return;
        this->reader.setEnabled(false);
        this->writer.setEnabled(false);
        ::shutdown(this->fd, SHUT_RDWR);
        ::close(this->fd);
        this->fd = -1;
    }
};

// ---- org.bluez.Profile1, which BlueZ calls

class ProfileAdaptor : public QDBusAbstractAdaptor {
    Q_OBJECT
    Q_CLASSINFO("D-Bus Interface", "org.bluez.Profile1")

   public:
    ProfileAdaptor(QObject *object, ClassicTransport *transport) : QDBusAbstractAdaptor(object), transport(transport) {}

   public slots:
    void Release() { this->transport->released(); }
    void NewConnection(const QDBusObjectPath &device, const QDBusUnixFileDescriptor &fd, const QVariantMap &properties)
    {
        this->transport->new_connection(device, fd, properties);
    }
    void RequestDisconnection(const QDBusObjectPath &device) { this->transport->request_disconnection(device); }

   private:
    ClassicTransport *transport;
};
}  // namespace

ClassicTransport::ClassicTransport(Remote &remote, QObject *parent)
    : QObject(parent)
    , remote(remote)
{
    QDBusConnection bus = QDBusConnection::systemBus();
    auto object = new QObject(this);
    new ProfileAdaptor(object, this);
    bus.registerObject(kProfilePath, object);

    // Register again whenever bluetoothd (re)starts
    auto watcher = new QDBusServiceWatcher("org.bluez", bus, QDBusServiceWatcher::WatchForOwnerChange, this);
    connect(watcher, &QDBusServiceWatcher::serviceOwnerChanged, this, [this](const QString &, const QString &, const QString &owner) {
        this->registered = false;
        if (!owner.isEmpty())
            QTimer::singleShot(1000, this, &ClassicTransport::register_profile);
        else
            this->remote.set_transport_state("classic", "waiting for Bluetooth");
    });
    this->retry.setInterval(10000);
    connect(&this->retry, &QTimer::timeout, this, &ClassicTransport::register_profile);
}

void ClassicTransport::start()
{
    this->register_profile();
}

void ClassicTransport::register_profile()
{
    if (this->registered)
        return;
    QDBusConnection bus = QDBusConnection::systemBus();
    QDBusMessage call = QDBusMessage::createMethodCall("org.bluez", "/org/bluez", "org.bluez.ProfileManager1", "RegisterProfile");
    const QVariantMap options{
        {"Name", QStringLiteral("Ozark Remote")},
        {"Role", QStringLiteral("server")},
        // Only phones paired with the radio (and the app pairs with a code on top)
        {"RequireAuthentication", true},
        {"RequireAuthorization", false},
        {"AutoConnect", false},
    };
    call << QVariant::fromValue(QDBusObjectPath(kProfilePath)) << kUuid << options;
    auto w = new QDBusPendingCallWatcher(bus.asyncCall(call, 10000), this);
    connect(w, &QDBusPendingCallWatcher::finished, this, [this](QDBusPendingCallWatcher *w) {
        w->deleteLater();
        if (w->isError()) {
            this->remote.set_transport_state("classic", "registration failed: " + w->error().message());
            this->retry.start();
            return;
        }
        this->registered = true;
        this->retry.stop();
        this->remote.set_transport_state("classic", "ready");
        this->remote.bluetooth_address = this->adapter_address();
    });
}

QString ClassicTransport::adapter_address()
{
    // The first adapter's own address: phones connect to it (sent in "info")
    QDBusMessage call = QDBusMessage::createMethodCall("org.bluez", "/", "org.freedesktop.DBus.ObjectManager", "GetManagedObjects");
    const QDBusMessage reply = QDBusConnection::systemBus().call(call, QDBus::Block, 5000);
    if (reply.type() != QDBusMessage::ReplyMessage)
        return {};
    const QVariantMap objects = Bridge::unwrap(reply.arguments().value(0)).toMap();
    for (auto it = objects.begin(); it != objects.end(); ++it) {
        const QVariantMap adapter = it.value().toMap().value("org.bluez.Adapter1").toMap();
        if (!adapter.isEmpty())
            return adapter.value("Address").toString();
    }
    return {};
}

void ClassicTransport::new_connection(const QDBusObjectPath &device, const QDBusUnixFileDescriptor &fd, const QVariantMap &)
{
    // QDBusUnixFileDescriptor closes its own copy: keep a duplicate
    const int own = fd.isValid() ? ::dup(fd.fileDescriptor()) : -1;
    if (own < 0) {
        qInfo().noquote() << "[classic] No socket from BlueZ for" << device.path();
        return;
    }
    auto session = new ClassicSession(own, device.path(), &this->remote);
    qInfo().noquote() << "[classic] Connected:" << session->peer;
    for (int i = this->sessions.size() - 1; i >= 0; --i) {
        if (this->sessions.at(i).first.isNull())
            this->sessions.removeAt(i);
    }
    this->sessions.append({session, device.path()});
    this->remote.add(session);
}

void ClassicTransport::request_disconnection(const QDBusObjectPath &device)
{
    const auto sessions = this->sessions;
    for (const auto &s : sessions) {
        if (s.first && s.second == device.path())
            s.first->close();
    }
}

void ClassicTransport::released()
{
    qInfo() << "[classic] BlueZ released the profile";
    this->registered = false;
}

#include "rfcomm.moc"
