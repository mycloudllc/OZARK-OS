#include "trailcommand.hpp"

#include "main_widget.hpp"

TrailCommand::~TrailCommand()
{
    delete main_;  // also removes the tab from the page
}

QList<QWidget *> TrailCommand::widgets()
{
    start();
    QList<QWidget *> tabs;
    if (main_) tabs.append(main_);
    return tabs;
}

// Unloaded from the Accessories page (its settings): the tab goes with it
void TrailCommand::remove_widget(int)
{
    main_.clear();
}

void TrailCommand::start()
{
    if (main_) return;
    main_ = new tc::Main;

    // As a vehicle plugin its settings were under Vehicle/: carry the hub over once
    if (!settings.contains("TrailCommand/host")) {
        QSettings old(qApp->organizationName(), "plugins");
        old.beginGroup("Vehicle");
        old.beginGroup("TrailCommand");
        for (const QString &key : old.childKeys())
            settings.setValue("TrailCommand/" + key, old.value(key));
        settings.sync();
    }

    // saved connection (Dash keeps plugin settings in its own settings file)
    tc::Hub hub;
    hub.host = settings.value("TrailCommand/host").toString();
    hub.port = settings.value("TrailCommand/port", 8080).toInt();
    hub.https = settings.value("TrailCommand/https", false).toBool();
    hub.trustCertificate = settings.value("TrailCommand/trust", false).toBool();
    main_->rememberPin = settings.value("TrailCommand/remember_pin", false).toBool();
    if (main_->rememberPin) hub.pin = settings.value("TrailCommand/pin").toString();

    main_->persist = [this](const tc::Hub &h, bool remember) {
        settings.setValue("TrailCommand/host", h.host);
        settings.setValue("TrailCommand/port", h.port);
        settings.setValue("TrailCommand/https", h.https);
        settings.setValue("TrailCommand/trust", h.trustCertificate);
        settings.setValue("TrailCommand/remember_pin", remember);
        if (remember) settings.setValue("TrailCommand/pin", h.pin);
        else settings.remove("TrailCommand/pin");
        settings.sync();
    };
    main_->client()->setHub(hub);
}
