#include "clock.h"

#include <cerrno>
#include <cstring>
#include <ctime>

#include <QDateTime>
#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QRegularExpression>

Clock::Clock(ClockPaths paths, NowMs now, SetMs set)
    : paths(std::move(paths))
    , now(now ? std::move(now) : NowMs([] { return QDateTime::currentMSecsSinceEpoch(); }))
    , set_clock(set ? std::move(set) : SetMs([](qint64 ms, QString *error) {
          timespec ts {};
          ts.tv_sec = time_t(ms / 1000);
          ts.tv_nsec = long(ms % 1000) * 1000000;
          if (clock_settime(CLOCK_REALTIME, &ts) == 0)
              return true;
          *error = QString::fromLocal8Bit(strerror(errno));
          return false;
      }))
{
}

// "America/Chicago", "UTC", "America/Argentina/Buenos_Aires": names of files
// under zoneinfo, nothing that could climb out of it
bool Clock::valid_zone(const QString &zone) const
{
    static const QRegularExpression name("^[A-Za-z][A-Za-z0-9_+-]*(/[A-Za-z0-9_+-]+)*$");
    if (zone.size() > 64 || !name.match(zone).hasMatch())
        return false;
    const QFileInfo file(paths.zoneinfo + "/" + zone);
    return file.isFile() && file.size() > 0;
}

QString Clock::timezone() const
{
    const QString target = QFile::symLinkTarget(paths.localtime);
    const QString prefix = QDir::cleanPath(paths.zoneinfo) + "/";
    return target.startsWith(prefix) ? target.mid(prefix.size()) : QString("UTC");
}

QVariantMap Clock::set(qint64 time_ms, const QString &zone)
{
    QVariantMap result;

    // Time zone first: it doesn't change the clock, only how it's shown
    bool zone_changed = false;
    if (!zone.isEmpty() && zone != timezone()) {
        if (!valid_zone(zone))
            return {{"error", "bad_params"}, {"message", QString("Unknown time zone %1").arg(zone)}};
        // Replace the link in one step (rename over it), so a reader never
        // finds it missing
        const QString temp = paths.localtime + ".new";
        QFile::remove(temp);
        if (!QFile::link(QDir::cleanPath(paths.zoneinfo) + "/" + zone, temp) ||
            std::rename(QFile::encodeName(temp).constData(), QFile::encodeName(paths.localtime).constData()) != 0) {
            QFile::remove(temp);
            return {{"error", "failed"}, {"message", QString("Couldn't set the time zone to %1").arg(zone)}};
        }
        zone_changed = true;
    }
    result["timezone"] = timezone();
    result["timezone_changed"] = zone_changed;

    if (time_ms <= 0) {
        result["clock"] = "kept";
        return result;
    }
    const qint64 offset = time_ms - now();
    result["offset_ms"] = offset;
    if (QFile::exists(paths.synchronized)) {
        // Network time is better than a phone's word, and timesyncd would
        // only undo it
        result["clock"] = "network";
    } else if (qAbs(offset) < kToleranceMs) {
        result["clock"] = "ok";
    } else {
        QString error;
        if (!set_clock(time_ms, &error))
            return {{"error", "failed"}, {"message", QString("Couldn't set the clock: %1").arg(error)}};
        result["clock"] = "set";
    }
    return result;
}
