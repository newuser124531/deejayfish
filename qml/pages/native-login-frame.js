// SPDX-License-Identifier: AGPL-3.0-only
// Privileged message bridge for this app's own private, user-authorised login.
// No content-event listeners, global cookie enumeration, or credential logging.
(function () {
    'use strict';
    addMessageListener('opendeezer:request-session', function (message) {
        var request = message && message.data && message.data.request;
        if (typeof request !== 'number' || request < 1 || request > 2147483647 || Math.floor(request) !== request) return;
        var result = {request: request};
        try {
            var doc = content.document;
            var principal = doc.nodePrincipal;
            var attrs = principal.originAttributes;
            var uri = principal.URI;
            if (content !== content.top || !attrs || attrs.privateBrowsingId !== 1 ||
                    !uri || uri.scheme !== 'https' || !/^(?:(?:www|account)\.)?deezer\.com$/.test(uri.asciiHost) ||
                    (uri.port !== -1 && uri.port !== 443)) throw new Error('scope');
            var services;
            if (typeof Services !== 'undefined' && Services.cookies) services = Services;
            else if (typeof ChromeUtils !== 'undefined' && typeof ChromeUtils.importESModule === 'function') {
                try { services = ChromeUtils.importESModule('resource://gre/modules/Services.sys.mjs').Services; } catch (_) {}
            }
            if (!services) services = Components.utils.import('resource://gre/modules/Services.jsm', {}).Services;
            var list = services.cookies.getCookiesFromHost('deezer.com', attrs);
            var found = [], sawArl = false;
            function accept(c) {
                if (c.QueryInterface) c = c.QueryInterface(Components.interfaces.nsICookie);
                if (c.name === 'arl') sawArl = true;
                if (c.name !== 'arl' || !c.isSecure || !/^(\.?deezer\.com|www\.deezer\.com)$/.test(c.host) ||
                        c.path !== '/' || (!c.isSession && Number(c.expiry) <= Date.now()/1000)) return;
                var a = c.originAttributes;
                if (!a || a.privateBrowsingId !== 1 || Object.keys(attrs).some(function (key) {return attrs[key] !== a[key];}) ||
                        Object.keys(a).some(function (key) {return attrs[key] !== a[key];})) return;
                if (typeof c.value === 'string' && /^[\x21\x23-\x2b\x2d-\x3a\x3c-\x5b\x5d-\x7e]{1,4096}$/.test(c.value)) found.push(c.value);
            }
            if (list && typeof list.hasMoreElements === 'function') {
                while (list.hasMoreElements()) accept(list.getNext());
            } else if (list && typeof list.length === 'number') {
                for (var i=0; i<list.length; i++) accept(typeof list.queryElementAt === 'function' ? list.queryElementAt(i, Components.interfaces.nsICookie) : list[i]);
            } else throw new Error('unsupported');
            if (found.length === 1) result.session = found[0];
            else if (found.length === 0 && !sawArl) result.pending = true;
        } catch (_) { result = {request: request}; }
        sendAsyncMessage('opendeezer:session-result', result);
    });
}());
