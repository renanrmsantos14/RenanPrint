#include "snow_shot/presentation/copiedcapturenotice.h"
#include "snow_shot/presentation/styles/thememanager.h"
#include <QApplication>
#include <QCursor>
#include <QEnterEvent>
#include <QEvent>
#include <QFontMetrics>
#include <QMouseEvent>
#include <QPainter>
#include <QWindow>
#include <algorithm>
#include <utility>

namespace snow_shot::presentation {
namespace {
constexpr int kLifetimeMs = 4000;
constexpr int kScreenMargin = 16;
constexpr int kPadding = 12;
constexpr int kMaximumTextWidth = 360;
constexpr QSize kThumbnailSize(96, 60);

// Every activity hides the current notice. A running recording lasts too long to also hold back
// the confirmations of screenshots copied meanwhile; the short transition into it still does.
bool holdsNotice(const QString& source) {
    return source != QStringLiteral("recording");
}
} // namespace

CopiedCaptureNotice::CopiedCaptureNotice() {
    setObjectName(QStringLiteral("copiedCaptureNotice"));
    setWindowFlags(Qt::Tool | Qt::FramelessWindowHint | Qt::WindowStaysOnTopHint |
                   Qt::WindowDoesNotAcceptFocus | Qt::NoDropShadowWindowHint);
    setAttribute(Qt::WA_ShowWithoutActivating);
    setAttribute(Qt::WA_TranslucentBackground);
    setAttribute(Qt::WA_QuitOnClose, false);
#ifdef Q_OS_MACOS
    setAttribute(Qt::WA_MacAlwaysShowToolWindow);
#endif
    setFocusPolicy(Qt::NoFocus);
    setCursor(Qt::PointingHandCursor);
    m_lifetime.setSingleShot(true);
    connect(&m_lifetime, &QTimer::timeout, this, &CopiedCaptureNotice::dismiss);
    connect(&styles::ThemeManager::instance(), &styles::ThemeManager::themeChanged, this, [this] {
        if (isVisible())
            updateContent();
    });
}

void CopiedCaptureNotice::announce(QImage image) {
    if (image.isNull())
        return;
    m_image = std::move(image);
    m_pressed = false;
    if (m_captureActivities.isEmpty())
        present();
}

bool CopiedCaptureNotice::beginCaptureActivity(const QString& source) {
    if (holdsNotice(source))
        m_captureActivities.insert(source);
    // A notice still waiting for another activity to end stays pending.
    if (!isVisible())
        return false;
    dismiss();
    return true;
}

void CopiedCaptureNotice::endCaptureActivity(const QString& source) {
    if (!m_captureActivities.remove(source) || !m_captureActivities.isEmpty() || m_image.isNull())
        return;
    // One activity can hand over to the next synchronously, as a capture delay does. Presenting
    // only after the caller unwinds keeps the notice from flashing into the next capture.
    QTimer::singleShot(0, this, [this] {
        if (m_captureActivities.isEmpty() && !m_image.isNull() && !isVisible())
            present();
    });
}

void CopiedCaptureNotice::dismiss() {
    m_lifetime.stop();
    hide();
    m_hovered = false;
    m_pressed = false;
    m_image = QImage();
    m_thumbnail = QPixmap();
}

void CopiedCaptureNotice::present() {
    QScreen* target = QGuiApplication::screenAt(QCursor::pos());
    if (!target)
        target = QGuiApplication::primaryScreen();
    if (!target) {
        dismiss();
        return;
    }
    m_screen = target;
    const qreal ratio = target->devicePixelRatio();
    const QSize bounds = (QSizeF(kThumbnailSize) * ratio).toSize();
    QImage thumbnail = m_image;
    if (thumbnail.width() > bounds.width() || thumbnail.height() > bounds.height())
        thumbnail = thumbnail.scaled(bounds, Qt::KeepAspectRatio, Qt::SmoothTransformation);
    thumbnail.setDevicePixelRatio(ratio);
    m_thumbnail = QPixmap::fromImage(thumbnail);

    createWinId();
    if (windowHandle())
        windowHandle()->setScreen(target);
    updateContent();
    show();
    raise();
    m_remainingMs = kLifetimeMs;
    if (!m_hovered)
        m_lifetime.start(m_remainingMs);
}

void CopiedCaptureNotice::updateContent() {
    m_text = tr("Screenshot copied — click to edit");
    setWindowTitle(m_text);
    setAccessibleName(m_text);
    const auto scheme = styles::ThemeManager::instance().themeColorScheme();
    QFont textFont = QApplication::font();
    textFont.setPixelSize(scheme.metricAlias.fontSize);
    setFont(textFont);
    if (m_screen) {
        const QFontMetrics metrics(textFont);
        const int textWidth = std::min(metrics.horizontalAdvance(m_text) + 2, kMaximumTextWidth);
        const QSize noticeSize(kPadding * 3 + kThumbnailSize.width() + textWidth,
                               kPadding * 2 + std::max(kThumbnailSize.height(), metrics.height()));
        const QRect available = m_screen->availableGeometry();
        setGeometry(
            QRect(QPoint(available.x() + available.width() - noticeSize.width() - kScreenMargin,
                         available.y() + available.height() - noticeSize.height() - kScreenMargin),
                  noticeSize));
    }
    update();
}

void CopiedCaptureNotice::changeEvent(QEvent* event) {
    QWidget::changeEvent(event);
    if (event->type() == QEvent::LanguageChange && isVisible())
        updateContent();
}

void CopiedCaptureNotice::enterEvent(QEnterEvent* event) {
    QWidget::enterEvent(event);
    if (!isVisible())
        return;
    m_hovered = true;
    if (m_lifetime.isActive()) {
        m_remainingMs = std::max(1, m_lifetime.remainingTime());
        m_lifetime.stop();
    }
    update();
}

void CopiedCaptureNotice::leaveEvent(QEvent* event) {
    QWidget::leaveEvent(event);
    if (!m_hovered)
        return;
    m_hovered = false;
    if (isVisible())
        m_lifetime.start(m_remainingMs);
    update();
}

void CopiedCaptureNotice::mousePressEvent(QMouseEvent* event) {
    if (event->button() == Qt::LeftButton)
        m_pressed = true;
    event->accept();
}

void CopiedCaptureNotice::mouseReleaseEvent(QMouseEvent* event) {
    event->accept();
    if (event->button() != Qt::LeftButton || !std::exchange(m_pressed, false) ||
        !rect().contains(event->position().toPoint()))
        return;
    const QImage image = m_image;
    dismiss();
    emit activated(image);
}

void CopiedCaptureNotice::paintEvent(QPaintEvent*) {
    const auto scheme = styles::ThemeManager::instance().themeColorScheme();
    const auto& colors = scheme.map;
    QPainter painter(this);
    painter.setRenderHint(QPainter::Antialiasing);
    painter.setPen(QPen(m_hovered ? colors.colorPrimary : colors.colorBorderSecondary, 1));
    painter.setBrush(colors.colorBgElevated);
    const int radius = scheme.metricAlias.borderRadiusLG;
    painter.drawRoundedRect(QRectF(rect()).adjusted(0.5, 0.5, -0.5, -0.5), radius, radius);

    const QRect thumbnailArea(QPoint(kPadding, (height() - kThumbnailSize.height()) / 2),
                              kThumbnailSize);
    const QSizeF thumbnailSize = m_thumbnail.deviceIndependentSize();
    const QPointF thumbnailOrigin(
        thumbnailArea.x() + (thumbnailArea.width() - thumbnailSize.width()) / 2.0,
        thumbnailArea.y() + (thumbnailArea.height() - thumbnailSize.height()) / 2.0);
    painter.drawPixmap(thumbnailOrigin, m_thumbnail);

    const int textLeft = thumbnailArea.x() + thumbnailArea.width() + kPadding;
    const QRect textArea(textLeft, 0, width() - textLeft - kPadding, height());
    painter.setPen(colors.colorText);
    painter.setFont(font());
    painter.drawText(textArea, Qt::AlignLeft | Qt::AlignVCenter,
                     fontMetrics().elidedText(m_text, Qt::ElideRight, textArea.width()));
}
} // namespace snow_shot::presentation
