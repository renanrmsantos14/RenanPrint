#pragma once
#include <QImage>
#include <QPixmap>
#include <QPointer>
#include <QScreen>
#include <QSet>
#include <QString>
#include <QTimer>
#include <QWidget>
namespace snow_shot::presentation {
// RenanPrint: clickable confirmation of a silent copy. Drawn by the app so that it works even
// when the system notifications are suppressed or replaced by another program.
class CopiedCaptureNotice final : public QWidget {
    Q_OBJECT
  public:
    CopiedCaptureNotice();
    // Replaces the current notice. While a capture is active it waits for the capture to end.
    void announce(QImage image);
    // Returns true when a visible notice was hidden and the desktop must be recomposed. A notice
    // still waiting to appear remains pending.
    [[nodiscard]] bool beginCaptureActivity(const QString& source);
    // Presents the pending notice, if any, once the event loop runs without capture activity.
    void endCaptureActivity(const QString& source);
    void dismiss();

  signals:
    void activated(const QImage& image);

  protected:
    void changeEvent(QEvent* event) override;
    void enterEvent(QEnterEvent* event) override;
    void leaveEvent(QEvent* event) override;
    void mousePressEvent(QMouseEvent* event) override;
    void mouseReleaseEvent(QMouseEvent* event) override;
    void paintEvent(QPaintEvent* event) override;

  private:
    void present();
    void updateContent();

    QImage m_image;
    QPixmap m_thumbnail;
    QString m_text;
    QPointer<QScreen> m_screen;
    QSet<QString> m_captureActivities;
    QTimer m_lifetime{this};
    int m_remainingMs = 0;
    bool m_hovered = false;
    bool m_pressed = false;
};
} // namespace snow_shot::presentation
