#include <QCoreApplication>
#include <QDBusConnection>
#include <cstdio>

#include "modules.h"

int main(int argc, char *argv[])
{
    QCoreApplication app(argc, argv);
    app.setApplicationName("ozark-modulesd");

    // OZARK_MODULES_DIR: the bundled firmware (tests point it elsewhere)
    Modules modules(qEnvironmentVariable("OZARK_MODULES_DIR", "/usr/share/ozark/modules"));
    QDBusConnection bus = qEnvironmentVariableIsSet("OZARK_SESSION_BUS") ? QDBusConnection::sessionBus()
                                                                         : QDBusConnection::systemBus();
    if (!bus.registerObject("/org/ozark/Modules1", &modules, QDBusConnection::ExportScriptableContents) ||
        !bus.registerService("org.ozark.Modules1")) {
        std::fprintf(stderr, "ozark-modulesd: can't register org.ozark.Modules1 on the bus\n");
        return 1;
    }
    modules.Scan();
    return app.exec();
}
