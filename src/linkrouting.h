// SPDX-License-Identifier: AGPL-3.0-only
#pragma once

#include <QRegularExpression>
#include <QUrl>
#include <QUrlQuery>

namespace DeejayLinks {

inline QUrl parsedUrl(const QString &text)
{
    if (text.isEmpty() || text.size() > 4096 || text.contains('\\'))
        return {};
    for (const QChar character : text) {
        if (character.unicode() <= 0x20 || character.unicode() == 0x7f)
            return {};
    }

    const QUrl url(text, QUrl::StrictMode);
    if (!url.isValid() || url.host().isEmpty() || url.authority().contains(QLatin1Char('@')))
        return {};
    return url;
}

inline bool isWeb(const QUrl &url)
{
    return url.scheme() == QStringLiteral("http") || url.scheme() == QStringLiteral("https");
}

inline QUrl webUrl(const QString &text)
{
    const QUrl url = parsedUrl(text);
    return isWeb(url) ? url : QUrl();
}

inline bool catalogHost(const QString &host)
{
    return host == QStringLiteral("deezer.com") || host == QStringLiteral("www.deezer.com");
}

inline bool shortHost(const QString &host)
{
    return host == QStringLiteral("link.deezer.com") ||
           host == QStringLiteral("deezer.page.link") ||
           host == QStringLiteral("dzr.page.link");
}

inline bool serviceWeb(const QUrl &url)
{
    return url.isValid() && (catalogHost(url.host()) || shortHost(url.host()));
}

inline bool hasPlainPath(const QString &text)
{
    // Entity IDs and share tokens use ASCII paths. Check the supplied string
    // before QUrl can normalise a percent-encoded path.
    return !text.section(QLatin1Char('?'), 0, 0).section(QLatin1Char('#'), 0, 0)
        .contains(QLatin1Char('%'));
}

inline QUrl canonical(const QString &text)
{
    if (!hasPlainPath(text))
        return {};
    const QUrl url = parsedUrl(text);
    if (!url.isValid() || url.port() != -1)
        return {};

    QString path = url.path(QUrl::FullyEncoded);
    if (url.scheme() == QStringLiteral("deezer"))
        path.prepend(QLatin1Char('/') + url.host());
    else if (!isWeb(url) || !catalogHost(url.host()))
        return {};

    static const QRegularExpression entity(
        QStringLiteral("^/(?:[a-zA-Z]{2}(?:-[a-zA-Z]{2})?/)?(track|album|artist|playlist|show|podcast)/([1-9][0-9]{0,18})/?$"),
        QRegularExpression::CaseInsensitiveOption);
    const auto match = entity.match(path);
    if (!match.hasMatch())
        return {};
    return QUrl(QStringLiteral("https://www.deezer.com/") + match.captured(1).toLower() +
                QLatin1Char('/') + match.captured(2));
}

inline QUrl shortUrl(const QString &text)
{
    if (!hasPlainPath(text))
        return {};
    QUrl url = webUrl(text);
    if (!url.isValid() || url.scheme() != QStringLiteral("https") ||
        url.port() != -1 || !shortHost(url.host()))
        return {};

    static const QRegularExpression path(QStringLiteral("^/[A-Za-z0-9_-]+(?:/[A-Za-z0-9_-]+)*/?$"));
    if (!path.match(url.path(QUrl::FullyEncoded)).hasMatch())
        return {};
    url.setQuery(QString());
    url.setFragment(QString());
    return url;
}

inline QUrl musicUrl(const QString &text)
{
    const QUrl direct = canonical(text);
    return direct.isValid() ? direct : shortUrl(text);
}

inline QUrl allowedRedirect(const QUrl &base, const QUrl &location)
{
    if (location.isEmpty())
        return {};
    const QUrl next = base.resolved(location);
    if (next.scheme() != QStringLiteral("https"))
        return {};

    const QString encoded = next.toString(QUrl::FullyEncoded);
    const QUrl direct = musicUrl(encoded);
    if (direct.isValid())
        return direct;

    // Deezer's share landing page embeds its destination in a query parameter.
    // Use the validated item URL without requesting the landing page itself.
    if (!webUrl(encoded).isValid() || next.host() != QStringLiteral("link.deezer.com") ||
        next.port() != -1 || next.path() != QStringLiteral("/"))
        return {};

    const auto destinations = QUrlQuery(next).allQueryItemValues(QStringLiteral("dest"), QUrl::FullyDecoded);
    if (destinations.size() != 1 || webUrl(destinations.first()).scheme() != QStringLiteral("https"))
        return {};
    return canonical(destinations.first());
}

} // namespace DeejayLinks
