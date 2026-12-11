#pragma once

#include <QtWidgets>

#include "plugins/launcher_plugin.hpp"

// Lighting: launcher tab for all three zones (interior front and rear, and
// exterior: F, R, E), on the truck.
class InteriorLighting : public QObject, LauncherPlugin {
    Q_OBJECT
    Q_PLUGIN_METADATA(IID LauncherPlugin_iid FILE "interior_lighting.json")
    Q_INTERFACES(LauncherPlugin)

   public:
    InteriorLighting() { this->settings.beginGroup("InteriorLighting"); }
    QList<QWidget *> widgets() override;
    void remove_widget(int idx) override;
};
