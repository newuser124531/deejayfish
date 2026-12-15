// SPDX-License-Identifier: AGPL-3.0-only
// Only numeric service entities on canonical, explicit hosts. Query/fragment ignored.
function parse(value) {
    var text=String(value||"").trim();
    if(text.length>2048 || /[\s\\]/.test(text))return null;
    var m=/^https:\/\/(?:www\.)?deezer\.com\/(?:[a-z]{2}(?:-[a-z]{2})?\/)?(track|album|artist|playlist|show|podcast)\/([1-9][0-9]{0,18})\/?(?:[?#].*)?$/i.exec(text);
    if(!m)m=/^deezer:\/\/(track|album|artist|playlist|show|podcast)\/([1-9][0-9]{0,18})\/?(?:[?#].*)?$/i.exec(text);
    if(!m)return null;
    var type=m[1].toLowerCase();return {kind:type==="show"||type==="podcast"?"episodes":type,id:m[2]};
}
