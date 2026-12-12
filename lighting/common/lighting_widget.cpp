#include "app/arbiter.hpp"
#include "app/md3.hpp"
#include "app/session.hpp"
#include "app/widgets/dialog.hpp"
#include "app/widgets/switch.hpp"

#include "color_wheel.hpp"
#include "lighting_widget.hpp"

namespace {
// ozark-lightd on the system bus
const char *kService = "org.ozark.Lighting1";
const char *kPath = "/org/ozark/Lighting1";
const char *kZoneInterface = "org.ozark.Lighting1.Zone";

// The patterns the chips offer, with the firmware's ids (../PROTOCOL.md).
struct PatternInfo {
    const char *name;
    int id;
};
const PatternInfo kPatterns[] = {{"Off", 0},       {"Solid", 1},     {"Rainbow", 2},   {"Chase", 3},
                                 {"Breathe", 4},   {"Gradient", 5},  {"Twinkle", 6},   {"Comet", 7},
                                 {"VU Meter", 8},  {"Spectrum", 9},  {"Beat Pulse", 10}, {"Fire", 11},
                                 {"Sparkle", 12},  {"Scanner", 13},  {"Wipe", 14},     {"Wave", 15},
                                 {"Fade", 16},     {"Strobe", 17},   {"Theater", 18},  {"Rainbow Runner", 19},
                                 {"Candy Cane", 20}};
constexpr int kOff = 0, kSolid = 1;

QString pattern_name(int id)
{
    for (const auto &p : kPatterns)
        if (p.id == id)
            return p.name;
    return "Solid";
}

// Look keys of the colours, in swatch order. Background fills the LEDs a
// pattern leaves dark
constexpr int kColors = 3;
const char *kColorKeys[kColors] = {"color", "color2", "background"};
const int kEchoQuietMs = 500;  // after a wheel drag, ignore echoes of the colour this long

QString zone_name(QChar zone)
{
    switch (zone.toLatin1()) {
        case 'F': return "Front";
        case 'R': return "Rear";
        default: return "Exterior";
    }
}

// Nested maps arrive from D-Bus as QDBusArgument, not QVariantMap
QVariantMap to_map(const QVariant &value)
{
    if (value.userType() == qMetaTypeId<QDBusArgument>())
        return qdbus_cast<QVariantMap>(value.value<QDBusArgument>());
    return value.toMap();
}
}  // namespace

LightingWidget::LightingWidget(Arbiter &arbiter, const QString &title, const QString &zones, QWidget *parent)
    : QWidget(parent)
    , arbiter(arbiter)
    , zones(zones)
{
    this->setObjectName(title);  // launcher uses this as the tab title
    this->build_ui();

    QDBusConnection bus = QDBusConnection::systemBus();
    bus.connect(kService, QString(), kZoneInterface, "LookChanged", this, SLOT(on_look_changed(QDBusMessage)));

    // Catch up whenever ozark-lightd (re)starts
    auto watcher = new QDBusServiceWatcher(kService, bus, QDBusServiceWatcher::WatchForOwnerChange, this);
    connect(watcher, &QDBusServiceWatcher::serviceRegistered, this, [this] { this->fetch(); });
    this->fetch();
}

void LightingWidget::call(const QString &path, const QString &interface, const QString &method,
                          const QVariantList &args, std::function<void(const QDBusMessage &)> done)
{
    QDBusMessage message = QDBusMessage::createMethodCall(kService, path, interface, method);
    message.setArguments(args);
    auto watcher = new QDBusPendingCallWatcher(QDBusConnection::systemBus().asyncCall(message), this);
    connect(watcher, &QDBusPendingCallWatcher::finished, this, [done](QDBusPendingCallWatcher *watcher) {
        const QDBusMessage reply = watcher->reply();
        if (reply.type() == QDBusMessage::ReplyMessage && done)
            done(reply);
        watcher->deleteLater();
    });
}

QString LightingWidget::zone_path(QChar zone) const
{
    return QString("%1/%2").arg(kPath).arg(zone);
}

// Ask ozark-lightd for the current looks
void LightingWidget::fetch()
{
    for (const QChar &zone : this->zones) {
        this->call(this->zone_path(zone), kZoneInterface, "GetLook", {}, [this, zone](const QDBusMessage &reply) {
            this->looks[zone] = to_map(reply.arguments().value(0));
            this->load_controls();
        });
    }
}

// ---------------------------------------------------------------- ui

