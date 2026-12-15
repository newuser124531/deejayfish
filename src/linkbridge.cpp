// SPDX-License-Identifier: AGPL-3.0-only
#include "linkbridge.h"
#include "linkrouting.h"

#include <QDBusConnection>
#include <QDBusMessage>
#include <QDBusPendingCallWatcher>
#include <QDBusPendingReply>
#include <QNetworkRequest>

namespace {
const QString BrowserService = QStringLiteral("org.sailfishos.browser.ui");
constexpr int BrowserTimeoutMs = 10000;
constexpr int ForwardTimeoutMs = 3000;
constexpr int ResolveTimeoutMs = 12000;
constexpr int MaxShortRequests = 5;

QDBusMessage openUrlMessage(const QString &service, const QString &path, const QUrl &url)
{
    auto call = QDBusMessage::createMethodCall(service, path, service, QStringLiteral("openUrl"));
    call.setAutoStartService(true);
    call << QStringList{url.toString(QUrl::FullyEncoded)};
    return call;
}

bool isRedirect(int status)
{
    return status == 301 || status == 302 || status == 303 || status == 307 || status == 308;
}
}

QString LinkBridge::objectPath()
{
    return QStringLiteral("/org/opendeezer/sailfish/OpenDeezer");
}

QString LinkBridge::serviceName()
{
    return QStringLiteral("org.opendeezer.sailfish.OpenDeezer");
}

LinkActivation::LinkActivation(LinkBridge *bridge)
    : QDBusAbstractAdaptor(bridge), bridge_(bridge)
{
}

void LinkActivation::Activate(const QVariantMap &)
{
    emit bridge_->received();
}

void LinkActivation::Open(const QStringList &urls, const QVariantMap &)
{
    bridge_->openUrl(urls);
}

LinkBridge::LinkBridge(QObject *parent)
    : QObject(parent)
{
    new LinkActivation(this);
    deadline_.setSingleShot(true);
    deadline_.setInterval(ResolveTimeoutMs);
    connect(&deadline_, &QTimer::timeout, this, &LinkBridge::cancelResolution);
}

QString LinkBridge::normalise(const QString &text) const
{
    const auto url = DeejayLinks::musicUrl(text.trimmed());
    return url.isValid() ? url.toString(QUrl::FullyEncoded) : QString();
}

bool LinkBridge::isShort(const QString &text) const
{
    return DeejayLinks::shortUrl(text).isValid();
}

void LinkBridge::openUrl(const QStringList &urls)
{
    for (const auto &url : urls) {
        if (!normalise(url).isEmpty() || DeejayLinks::serviceWeb(DeejayLinks::webUrl(url))) {
            openUrl(url);
            return;
        }
    }
}

void LinkBridge::openUrl(const QString &url)
{
    const QString clean = normalise(url);
    if (clean.isEmpty()) {
        if (DeejayLinks::serviceWeb(DeejayLinks::webUrl(url)))
            openBrowser(url);
        return;
    }

    // The newest link supersedes any queued link. URLs stay in memory.
    pending_ = clean;
    emit pendingUrlChanged();
    emit received();
}

QString LinkBridge::takePending()
{
    const QString result = pending_;
    pending_.clear();
    emit pendingUrlChanged();
    return result;
}

bool LinkBridge::forward(const QString &text)
{
    const auto url = DeejayLinks::musicUrl(text);
    if (!url.isValid())
        return false;

    const auto call = openUrlMessage(serviceName(), objectPath(), url);
    return QDBusConnection::sessionBus().call(call, QDBus::Block, ForwardTimeoutMs).type()
        == QDBusMessage::ReplyMessage;
}

bool LinkBridge::openBrowser(const QString &text)
{
    if (browserBusy_)
        return false;

    auto url = DeejayLinks::musicUrl(text);
    if (!url.isValid()) {
        url = DeejayLinks::webUrl(text);
        if (!DeejayLinks::serviceWeb(url))
            return false;
    }

    browserBusy_ = true;
    emit browserBusyChanged();
    // Address the browser directly so this fallback cannot reopen our chooser.
    const auto call = openUrlMessage(BrowserService, QStringLiteral("/ui"), url);
    auto *watcher = new QDBusPendingCallWatcher(
        QDBusConnection::sessionBus().asyncCall(call, BrowserTimeoutMs), this);
    connect(watcher, &QDBusPendingCallWatcher::finished, this, [this, watcher] {
        const QDBusPendingReply<> result = *watcher;
        browserBusy_ = false;
        emit browserBusyChanged();
        emit browserOpened(!result.isError());
        watcher->deleteLater();
    });
    return true;
}

bool LinkBridge::resolveShort(const QString &text)
{
    const auto url = DeejayLinks::shortUrl(text);
    if (resolving_ || !url.isValid())
        return false;

    resolving_ = true;
    requests_ = 0;
    emit resolvingChanged();
    deadline_.start();
    requestShort(url);
    return true;
}

void LinkBridge::requestShort(const QUrl &url)
{
    // The resolver only needs redirect headers. It uses its own network
    // manager, without account cookies or reused credentials.
    QNetworkRequest request(url);
    request.setAttribute(QNetworkRequest::CookieLoadControlAttribute, QNetworkRequest::Manual);
    request.setAttribute(QNetworkRequest::CookieSaveControlAttribute, QNetworkRequest::Manual);
    request.setAttribute(QNetworkRequest::AuthenticationReuseAttribute, QNetworkRequest::Manual);
#if QT_VERSION >= QT_VERSION_CHECK(5,9,0)
    request.setAttribute(QNetworkRequest::RedirectPolicyAttribute, QNetworkRequest::ManualRedirectPolicy);
#endif
    ++requests_;
    auto *reply = network_.get(request);
    reply_ = reply;
    reply->setReadBufferSize(4096);
    connect(reply, &QNetworkReply::metaDataChanged, this, [this, reply] {
        inspectShortReply(reply);
    });
    connect(reply, &QNetworkReply::finished, this, [this, reply] {
        inspectShortReply(reply);
        if (reply_ == reply)
            finishResolution(QString());
    });
}

void LinkBridge::inspectShortReply(QNetworkReply *reply)
{
    // A cancelled or superseded reply must never resolve the current link.
    if (reply_ != reply)
        return;

    const int status = reply->attribute(QNetworkRequest::HttpStatusCodeAttribute).toInt();
    if (status < 200)
        return;
    if (!isRedirect(status)) {
        finishResolution(QString());
        return;
    }

    const auto location = reply->attribute(QNetworkRequest::RedirectionTargetAttribute).toUrl();
    const auto next = DeejayLinks::allowedRedirect(reply->url(), location);
    const auto canonical = DeejayLinks::canonical(next.toString(QUrl::FullyEncoded));
    if (canonical.isValid()) {
        finishResolution(canonical.toString(QUrl::FullyEncoded));
    } else if (next.isValid() && requests_ < MaxShortRequests) {
        discardReply();
        requestShort(next);
    } else {
        finishResolution(QString());
    }
}

void LinkBridge::discardReply()
{
    if (!reply_)
        return;

    auto *reply = reply_;
    reply_ = nullptr;
    reply->disconnect(this);
    reply->abort();
    reply->deleteLater();
}

void LinkBridge::finishResolution(const QString &url)
{
    if (!resolving_)
        return;

    deadline_.stop();
    discardReply();
    resolving_ = false;
    emit resolvingChanged();
    emit resolved(url);
}

void LinkBridge::cancelResolution()
{
    finishResolution(QString());
}
