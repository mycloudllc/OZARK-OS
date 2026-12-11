#pragma once
// Colours for custom-painted widgets. Dash themes standard widgets with its own style sheet
// (assets/stylesheets), which does not reach QPainter code, so the same palette is mirrored here.
#include <QApplication>
#include <QColor>
#include <QElapsedTimer>
#include <QPalette>
#include <QSettings>

namespace tc {

struct Look {
    bool dark = true;
    QColor bg, panel, line, text, muted, accent, onAccent, green, yellow, red, onFill;

    static const Look &get()
    {
        static Look look;
        static QElapsedTimer age;
        static bool ready = false;
        if (!ready || age.elapsed() > 500) {
            look = compute();
            age.restart();
            ready = true;
        }
        return look;
    }

    static QColor band(const QString &name)
    {
        const Look &l = get();
        return name == "red" ? l.red : name == "yellow" ? l.yellow : l.green;
    }

   private:
    static Look compute()
    {
        Look l;
        QSettings s;  // same organisation and application name as Dash's own session settings
        // Dash starts in dark mode until one is chosen
        l.dark = s.value("Theme/mode", 1).toInt() == 1;
        // The Ozark Remote app's palette (remote/app/lib/ui/theme.dart), as Dash's stylesheets use
        if (l.dark) {
            l.bg = QColor("#121418");
            l.panel = QColor("#1d2026");
            l.line = QColor("#30353d");
            l.text = QColor("#f2f4f7");
            l.muted = QColor("#8b919b");
            l.green = QColor("#3ddc97");
            l.yellow = QColor("#f2a51a");
            l.red = QColor("#f04848");
            l.onFill = QColor("#07150f");
        }
        else {
            l.bg = QColor("#f2f4f7");
            l.panel = QColor("#ffffff");
            l.line = QColor("#d9dee5");
            l.text = QColor("#12161c");
            l.muted = QColor("#6b7380");
            l.green = QColor("#12a86b");
            l.yellow = QColor("#c58a00");
            l.red = QColor("#d93636");
            l.onFill = QColor(255, 255, 255);
        }
        l.accent = qApp->palette().color(QPalette::Base);  // Dash stores its accent colour here
        l.onAccent = l.accent.lightness() > 140 ? QColor(0, 0, 0) : QColor(255, 255, 255);
        return l;
    }
};

}  // namespace tc