QLayout *LightingWidget::row(const QString &label, QWidget *control)
{
    auto layout = new QHBoxLayout();
    auto name = new QLabel(label);
    name->setProperty("muted", true);
    name->setFont(this->arbiter.forge().font(11));
    name->setFixedWidth(name->fontMetrics().horizontalAdvance("Brightness") + int(16 * this->arbiter.layout().scale));
    layout->addWidget(name);
    layout->addWidget(control, 1);
    return layout;
}

// LT4: the truck on the left with each zone lit in its colour (tap one), the
// zones listed under it with on/off; the chosen zone's colours, pattern,
// brightness and speed on the right
void LightingWidget::build_ui()
{
    const double scale = this->arbiter.layout().scale;
    const QFont font14 = this->arbiter.forge().font(12);

    auto outer = new QHBoxLayout(this);
    outer->setContentsMargins(0, 0, 0, 0);
    outer->setSpacing(int(12 * scale));  // as between the Accessories page's cards

    // ---- left: the truck and the zone list
    auto left = new QFrame(this);
    left->setProperty("md", "card");
    left->setFixedWidth(int(250 * scale));  // beside the Accessories switcher
    auto left_layout = new QVBoxLayout(left);
    left_layout->setContentsMargins(int(16 * scale), int(16 * scale), int(16 * scale), int(16 * scale));
    left_layout->setSpacing(int(8 * scale));
    this->truck = new ZoneTruck(this->arbiter, this->zones, left);
    connect(this->truck, &ZoneTruck::picked, this, [this](int index) { this->set_target(index); });
    left_layout->addWidget(this->truck, 1);

    for (int i = 0; i < this->zones.size(); ++i) {
        auto row = new QPushButton(left);
        row->setCheckable(true);
        row->setProperty("zone_row", true);
        row->setMinimumHeight(int(64 * scale));
        auto row_layout = new QHBoxLayout(row);
        row_layout->setContentsMargins(int(14 * scale), int(8 * scale), int(12 * scale), int(8 * scale));
        row_layout->setSpacing(int(12 * scale));
        auto dot = new QLabel(row);
        dot->setFixedSize(int(34 * scale), int(34 * scale));
        dot->setAttribute(Qt::WA_TransparentForMouseEvents);
        row_layout->addWidget(dot);
        auto words = new QVBoxLayout();
        words->setSpacing(0);
        auto name = new QLabel(zone_name(this->zones[i]), row);
        QFont bold = this->arbiter.forge().font(11);
        bold.setBold(true);
        name->setFont(bold);
        name->setAttribute(Qt::WA_TransparentForMouseEvents);
        auto pattern = new QLabel(row);
        pattern->setFont(this->arbiter.forge().font(9));
        pattern->setProperty("muted", true);
        pattern->setAttribute(Qt::WA_TransparentForMouseEvents);
        words->addWidget(name);
        words->addWidget(pattern);
        row_layout->addLayout(words, 1);
        auto power = new Switch(row);
        power->scale(scale);
        connect(power, &Switch::stateChanged, this, [this, i](bool on) {
            if (!this->loading)
                this->set_power(i, on);
        });
        row_layout->addWidget(power);
        connect(row, &QPushButton::clicked, this, [this, i] { this->set_target(i); });
        left_layout->addWidget(row);
        this->rows.append({row, dot, pattern, power});
    }
    outer->addWidget(left);

    // ---- right: the chosen zone's look
    auto right = new QFrame(this);
    right->setProperty("md", "card");
    auto content = right;
    auto layout = new QVBoxLayout(content);
    layout->setContentsMargins(int(16 * scale), int(16 * scale), int(16 * scale), int(16 * scale));
    layout->setSpacing(int(10 * scale));

    // the zone's name, and its pattern (a pop-up of them all)
    auto top = new QHBoxLayout();
    top->setSpacing(int(12 * scale));
    auto names = new QVBoxLayout();
    names->setSpacing(int(2 * scale));
    this->title = new QLabel(content);
    QFont title_font = this->arbiter.forge().font(18);
    title_font.setBold(true);
    this->title->setFont(title_font);
    names->addWidget(this->title);
    auto hint = new QLabel("Tap a zone to edit it", content);
    hint->setFont(this->arbiter.forge().font(10));
    hint->setProperty("muted", true);
    names->addWidget(hint);
    top->addLayout(names, 1);
    auto pattern_column = new QVBoxLayout();
    pattern_column->setSpacing(int(4 * scale));
    auto pattern_label = new QLabel("Pattern", content);
    pattern_label->setFont(this->arbiter.forge().font(10));
    pattern_label->setProperty("muted", true);
    pattern_column->addWidget(pattern_label);
    this->pattern_button = new QPushButton(content);
    this->pattern_button->setProperty("md", "chip");
    this->pattern_button->setCheckable(true);
    this->pattern_button->setChecked(true);
    this->pattern_button->setFont(this->arbiter.forge().font(12));
    this->pattern_button->setMinimumSize(int(170 * scale), int(52 * scale));
    connect(this->pattern_button, &QPushButton::clicked, this, [this] {
        this->pattern_button->setChecked(true);  // it's always "on": it shows the pattern
        this->choose_pattern();
    });
    pattern_column->addWidget(this->pattern_button);
    top->addLayout(pattern_column);
    layout->addLayout(top);

    // the wheel, as big as there's room for, beside the colours it edits
    auto middle = new QHBoxLayout();
    middle->setSpacing(int(20 * scale));
    this->wheel = new ColorWheel(content);
    this->wheel->setFixedSize(int(236 * scale), int(236 * scale));
    middle->addWidget(this->wheel);
    auto swatch_column = new QVBoxLayout();
    swatch_column->setSpacing(int(10 * scale));
    swatch_column->addStretch();
    auto swatch_group = new QButtonGroup(this);
    const char *labels[kColors] = {"Colour", "Colour 2", "Background"};
    for (int i = 0; i < kColors; ++i) {
        this->swatches[i] = new QPushButton(labels[i], content);
        this->swatches[i]->setCheckable(true);
        this->swatches[i]->setFont(this->arbiter.forge().font(11));
        this->swatches[i]->setMinimumHeight(int(56 * scale));
        swatch_group->addButton(this->swatches[i], i);
        swatch_column->addWidget(this->swatches[i]);
    }
    swatch_column->addStretch();
    this->swatches[0]->setChecked(true);
    connect(swatch_group, &QButtonGroup::idClicked, this, [this](int id) { this->select_color(id); });
    middle->addLayout(swatch_column, 1);
    layout->addLayout(middle, 1);

    // Send the wheel's colour at most every 50 ms while dragging, and on release
    this->send_timer = new QTimer(this);
    this->send_timer->setSingleShot(true);
    this->send_timer->setInterval(50);
    connect(this->send_timer, &QTimer::timeout, this, [this] {
        this->set_look({{kColorKeys[this->editing], this->wheel->color().name()}});
    });
    connect(this->wheel, &ColorWheel::colorChanged, this, [this](const QColor &color) {
        this->show_swatch(this->editing, color);
        if (!this->send_timer->isActive())
            this->send_timer->start();
    });
    connect(this->wheel, &ColorWheel::released, this, [this](const QColor &color) {
        this->send_timer->stop();
        this->wheel_released.start();
        this->set_look({{kColorKeys[this->editing], color.name()}});
    });

    // brightness / speed
    this->brightness_slider = new QSlider(Qt::Horizontal, content);
    this->brightness_slider->setRange(0, 255);
    connect(this->brightness_slider, &QSlider::valueChanged, this, [this](int value) {
        if (!this->loading)
            this->set_look({{"brightness", value}});
    });
    ScrollHoldFilter::attach(this->brightness_slider);  // dragged, not the page
    layout->addLayout(this->row("Brightness", this->brightness_slider));

    this->speed_slider = new QSlider(Qt::Horizontal, content);
    this->speed_slider->setRange(0, 255);
    connect(this->speed_slider, &QSlider::valueChanged, this, [this](int value) {
        if (!this->loading)
            this->set_look({{"speed", value}});
    });
    ScrollHoldFilter::attach(this->speed_slider);
    layout->addLayout(this->row("Speed", this->speed_slider));

    auto music_hint = new QLabel("VU Meter, Spectrum and Beat Pulse react to the music playing on this unit. "
                                 "Background fills the LEDs a pattern leaves dark.", content);
    music_hint->setWordWrap(true);
    music_hint->setFont(this->arbiter.forge().font(9));
    music_hint->setProperty("muted", true);
    layout->addWidget(music_hint);

    outer->addWidget(right, 1);
    this->target = 0;
    connect(&this->arbiter, &Arbiter::mode_changed, this, [this] { this->load_controls(); });
    connect(&this->arbiter, &Arbiter::color_changed, this, [this] { this->load_controls(); });
}

