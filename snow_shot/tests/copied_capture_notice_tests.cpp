#include "snow_shot/presentation/copiedcapturenotice.h"
#include "snow_shot/presentation/styles/thememanager.h"
#include "snow_shot/storage/applicationstorage.h"
#include <QApplication>
#include <QCursor>
#include <QDir>
#include <QEnterEvent>
#include <QMouseEvent>
#include <QScreen>
#include <QTemporaryDir>
#include <QTimer>
#include <cstdlib>
#include <iostream>

using namespace snow_shot::presentation;
namespace {
void require(bool value, const char* message) {
    if (!value) {
        std::cerr << message << '\n';
        std::exit(1);
    }
}

QImage capture(const QColor& color) {
    QImage image(640, 360, QImage::Format_ARGB32_Premultiplied);
    image.fill(color);
    return image;
}

void sendMouse(QWidget& target, QEvent::Type type, Qt::MouseButton button) {
    const QPointF local = QRectF(target.rect()).center();
    const Qt::MouseButtons buttons =
        type == QEvent::MouseButtonPress ? Qt::MouseButtons(button) : Qt::MouseButtons();
    QMouseEvent event(type, local, target.mapToGlobal(local), button, buttons, Qt::NoModifier);
    QCoreApplication::sendEvent(&target, &event);
}

void click(QWidget& target, Qt::MouseButton button) {
    sendMouse(target, QEvent::MouseButtonPress, button);
    sendMouse(target, QEvent::MouseButtonRelease, button);
}

void clickActivatesLatestCapture() {
    CopiedCaptureNotice notice;
    int activations = 0;
    QImage activatedImage;
    QObject::connect(&notice, &CopiedCaptureNotice::activated, &notice, [&](const QImage& image) {
        ++activations;
        activatedImage = image;
    });
    notice.announce({});
    require(!notice.isVisible(), "an empty capture shows no notice");
    notice.announce(capture(Qt::red));
    require(notice.isVisible(), "a copied capture shows the notice");
    require(notice.windowFlags().testFlag(Qt::WindowStaysOnTopHint) &&
                notice.windowFlags().testFlag(Qt::WindowDoesNotAcceptFocus) &&
                notice.testAttribute(Qt::WA_ShowWithoutActivating),
            "the notice stays on top without taking the focus");
    QScreen* screen = QGuiApplication::screenAt(QCursor::pos());
    if (!screen)
        screen = QGuiApplication::primaryScreen();
    const QRect available = screen->availableGeometry();
    require(available.contains(notice.geometry()) &&
                notice.geometry().center().x() > available.center().x() &&
                notice.geometry().center().y() > available.center().y(),
            "the notice sits in the bottom right corner of the work area");
    click(notice, Qt::RightButton);
    require(activations == 0 && notice.isVisible(), "only the left button activates the notice");
    const QImage latest = capture(Qt::blue);
    notice.announce(latest);
    click(notice, Qt::LeftButton);
    require(activations == 1 && activatedImage == latest && !notice.isVisible(),
            "clicking closes the notice and activates the latest capture");
}

void hoverPausesLifetime() {
    CopiedCaptureNotice notice;
    notice.announce(capture(Qt::red));
    const auto running = [&notice] {
        const auto timers = notice.findChildren<QTimer*>();
        return !timers.isEmpty() && timers.constFirst()->isActive();
    };
    require(running(), "the notice expires on its own");
    const QPointF local = QRectF(notice.rect()).center();
    QEnterEvent enter(local, local, notice.mapToGlobal(local));
    QCoreApplication::sendEvent(&notice, &enter);
    require(!running() && notice.isVisible(), "hovering pauses the expiration");
    QEvent leave(QEvent::Leave);
    QCoreApplication::sendEvent(&notice, &leave);
    require(running(), "leaving resumes the expiration");
}

void captureHidesNotice() {
    CopiedCaptureNotice notice;
    const QString selection = QStringLiteral("selection");
    notice.announce(capture(Qt::red));
    require(notice.beginCaptureActivity(selection) && !notice.isVisible(),
            "a new capture hides the notice");
    require(!notice.beginCaptureActivity(selection), "a hidden notice needs no recomposition");
    notice.announce(capture(Qt::blue));
    require(!notice.isVisible(), "the notice never appears during a capture");
    notice.endCaptureActivity(selection);
    QCoreApplication::processEvents();
    require(notice.isVisible(), "the pending notice appears once the capture ends");
    require(notice.beginCaptureActivity(selection), "another capture hides it again");
    notice.endCaptureActivity(selection);
    QCoreApplication::processEvents();
    require(!notice.isVisible(), "a notice dismissed by a capture does not return");
}

void pendingNoticeSurvivesActivityHandover() {
    const QString selection = QStringLiteral("selection");
    {
        CopiedCaptureNotice notice;
        const QString delay = QStringLiteral("delay");
        require(!notice.beginCaptureActivity(delay), "no notice is visible before the delay");
        notice.announce(capture(Qt::red));
        notice.endCaptureActivity(delay);
        require(!notice.isVisible(), "the notice does not flash between a delay and its capture");
        require(!notice.beginCaptureActivity(selection), "a pending notice needs no recomposition");
        QCoreApplication::processEvents();
        require(!notice.isVisible(), "the pending notice waits for the delayed capture");
        notice.endCaptureActivity(selection);
        QCoreApplication::processEvents();
        require(notice.isVisible(), "the pending notice survives the delayed capture");
    }
    CopiedCaptureNotice notice;
    const QString transition = QStringLiteral("recording-transition");
    const QString recording = QStringLiteral("recording");
    require(!notice.beginCaptureActivity(selection), "no notice is visible before the capture");
    notice.announce(capture(Qt::red));
    require(!notice.beginCaptureActivity(transition), "the transition keeps the notice pending");
    notice.endCaptureActivity(selection);
    QCoreApplication::processEvents();
    require(!notice.isVisible(), "the notice waits for the transition to the recording");
    require(!notice.beginCaptureActivity(recording), "the recording keeps the notice pending");
    notice.endCaptureActivity(transition);
    QCoreApplication::processEvents();
    require(notice.isVisible(), "a running recording does not hold back the notice");
}
} // namespace

int main(int argc, char* argv[]) {
    QApplication app(argc, argv);
    QTemporaryDir directory;
    auto& storage = snow_shot::storage::ApplicationStorage::instance();
    require(
        storage.initialize({directory.filePath(QStringLiteral("bin")), directory.path()}).success,
        "initialize test storage");
    styles::ThemeManager::instance().initialize(app);
    clickActivatesLatestCapture();
    hoverPausesLifetime();
    captureHidesNotice();
    pendingNoticeSurvivesActivityHandover();
    storage.shutdown();
    std::cout << "Copied capture notice checks passed\n";
    return 0;
}
