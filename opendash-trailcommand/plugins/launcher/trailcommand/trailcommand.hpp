#pragma once

#include <QObject>
#include <QPointer>

#include "plugins/launcher_plugin.hpp"

namespace tc { class Main; }

// OpenDash launcher plugin: adds a "TrailCommand" tab to the Accessories page
// (Dash's launcher). It was a vehicle plugin before; the saved hub moves over.
class TrailCommand : public QObject, LauncherPlugin {
    Q_OBJECT
    Q_PLUGIN_METADATA(IID LauncherPlugin_iid FILE "trailcommand.json")
    Q_INTERFACES(LauncherPlugin)

   public:
    TrailCommand() = default;
    ~TrailCommand();
    QList<QWidget *> widgets() override;
    void remove_widget(int idx) override;

   private:
    void start();
    QPointer<tc::Main> main_;  // the page also owns the tab, so only delete it if it is still alive
};
