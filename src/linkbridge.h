// SPDX-License-Identifier: AGPL-3.0-only
#pragma once
#include <QObject>
#include <QDBusAbstractAdaptor>
#include <QNetworkAccessManager>
#include <QNetworkReply>
#include <QTimer>
#include <QStringList>
#include <QVariantMap>

class LinkBridge : public QObject {
    Q_OBJECT
    Q_CLASSINFO("D-Bus Interface", "org.opendeezer.sailfish.OpenDeezer")
    Q_PROPERTY(QString pendingUrl READ pendingUrl NOTIFY pendingUrlChanged)
    Q_PROPERTY(bool resolving READ resolving NOTIFY resolvingChanged)
    Q_PROPERTY(bool browserBusy READ browserBusy NOTIFY browserBusyChanged)
public:
    explicit LinkBridge(QObject *parent = nullptr);
    QString pendingUrl() const { return pending_; }
    bool resolving() const { return resolving_; }
    bool browserBusy() const { return browserBusy_; }
    Q_INVOKABLE QString takePending();
    Q_INVOKABLE QString normalise(const QString &text) const;
    Q_INVOKABLE bool isShort(const QString &text) const;
    Q_INVOKABLE bool openBrowser(const QString &text);
    Q_INVOKABLE bool resolveShort(const QString &text);
    Q_INVOKABLE void cancelResolution();
    static bool forward(const QString &url);
    static QString objectPath();
    static QString serviceName();
public slots:
    Q_SCRIPTABLE void openUrl(const QStringList &urls);
    Q_SCRIPTABLE void openUrl(const QString &url);
signals:
    void pendingUrlChanged();
    void received();
    void resolvingChanged();
    void resolved(const QString &url);
    void browserBusyChanged();
    void browserOpened(bool ok);
private:
    void requestShort(const QUrl &url);
    void inspectShortReply(QNetworkReply *reply);
    void discardReply();
    void finishResolution(const QString &url);
    QNetworkAccessManager network_;
    QNetworkReply *reply_ = nullptr;
    QTimer deadline_;
    QString pending_;
    int requests_ = 0;
    bool resolving_ = false;
    bool browserBusy_ = false;
};

class LinkActivation : public QDBusAbstractAdaptor {
    Q_OBJECT
    Q_CLASSINFO("D-Bus Interface", "org.freedesktop.Application")
public:
    explicit LinkActivation(LinkBridge *bridge);

public slots:
    void Activate(const QVariantMap &platformData);
    void Open(const QStringList &urls, const QVariantMap &platformData);

private:
    LinkBridge *bridge_;
};