// On: back to the zone's last pattern (Solid if it never had one); off: Off
void LightingWidget::set_power(int index, bool on)
{
    const QString zone = this->zones[index];
    int pattern = kOff;
    if (on) {
        pattern = this->last_on.value(zone, kSolid);
        if (pattern == kOff)
            pattern = kSolid;
    }
    this->looks[zone]["pattern"] = pattern;
    this->call(this->zone_path(zone[0]), kZoneInterface, "SetLook", {QVariantMap{{"pattern", pattern}}});
    this->load_controls();
}

// ---------------------------------------------------------------- the truck

ZoneTruck::ZoneTruck(Arbiter &arbiter, const QString &zones, QWidget *parent)
    : QWidget(parent)
    , arbiter(arbiter)
    , zones(zones)
{
    this->setMinimumHeight(int(220 * arbiter.layout().scale));
    this->setSizePolicy(QSizePolicy::Expanding, QSizePolicy::Expanding);
}

void ZoneTruck::set_state(const QMap<QString, QColor> &lit, int selected)
{
    this->lit = lit;
    this->selected = selected;
    this->update();
}

QRectF ZoneTruck::body() const
{
    // The truck, 1 : 2.4, with room around it for the exterior's glow
    double h = this->height() * 0.84;
    double w = h / 2.4;
    if (w > this->width() * 0.5) {
        w = this->width() * 0.5;
        h = w * 2.4;
    }
    return QRectF((this->width() - w) / 2, (this->height() - h) / 2, w, h);
}

