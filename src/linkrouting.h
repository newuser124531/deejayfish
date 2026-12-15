// SPDX-License-Identifier: AGPL-3.0-only
#pragma once
#include <QRegularExpression>
#include <QStringList>
#include <QUrl>

namespace DeejayLinks {
// Validate before dispatch. The general browser route preserves ordinary web URLs;
// the music route accepts only explicitly enumerated service hosts and entity paths.
inline QUrl webUrl(const QString &text) {
    if (text.isEmpty() || text.size()>4096 || text.contains('\\')) return {};
    for (const QChar c : text) if (c.unicode()<=0x20 || c.unicode()==0x7f) return {};
    const QUrl u(text,QUrl::StrictMode);
    if (!u.isValid() || u.host().isEmpty() || u.authority().contains(QLatin1Char('@')) ||
        (u.scheme()!=QStringLiteral("http") && u.scheme()!=QStringLiteral("https"))) return {};
    return u;
}
inline bool shortHost(const QString &host) {
    return host==QStringLiteral("link.deezer.com") || host==QStringLiteral("deezer.page.link") || host==QStringLiteral("dzr.page.link");
}
inline bool serviceWeb(const QUrl &u) {
    return u.isValid() && (u.host()==QStringLiteral("deezer.com") || u.host()==QStringLiteral("www.deezer.com") || shortHost(u.host()));
}
inline QUrl canonical(const QString &text) {
    if (text.isEmpty() || text.size()>4096 || text.contains('\\')) return {};
    for (const QChar c : text) if (c.unicode()<=0x20 || c.unicode()==0x7f) return {};
    // Entity IDs and short-link tokens never require percent-encoded paths.
    if (text.section(QLatin1Char('?'),0,0).section(QLatin1Char('#'),0,0).contains(QLatin1Char('%'))) return {};
    const QUrl web=webUrl(text);
    const QUrl raw(text,QUrl::StrictMode);
    const bool custom=raw.isValid() && raw.scheme()==QStringLiteral("deezer") && !raw.authority().contains(QLatin1Char('@')) && raw.port()==-1 && text.size()<=4096 && !text.contains('\\');
    if (!web.isValid() && !custom) return {};
    QString path;
    if (custom) path="/"+raw.host()+raw.path(QUrl::FullyEncoded);
    else {
        if (web.port()!=-1 || (web.host()!=QStringLiteral("www.deezer.com") && web.host()!=QStringLiteral("deezer.com"))) return {};
        path=web.path(QUrl::FullyEncoded);
    }
    static const QRegularExpression entity(QStringLiteral("^/(?:[a-zA-Z]{2}(?:-[a-zA-Z]{2})?/)?(track|album|artist|playlist|show|podcast)/([1-9][0-9]{0,18})/?$"),QRegularExpression::CaseInsensitiveOption);
    const auto match=entity.match(path);
    if (!match.hasMatch()) return {};
    return QUrl(QStringLiteral("https://www.deezer.com/")+match.captured(1).toLower()+"/"+match.captured(2));
}
inline QUrl shortUrl(const QString &text) {
    if (text.section(QLatin1Char('?'),0,0).section(QLatin1Char('#'),0,0).contains(QLatin1Char('%'))) return {};
    QUrl url=webUrl(text);
    if (!url.isValid() || url.scheme()!=QStringLiteral("https") || url.port()!=-1 || !shortHost(url.host())) return {};
    static const QRegularExpression path(QStringLiteral("^/[A-Za-z0-9_-]+(?:/[A-Za-z0-9_-]+)*/?$"));
    if (!path.match(url.path(QUrl::FullyEncoded)).hasMatch()) return {};
    url.setQuery(QString());url.setFragment(QString());return url;
}
inline QUrl musicUrl(const QString &text) {
    const auto direct=canonical(text);
    return direct.isValid()?direct:shortUrl(text);
}
inline QUrl allowedRedirect(const QUrl &base,const QUrl &location) {
    if (location.isEmpty()) return {};
    const QUrl next=base.resolved(location);
    if (next.scheme()!=QStringLiteral("https")) return {};
    return musicUrl(next.toString(QUrl::FullyEncoded));
}
}
