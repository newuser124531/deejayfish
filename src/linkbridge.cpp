// SPDX-License-Identifier: AGPL-3.0-only
#include "linkbridge.h"
#include "linkrouting.h"
#include <QCoreApplication>
#include <QDBusConnection>
#include <QDBusMessage>
#include <QDBusPendingCallWatcher>
#include <QDBusPendingReply>
#include <QNetworkRequest>

namespace {
const QString receiver=QStringLiteral("org.opendeezer.sailfish.OpenDeezer");
const QString browser=QStringLiteral("org.sailfishos.browser.ui");
QDBusMessage message(const QString &service,const QUrl &url) {
    auto call=QDBusMessage::createMethodCall(service,service==browser?QStringLiteral("/ui"):QStringLiteral("/"),service,QStringLiteral("openUrl"));
    call.setAutoStartService(true);call << (QStringList()<<url.toString(QUrl::FullyEncoded));return call;
}
bool dispatch(const QString &service,const QUrl &url,int timeout=10000) {
    return QDBusConnection::sessionBus().call(message(service,url),QDBus::Block,timeout).type()==QDBusMessage::ReplyMessage;
}
}
LinkBridge::LinkBridge(QObject *parent):QObject(parent) {
    deadline_.setSingleShot(true);deadline_.setInterval(12000);
    connect(&deadline_,&QTimer::timeout,this,[this]{finishResolution(QString());});
}
QString LinkBridge::normalise(const QString &text) const {const auto u=DeejayLinks::musicUrl(text.trimmed());return u.isValid()?u.toString(QUrl::FullyEncoded):QString();}
bool LinkBridge::isShort(const QString &text) const {return DeejayLinks::shortUrl(text).isValid();}
void LinkBridge::openUrl(const QStringList &urls) {for (const auto &url:urls) {if (!normalise(url).isEmpty()||DeejayLinks::serviceWeb(DeejayLinks::webUrl(url))){openUrl(url);break;}}}
void LinkBridge::openUrl(const QString &url) {
    const QString clean=normalise(url);if(clean.isEmpty()){if(DeejayLinks::serviceWeb(DeejayLinks::webUrl(url)))openBrowser(url);return;}
    // Keep only one pending request. Never record URLs in logs, files or history.
    pending_=clean;emit pendingUrlChanged();emit received();
}
QString LinkBridge::takePending(){const QString result=pending_;pending_.clear();emit pendingUrlChanged();return result;}
bool LinkBridge::forward(const QString &text){const auto url=DeejayLinks::musicUrl(text);return url.isValid()&&dispatch(receiver,url,3000);}
bool LinkBridge::openBrowser(const QString &text) {
    auto url=DeejayLinks::musicUrl(text);
    if(!url.isValid()){url=DeejayLinks::webUrl(text);if(!DeejayLinks::serviceWeb(url))return false;}
    if(browserBusy_||!url.isValid())return false;
    browserBusy_=true;emit browserBusyChanged();
    auto *watcher=new QDBusPendingCallWatcher(QDBusConnection::sessionBus().asyncCall(message(browser,url),10000),this);
    connect(watcher,&QDBusPendingCallWatcher::finished,this,[this,watcher]{QDBusPendingReply<> result=*watcher;browserBusy_=false;emit browserBusyChanged();emit browserOpened(!result.isError());watcher->deleteLater();});
    return true;
}
bool LinkBridge::resolveShort(const QString &text) {
    const auto url=DeejayLinks::shortUrl(text);
    if(resolving_||!url.isValid())return false;
    resolving_=true;redirects_=0;emit resolvingChanged();deadline_.start();requestShort(url);return true;
}
void LinkBridge::requestShort(const QUrl &url) {
    // Isolated manager; no account cookies or authentication headers. Inspect
    // redirect metadata, never render or persist the destination's response body.
    QNetworkRequest req(url);
    req.setAttribute(QNetworkRequest::CookieLoadControlAttribute,QNetworkRequest::Manual);
    req.setAttribute(QNetworkRequest::CookieSaveControlAttribute,QNetworkRequest::Manual);
    req.setAttribute(QNetworkRequest::AuthenticationReuseAttribute,QNetworkRequest::Manual);
#if QT_VERSION >= QT_VERSION_CHECK(5,9,0)
    req.setAttribute(QNetworkRequest::RedirectPolicyAttribute,QNetworkRequest::ManualRedirectPolicy);
#endif
    reply_=network_.get(req);reply_->setReadBufferSize(4096);
    auto *r=reply_;
    const auto inspect=[this,r]{
        if(reply_!=r)return;
        const int status=r->attribute(QNetworkRequest::HttpStatusCodeAttribute).toInt();
        if(status<200)return;
        const QUrl location=r->attribute(QNetworkRequest::RedirectionTargetAttribute).toUrl();
        const auto next=DeejayLinks::allowedRedirect(r->url(),location);
        const QString text=next.toString(QUrl::FullyEncoded);
        const auto direct=DeejayLinks::canonical(text),shortLink=DeejayLinks::shortUrl(text);
        const bool redirect=(status==301||status==302||status==303||status==307||status==308)&&next.isValid();
        reply_=nullptr;r->disconnect(this);r->abort();r->deleteLater();
        if(redirect&&direct.isValid()){finishResolution(direct.toString(QUrl::FullyEncoded));return;}
        if(redirect&&shortLink.isValid()&&++redirects_<5){requestShort(shortLink);return;}
        finishResolution(QString());
    };
    connect(r,&QNetworkReply::metaDataChanged,this,inspect);
    connect(r,&QNetworkReply::finished,this,[this,r,inspect]{if(reply_==r){inspect();if(reply_==r)finishResolution(QString());}});
}
void LinkBridge::finishResolution(const QString &url) {
    if(!resolving_)return;
    deadline_.stop();
    if(reply_){auto *r=reply_;reply_=nullptr;r->disconnect(this);r->abort();r->deleteLater();}
    resolving_=false;emit resolvingChanged();emit resolved(url);
}
void LinkBridge::cancelResolution(){finishResolution(QString());}