void ZoneTruck::paintEvent(QPaintEvent *)
{
    const Md3 m = this->arbiter.theme().scheme();
    QPainter p(this);
    p.setRenderHint(QPainter::Antialiasing);
    const QRectF b = this->body();
    const double w = b.width(), h = b.height();
    auto glow = [&p](const QPointF &c, double rx, double ry, QColor color, double strength) {
        QRadialGradient g(QPointF(0, 0), 1.0);
        color.setAlphaF(strength);
        g.setColorAt(0, color);
        color.setAlphaF(0);
        g.setColorAt(1, color);
        p.save();
        p.translate(c);
        p.scale(rx, ry);
        p.setPen(Qt::NoPen);
        p.setBrush(g);
        p.drawEllipse(QPointF(0, 0), 1.0, 1.0);
        p.restore();
    };

    // Exterior: a glow all round the truck (underglow), dashed when it's off
    if (this->zones.contains('E')) {
        const int i = this->zones.indexOf('E');
        const QColor c = this->lit.value("E");
        const QRectF ring = b.adjusted(-w * 0.22, -w * 0.18, w * 0.22, w * 0.18);
        if (c.isValid()) {
            QColor soft = c;
            soft.setAlphaF(0.22);
            p.setPen(QPen(soft, w * 0.08));
            p.setBrush(Qt::NoBrush);
            p.drawRoundedRect(ring, w * 0.5, w * 0.5);
        }
        QColor edge = c.isValid() ? c : m.outline_variant;
        p.setPen(QPen(edge, (i == this->selected ? 3 : 1.5) * this->arbiter.layout().scale, Qt::DashLine));
        p.setBrush(Qt::NoBrush);
        p.drawRoundedRect(ring, w * 0.5, w * 0.5);
    }

    // Body, windshield, cabin, rear glass
    p.setPen(Qt::NoPen);
    p.setBrush(QColor("#e9ecef"));
    p.drawRoundedRect(b, w * 0.38, w * 0.38);
    auto pt = [&](double x, double y) { return QPointF(b.x() + x * w, b.y() + y * h); };
    QPainterPath shield(pt(0.14, 0.28));
    shield.quadTo(pt(0.5, 0.21), pt(0.86, 0.28));
    shield.lineTo(pt(0.8, 0.36));
    shield.quadTo(pt(0.5, 0.32), pt(0.2, 0.36));
    shield.closeSubpath();
    p.setBrush(QColor("#20242b"));
    p.drawPath(shield);
    p.setBrush(QColor("#d5d9de"));
    p.drawRoundedRect(QRectF(pt(0.16, 0.38), pt(0.84, 0.8)), w * 0.12, w * 0.12);
    QPainterPath back(pt(0.18, 0.84));
    back.quadTo(pt(0.5, 0.88), pt(0.82, 0.84));
    back.lineTo(pt(0.85, 0.9));
    back.quadTo(pt(0.5, 0.94), pt(0.15, 0.9));
    back.closeSubpath();
    p.setBrush(QColor("#20242b"));
    p.drawPath(back);

    // Interior front and rear: a glow over each half of the cabin
    const struct { QChar zone; double y; } inside[] = {{'F', 0.47}, {'R', 0.7}};
    for (const auto &z : inside) {
        if (!this->zones.contains(z.zone))
            continue;
        const QColor c = this->lit.value(z.zone);
        const bool chosen = this->zones.indexOf(z.zone) == this->selected;
        if (c.isValid())
            glow(pt(0.5, z.y), w * 0.75, h * 0.16, c, chosen ? 0.75 : 0.5);
        if (chosen) {
            p.setPen(QPen(m.primary, 2.5 * this->arbiter.layout().scale));
            p.setBrush(Qt::NoBrush);
            p.drawRoundedRect(QRectF(pt(0.2, z.y - 0.09), pt(0.8, z.y + 0.09)), w * 0.08, w * 0.08);
        }
    }
}

