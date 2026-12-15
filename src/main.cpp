// SPDX-License-Identifier: AGPL-3.0-only
#include <sailfishapp.h>
#include <QGuiApplication>
#include <QQuickView>
#include <QQmlContext>
#include <QtQml/qqml.h>
#include <QDBusConnection>
#include <QDebug>
#include "linkbridge.h"
#include "linkrouting.h"
#include <QScopedPointer>
#include <sys/stat.h>
#include <cstdio>
#include "relaunch.h"
#include "engine.h"
#include "mpris.h"
#include "player.h"

static int runApplication(int argc, char *argv[], bool &restart)
{
    QScopedPointer<QGuiApplication> app(SailfishApp::application(argc, argv));
    app->setOrganizationName(QStringLiteral("org.opendeezer.sailfish"));
    app->setApplicationName(QStringLiteral("OpenDeezer"));
    app->setApplicationVersion(QStringLiteral("1.1.6"));
    app->setApplicationDisplayName(QStringLiteral("DeejayFish"));
    qmlRegisterType<Player>("OpenDeezer.Diagnostics", 1, 0, "DiagnosticPlayer");
    LinkBridge links;
    const QString linkService=QStringLiteral("org.opendeezer.sailfish.OpenDeezer");
    QDBusConnection linkBus=QDBusConnection::sessionBus();
    QString launchUrl;
    for(const QString &arg:app->arguments().mid(1)){
        const auto u=DeejayLinks::musicUrl(arg);
        if(u.isValid()){launchUrl=u.toString(QUrl::FullyEncoded);break;}
        if(DeejayLinks::serviceWeb(DeejayLinks::webUrl(arg))) {QObject::connect(&links,&LinkBridge::browserOpened,app.data(),[&app](bool ok){app->exit(ok?0:3);});if(!links.openBrowser(arg))return 3;return app->exec();}
    }
    const bool linkRegistered=linkBus.registerObject(QStringLiteral("/"),&links,QDBusConnection::ExportScriptableSlots) && linkBus.registerService(linkService);
    // Deliver to the already running process before constructing a second Engine.
    if(!linkRegistered&&!launchUrl.isEmpty())return LinkBridge::forward(launchUrl)?0:3;
    Engine engine;
    QScopedPointer<QQuickView> view(SailfishApp::createView());
    engine.setRaiseHandler([&view]{ view->showFullScreen(); view->raise(); view->requestActivate(); });
    new MprisRoot(&engine);
    new MprisPlayer(&engine);
    QDBusConnection bus = QDBusConnection::sessionBus();
    const QString service = QStringLiteral("org.mpris.MediaPlayer2.harbour_deejayfish");
    bool mediaRegistered = bus.registerService(service);
    if (mediaRegistered && !bus.registerObject("/org/mpris/MediaPlayer2", &engine, QDBusConnection::ExportAdaptors)) {
        bus.unregisterService(service);
        mediaRegistered = false;
    }
    engine.setMprisAvailable(mediaRegistered);
    view->rootContext()->setContextProperty(QStringLiteral("engine"), &engine);
    view->rootContext()->setContextProperty(QStringLiteral("linkBridge"), &links);
    QObject::connect(&links,&LinkBridge::received,view.data(),[&view]{if(view->rootObject()){view->showFullScreen();view->raise();view->requestActivate();}});
    if(!launchUrl.isEmpty())links.openUrl(launchUrl);
    view->setSource(SailfishApp::pathToMainQml());
    if (view->status() == QQuickView::Error) return 1;
    view->showFullScreen();
    const int result=app->exec();
    restart=engine.restartRequested();
    if(mediaRegistered){
        bus.unregisterObject("/org/mpris/MediaPlayer2");
        bus.unregisterService(service);
    }
    if(linkRegistered){linkBus.unregisterObject(QStringLiteral("/"));linkBus.unregisterService(linkService);}
    return result;
}

int main(int argc, char *argv[])
{
    umask(0077);
    // Retired generic chooser launchers must not open the music UI if a
    // stale desktop cache invokes them during an update.
    if(argc>1&&(QByteArray(argv[1])=="--route-web-link"||QByteArray(argv[1])=="--route-shared-web-link"))return 2;
    bool restart=false;
    const int result=runApplication(argc,argv,restart);
    // The view, Engine (including its workers and profile lock), and Qt
    // application have all been destroyed before replacing this process image.
    if(restart){
        DeejayFishLifecycle::replaceImage("/usr/bin/harbour-deejayfish");
        // If this platform disallows re-exec, exit safely; the saved selection
        // (or signed-out state) is recovered by opening the normal launcher.
        std::fputs("DeejayFish: automatic relaunch unavailable; reopen from the launcher.\n",stderr);
        return 1;
    }
    return result;
}
