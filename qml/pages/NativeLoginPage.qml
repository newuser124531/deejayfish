// SPDX-License-Identifier: AGPL-3.0-only
import QtQuick 2.0
import Sailfish.Silica 1.0
import "../components/Locale.js" as I18n
import Sailfish.WebView 1.0
WebViewPage {
    id: page
    property bool bridgeReady: false
    property bool waiting: false
    property bool blocked: false
    property int requestNumber: 0
    property int attempts: 0
    property string attemptUrl: ""
    property bool verifying: false
    property bool awaitingReply: false
    function cancelCapture(){if(deadline)deadline.stop();if(settle)settle.stop();waiting=false;awaitingReply=false;attempts=0;attemptUrl=""}
    function canCapture(){return status===PageStatus.Active&&bridgeReady&&!blocked&&!engine.savedSession&&!engine.connecting&&!view.loading&&captureOrigin(view.url)&&String(view.url)===attemptUrl}
    function requestCapture(){
        if(!waiting||!canCapture()){cancelCapture();notice="Finish logging in, then tap Finish sign-in.";return}
        attempts++;requestNumber++;awaitingReply=true;deadline.restart();view.sendAsyncMessage("opendeezer:request-session", {"request":requestNumber})
    }
    function startCapture(){attemptUrl=String(view.url);attempts=0;waiting=true;notice="Checking sign-in…";settle.restart()}
    Timer { id: settle; interval: 700; repeat: false; onTriggered: page.requestCapture() }
    onStatusChanged: if(status!==PageStatus.Active)cancelCapture()
    Connections { target: engine; onAccountChanged: {
        if(!page.verifying||engine.connecting)return
        page.verifying=false
        if(page.status!==PageStatus.Active)return
        if(engine.connected){pageStack.pop();return}
        page.notice=engine.message||"Deezer could not verify your sign-in. Retry or choose another sign-in method."
    } }
    property string notice: "Sign in with your Deezer email and password."
    function firstParty(u) { return /^https:\/\/(www\.deezer\.com|deezer\.com|auth\.deezer\.com|account\.deezer\.com)(:443)?([\/?#]|$)/i.test(String(u)) }
    function captureOrigin(u) { return /^https:\/\/(www\.deezer\.com|deezer\.com|account\.deezer\.com)(:443)?([\/?#]|$)/i.test(String(u)) }
    Timer { id: deadline; interval: 8000; onTriggered: { page.cancelCapture(); page.notice="The private login bridge did not respond. Retry or choose another sign-in method." } }
    Column {
        id: controls; anchors.top: parent.top; anchors.left: parent.left; anchors.right: parent.right
        anchors.topMargin: Screen.hasCutouts && page.height>=page.width ? Math.max(Theme.itemSizeSmall/2, Screen.topCutout.y+Screen.topCutout.height+Theme.paddingSmall) : 0
        spacing: Theme.paddingSmall
        PageHeader { title: "Deezer sign-in" }
        Label { x: Theme.horizontalPageMargin; width: parent.width-2*x; font.pixelSize: Theme.fontSizeExtraSmall; wrapMode: Text.Wrap; text: page.notice }
        Button { anchors.horizontalCenter: parent.horizontalCenter; text: page.waiting||page.verifying ? "Checking session" : "Finish sign-in"; visible: !page.blocked; enabled: page.bridgeReady && !page.waiting && !page.verifying && !engine.savedSession && !engine.connecting && !view.loading && page.captureOrigin(view.url); onClicked: page.startCapture() }
        Button { anchors.horizontalCenter: parent.horizontalCenter; visible: page.blocked; text: I18n.t(engine.uiLanguage,"Retry"); onClicked: { page.blocked=false; page.notice="Sign in with your Deezer email and password."; view.load("https://account.deezer.com/en/login/") } }
    }
    WebView {
        id: view; anchors.top: controls.bottom; anchors.bottom: parent.bottom; anchors.left: parent.left; anchors.right: parent.right
        privateMode: true
        url: "https://account.deezer.com/en/login/"
        onViewInitialized: { view.loadFrameScript(Qt.resolvedUrl("native-login-frame.js")); view.addMessageListener("opendeezer:session-result"); page.bridgeReady=true }
        onUrlChanged: { if(page.waiting){page.cancelCapture();page.notice="Finish logging in, then tap Finish sign-in."} if (!page.firstParty(url) && String(url)!=="about:blank" && String(url)!=="" && url!==undefined && url!==null) { page.cancelCapture(); page.blocked=true; view.stop(); page.notice="This sign-in method is unavailable. Retry or choose another sign-in method."; view.load("about:blank") } }
        onRecvAsyncMessage: {
            if (message!=="opendeezer:session-result" || !page.waiting || !page.awaitingReply || page.status!==PageStatus.Active || !data || data.request!==page.requestNumber) return
            deadline.stop();page.awaitingReply=false
            if(!page.canCapture()){page.cancelCapture();return}
            if(data.pending===true&&data.session===undefined&&page.attempts<3){settle.restart();return}
            page.cancelCapture()
            if (!page.captureOrigin(view.url) || engine.savedSession || engine.connecting || !data || typeof data.session!=="string" || !/^[\x21\x23-\x2b\x2d-\x3a\x3c-\x5b\x5d-\x7e]{1,4096}$/.test(data.session)) { page.notice="No verified private Deezer session available yet. Finish logging in or use the fallback."; return }
            page.verifying=true;page.notice="Verifying Deezer account…";engine.login(data.session)
            // Immediate validation rejection may not emit accountChanged.
            if(page.verifying&&!engine.connecting&&!engine.connected){page.verifying=false;page.notice=engine.message||"Sign-in could not be verified. Retry."}
        }
    }
}