// Front half of the cabin, rear half, or around the truck: exterior
void ZoneTruck::mousePressEvent(QMouseEvent *event)
{
    const QRectF b = this->body();
    QChar zone = 'E';
    if (b.contains(event->pos()))
        zone = event->pos().y() < b.y() + b.height() * 0.58 ? 'F' : 'R';
    const int index = this->zones.indexOf(zone);
    if (index >= 0)
        emit picked(index);
}

// ---------------------------------------------------------------- looks

QStringList LightingWidget::targets() const
{
    if (this->zones.isEmpty())
        return {};
    return {QString(this->zones.at(qBound(0, this->target, int(this->zones.size()) - 1)))};
}

void LightingWidget::set_target(int target)
{
    this->target = target;
    this->load_controls();
}

// Show the selected zone's look (the first zone's when several are selected)
void LightingWidget::load_controls()
{
    const QVariantMap look = this->looks.value(this->targets().value(0));
    if (look.isEmpty())
        return;

    this->loading = true;
    const int pattern = look.value("pattern").toInt();
    this->pattern = pattern;
    this->pattern_button->setText(pattern_name(pattern));
    this->title->setText(zone_name(this->zones[qBound(0, this->target, int(this->zones.size()) - 1)]));
    // The colour being dragged, and for a moment after the finger lifts, is the
    // wheel's: ozark-lightd's echoes of earlier positions would snap it back
    const bool wheel_busy = this->wheel->dragging() ||
                            (this->wheel_released.isValid() && this->wheel_released.elapsed() < kEchoQuietMs);
    for (int i = 0; i < kColors; ++i) {
        if (!(wheel_busy && i == this->editing))
            this->show_swatch(i, QColor(look.value(kColorKeys[i], "#000000").toString()));
    }
    if (!wheel_busy)
        this->wheel->setColor(QColor(look.value(kColorKeys[this->editing], "#000000").toString()));
    // Don't fight a finger still on a slider with echoes of its own earlier values
    if (!this->speed_slider->isSliderDown())
        this->speed_slider->setValue(look.value("speed").toInt());
    if (!this->brightness_slider->isSliderDown())
        this->brightness_slider->setValue(look.value("brightness").toInt());
    this->show_zones();
    this->loading = false;
}

// The list's dots, patterns and switches, and the truck's glows
void LightingWidget::show_zones()
{
    const Md3 m = this->arbiter.theme().scheme();
    const int dot = int(34 * this->arbiter.layout().scale);
    QMap<QString, QColor> lit;
    const bool was_loading = this->loading;
    this->loading = true;
    for (int i = 0; i < this->rows.size(); ++i) {
        const QString zone = this->zones[i];
        const QVariantMap look = this->looks.value(zone);
        const int pattern = look.value("pattern", kOff).toInt();
        const bool on = pattern != kOff;
        if (on)
            this->last_on[zone] = pattern;
        const QColor color(look.value("color").toString());
        if (on && color.isValid())
            lit[zone] = color;
        ZoneRow &row = this->rows[i];
        const bool chosen = i == this->target;
        row.button->setChecked(chosen);
        row.button->setStyleSheet(QString("QPushButton { background-color: %1; border: 2px solid %2; border-radius: %3px; text-align: left; }")
                                      .arg((chosen ? m.primary_container : m.surface_container_high).name())
                                      .arg(chosen ? m.primary.name() : QString("transparent"))
                                      .arg(int(20 * this->arbiter.layout().scale)));
        row.dot->setStyleSheet(QString("background-color: %1; border-radius: %2px;")
                                   .arg((on && color.isValid() ? color : m.surface_container_highest).name())
                                   .arg(dot / 2));
        row.pattern->setText(on ? pattern_name(pattern) : QString("Off"));
        row.power->setChecked(on);
    }
    this->loading = was_loading;
    this->truck->set_state(lit, this->target);
    // The line under Lighting in the Accessories switcher
    this->setProperty("accessory_status", this->rows.size() > 1
        ? QString("%1 of %2 on").arg(lit.size()).arg(this->rows.size())
        : QString(lit.isEmpty() ? "Off" : "On"));
}

