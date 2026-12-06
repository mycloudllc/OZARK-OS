#pragma once

#include <functional>

#include <QColor>
#include <QImage>
#include <QPointer>
#include <QWidget>
#include <QWindow>

// Keeps a touch-scrolled page still while a finger drags one of its controls.
// Dash's pages scroll by dragging anywhere (QScroller on the scroll area's
// viewport). The scroller holds every press back for a quarter of a second to
// see whether it becomes a scroll, so a control inside a page got nothing for
// the start of a drag, then a jump. Holding stops the page's scroller until
// the finger lifts.
class ScrollHold {
   public:
    // Stops the scroller of the page [widget] is in (if any) until release()
    void hold(QWidget *widget);
    void release();
    bool holding() const { return !this->viewport.isNull(); }

   private:
    QPointer<QWidget> viewport;
};

// Holds the page for a control (a wheel, a slider) as soon as a finger lands
// on it: it watches the control's window, which sees the press before the
// scroller does.
class ScrollHoldFilter : public QObject {
   public:
    using HitTest = std::function<bool(const QPoint &)>;  // in the control's coordinates

    // Watches for presses on [control], or the part of it [hit] accepts
    static void attach(QWidget *control, HitTest hit = nullptr);

   protected:
    bool eventFilter(QObject *watched, QEvent *event) override;

   private:
    ScrollHoldFilter(QWidget *control, HitTest hit);
    void watch_window();
    bool lands_on(const QPointF &global) const;

    QWidget *control;
    HitTest hit;
    QPointer<QWindow> window;
    ScrollHold scroll;
};

// Hue/saturation colour wheel, as in most LED apps: hue around the circle,
// white in the middle to full colour at the edge. Brightness is left to a
// separate control, so colours are always at full value.
class ColorWheel : public QWidget {
    Q_OBJECT

   public:
    explicit ColorWheel(QWidget *parent = nullptr);

    QColor color() const;
    void setColor(const QColor &color);  // no signal
    bool dragging() const { return this->drag; }

   signals:
    // While the wheel is being touched or dragged, and once more on release
    void colorChanged(const QColor &color);
    void released(const QColor &color);

   protected:
    void paintEvent(QPaintEvent *event) override;
    void resizeEvent(QResizeEvent *event) override;
    void mousePressEvent(QMouseEvent *event) override;
    void mouseMoveEvent(QMouseEvent *event) override;
    void mouseReleaseEvent(QMouseEvent *event) override;
    void hideEvent(QHideEvent *event) override;
    QSize sizeHint() const override { return QSize(200, 200); }

   private:
    QRectF circle() const;
    bool on_wheel(const QPointF &at) const;
    void pick(const QPointF &position);

    QImage wheel;
    double hue = 0.0;         // 0..1, 0 = red
    double saturation = 1.0;  // 0..1
    bool drag = false;
};
