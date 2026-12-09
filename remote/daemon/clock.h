// The radio's date, time and time zone, from the phone app (system.time.set).
// Ozark heads have no battery-backed clock: without internet they start from
// the time saved at the last shutdown, and the image ships with UTC. The app
// sends the phone's time and time zone each time it connects.
#pragma once

#include <functional>

#include <QString>
#include <QVariantMap>

struct ClockPaths {
    QString zoneinfo = "/usr/share/zoneinfo";
    // /etc/localtime points here: /etc/ozark is kept on the data partition,
    // so the zone survives restarts and updates (see ozark-image.bb)
    QString localtime = "/etc/ozark/localtime";
    // systemd-timesyncd's flag: network time is keeping the clock right
    QString synchronized = "/run/systemd/timesync/synchronized";
};

class Clock {
   public:
    using NowMs = std::function<qint64()>;
    using SetMs = std::function<bool(qint64 ms, QString *error)>;

    explicit Clock(ClockPaths paths = ClockPaths(), NowMs now = nullptr, SetMs set = nullptr);

    // time_ms: the phone's Unix time in ms (0: leave the clock), timezone:
    // an IANA name like "America/Chicago" (empty: leave it). Returns
    // {clock: set|ok|network|kept, offset_ms, timezone, timezone_changed},
    // or {error, message} for a bad zone.
    QVariantMap set(qint64 time_ms, const QString &timezone);

    // The zone /etc/localtime points at now ("UTC" if none)
    QString timezone() const;

    // Smallest difference worth changing the clock for
    static constexpr qint64 kToleranceMs = 2000;

   private:
    bool valid_zone(const QString &zone) const;

    ClockPaths paths;
    NowMs now;
    SetMs set_clock;
};