// The wheel now edits Color (0) or Color 2 (1)
void LightingWidget::select_color(int which)
{
    this->editing = which;
    const QVariantMap look = this->looks.value(this->targets().value(0));
    this->wheel->setColor(QColor(look.value(kColorKeys[which], "#000000").toString()));
}

// A swatch button filled with its colour; the one the wheel edits is outlined
void LightingWidget::show_swatch(int which, const QColor &color)
{
    // Restyling is slow on the Pi, and this runs on every move of a drag
    if (this->swatch_colors[which] == color)
        return;
    this->swatch_colors[which] = color;
    // Dark text on colours that look light (perceived brightness: green counts most)
    const int luma = (299 * color.red() + 587 * color.green() + 114 * color.blue()) / 1000;
    const QColor text = luma > 150 ? Qt::black : Qt::white;
    this->swatches[which]->setStyleSheet(
        QString("QPushButton { background-color: %1; color: %2; border: 2px solid transparent; border-radius: 16px;"
                " padding: 0px 4px; }"
                "QPushButton:checked { border: 3px solid palette(text); }")
            .arg(color.name(), text.name()));
}

void LightingWidget::set_look(const QVariantMap &changes)
{
    for (const QString &zone : this->targets()) {
        for (auto it = changes.begin(); it != changes.end(); ++it)
            this->looks[zone][it.key()] = it.value();
        this->call(this->zone_path(zone[0]), kZoneInterface, "SetLook", {changes});
    }
    this->show_zones();
}

// A zone's look changed, from this tab or anything else on the bus
void LightingWidget::on_look_changed(const QDBusMessage &message)
{
    const QString zone = message.path().section('/', -1);
    if (!this->zones.contains(zone))
        return;
    this->looks[zone] = to_map(message.arguments().value(0));
    if (this->targets().value(0) == zone)
        this->load_controls();
    else
        this->show_zones();
}

// Every pattern, four across, the zone's own checked: tapping one sets it
void LightingWidget::choose_pattern()
{
    const double scale = this->arbiter.layout().scale;
    auto dialog = new Dialog(this->arbiter, true, this->arbiter.window());
    dialog->setAttribute(Qt::WA_DeleteOnClose);
    dialog->set_title("Pattern");
    auto body = new QWidget(dialog);
    auto grid = new QGridLayout(body);
    grid->setContentsMargins(0, 0, 0, 0);
    grid->setSpacing(int(8 * scale));
    // Every column as wide as the longest name (Rainbow Runner) needs
    const QFont font = this->arbiter.forge().font(11);
    int widest = 0;
    for (const auto &p : kPatterns)
        widest = std::max(widest, QFontMetrics(font).horizontalAdvance(p.name));
    int n = 0;
    for (const auto &p : kPatterns) {
        auto chip = new QPushButton(p.name, body);
        chip->setCheckable(true);
        chip->setChecked(p.id == this->pattern);
        chip->setProperty("md", "chip");
        chip->setFont(font);
        chip->setMinimumSize(widest + int(40 * scale), int(48 * scale));
        const int id = p.id;
        connect(chip, &QPushButton::clicked, dialog, [this, dialog, id] {
            this->pattern = id;
            this->pattern_button->setText(pattern_name(id));
            this->set_look({{"pattern", id}});
            dialog->close();
        });
        grid->addWidget(chip, n / 4, n % 4);
        n++;
    }
    for (int c = 0; c < 4; ++c)
        grid->setColumnStretch(c, 1);  // even columns
    dialog->set_body(body);
    dialog->set_cancel_text("Close");
    dialog->open();
}
