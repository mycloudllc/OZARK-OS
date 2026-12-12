#pragma once

#include <functional>

#include <QtDBus>
#include <QtWidgets>

class Arbiter;
class ColorWheel;
class Switch;

// The truck from above with the zones lit in their colours: interior front
// and rear over the cabin, exterior as a glow around it. Tap one to pick it.
class ZoneTruck : public QWidget {
    Q_OBJECT

   public:
    ZoneTruck(Arbiter &arbiter, const QString &zones, QWidget *parent = nullptr);
    // Zones that are on, in their colour; the index (into zones) picked
    void set_state(const QMap<QString, QColor> &lit, int selected);

   signals:
    void picked(int index);

   protected:
    void paintEvent(QPaintEvent *event) override;
    void mousePressEvent(QMouseEvent *event) override;

   private:
    QRectF body() const;

    Arbiter &arbiter;
    const QString zones;
    QMap<QString, QColor> lit;
    int selected = 0;
};

// A lighting page for some of the lighting controller's zones ('F' interior
// front, 'R' interior rear, 'E' exterior): the truck with the zones lit and a
// list with on/off, then the chosen zone's colours, pattern, brightness and
// speed. Talks to ozark-lightd (org.ozark.Lighting1 on the system bus),
// which finds the controller itself; its port and strip setup are in Dash's
// Settings > Lighting. Used by the Lighting (F, R, E) and Exterior
// Lighting (E) plugins.
class LightingWidget : public QWidget {
    Q_OBJECT

   public:
    LightingWidget(Arbiter &arbiter, const QString &title, const QString &zones, QWidget *parent = nullptr);

   protected:
    void showEvent(QShowEvent *event) override;

   private slots:
    void on_look_changed(const QDBusMessage &message);

   private:
    void build_ui();
    QLayout *row(const QString &label, QWidget *control);

    // Calls ozark-lightd without blocking the UI; done gets the reply if it succeeded
    void call(const QString &path, const QString &interface, const QString &method, const QVariantList &args = {},
              std::function<void(const QDBusMessage &)> done = nullptr);

    QString zone_path(QChar zone) const;
    QStringList targets() const;
    void set_target(int target);
    void fetch();
    void load_controls();
    void set_look(const QVariantMap &changes);
    void select_color(int which);
    void show_swatch(int which, const QColor &color);
    void reveal_pattern();
    void show_zones();
    void set_power(int index, bool on);

    Arbiter &arbiter;
    const QString zones;              // e.g. "FR" or "E"
    QMap<QString, QVariantMap> looks;  // zone -> look, as ozark-lightd last reported it
    int target = 0;                   // index into zones: the zone being edited
    QMap<QString, int> last_on;       // zone -> its last pattern that wasn't Off
    bool loading = false;

    struct ZoneRow {
        QPushButton *button;
        QLabel *dot;
        QLabel *pattern;
        Switch *power;
    };
    QList<ZoneRow> rows;
    ZoneTruck *truck;
    QLabel *title;
    QButtonGroup *pattern_group;
    QScrollArea *pattern_scroll;
    ColorWheel *wheel;
    QPushButton *swatches[3];  // "Color", "Color 2", "Background": which one the wheel edits
    int editing = 0;
    QColor swatch_colors[3];   // as last drawn
    QTimer *send_timer;        // limits wheel drags to ~20 updates a second
    QElapsedTimer wheel_released;  // since the finger last left the wheel
    QSlider *speed_slider;
    QSlider *brightness_slider;
};
