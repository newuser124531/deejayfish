// SPDX-License-Identifier: AGPL-3.0-only
// Run with the actual Qt 5 SDK as part of the RPM build; no network or D-Bus.
#include "../src/linkrouting.h"
#include <QCoreApplication>
#include <iostream>
using namespace DeejayLinks;
int main(int argc,char **argv) {
    QCoreApplication app(argc,argv);
    int failures=0;
    const auto check=[&](bool ok,const char *label){if(!ok){std::cerr<<label<<'\n';++failures;}};
    const QString direct="https://www.deezer.com/track/1042382";
    const QString shortLink="https://link.deezer.com/s/ExampleShareToken123";
    check(canonical(direct).toString()==direct,"direct track");
    check(canonical("https://deezer.com/pt/album/123?utm_source=share#x").toString()=="https://www.deezer.com/album/123","locale and tracking");
    check(canonical("deezer://artist/123").toString()=="https://www.deezer.com/artist/123","custom scheme");
    check(canonical("https://www.deezer.com/playlist/42").isValid(),"playlist");
    check(canonical("https://www.deezer.com/show/42").isValid(),"show");
    check(shortUrl(shortLink+"?utm_source=share#x").toString()==shortLink,"short URL cleanup");
    check(shortUrl("https://deezer.page.link/Example123").isValid(),"legacy share host");
    for(const QString &u:QStringList{"https://deezer.com.example.org/track/1","https://www.deezer.com@evil.example/track/1","https://evil.example@deezer.com/track/1","https://@deezer.com/track/1","https://deezer.com:443/track/1","https://deezer.com/track/%31","https://deezer.com/track/0","https://deezer.com/track/1/extra","https://link.deezer.com.evil.example/s/a","http://link.deezer.com/s/a","https://link.deezer.com:443/s/a","file:///etc/passwd","https://www.deezer.com/login"})
        check(!musicUrl(u).isValid(),"reject unsupported or malformed URL");
    const QUrl base(shortLink);
    check(allowedRedirect(base,QUrl(direct)).toString()==direct,"direct redirect");
    check(allowedRedirect(base,QUrl("/s/other")).toString()=="https://link.deezer.com/s/other","relative share redirect");
    for(const QString &u:QStringList{"https://example.org/track/1","http://www.deezer.com/track/1","https://www.deezer.com:8443/track/1","https://deezer.com@evil.example/track/1","file:///tmp/x"})
        check(!allowedRedirect(base,QUrl(u)).isValid(),"reject unsafe redirect");
    if(!failures)std::cout<<"Qt Deezer link routing fixtures passed.\n";
    return failures?1:0;
}
