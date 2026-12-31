// SPDX-License-Identifier: AGPL-3.0-only
// macOS-only, user-initiated assisted sign-in. No credential in argv or logs.
import AppKit
import WebKit
import Foundation

final class Login: NSObject, NSApplicationDelegate, WKNavigationDelegate, WKUIDelegate {
    let target: String
    let socket: String
    var window: NSWindow!
    var view: WKWebView!
    var message: NSTextField!
    var send: NSButton!
    init(_ target: String, _ socket: String) { self.target = target; self.socket = socket }
    func applicationDidFinishLaunching(_ notification: Notification) {
        let config = WKWebViewConfiguration()
        config.websiteDataStore = .nonPersistent()
        view = WKWebView(frame: .zero, configuration: config)
        view.navigationDelegate = self; view.uiDelegate = self
        let content = NSView()
        message = NSTextField(labelWithString: "Sign in on Deezer, then send this session to your Jolla.")
        message.lineBreakMode = .byTruncatingTail
        send = NSButton(title: "Send session to Jolla", target: self, action: #selector(transfer))
        let bar = NSStackView(views: [message,send]); bar.orientation = .horizontal; bar.spacing = 12
        bar.translatesAutoresizingMaskIntoConstraints = false; view.translatesAutoresizingMaskIntoConstraints = false
        content.addSubview(bar); content.addSubview(view)
        NSLayoutConstraint.activate([bar.topAnchor.constraint(equalTo:content.topAnchor,constant:12),bar.leadingAnchor.constraint(equalTo:content.leadingAnchor,constant:12),bar.trailingAnchor.constraint(equalTo:content.trailingAnchor,constant:-12),view.topAnchor.constraint(equalTo:bar.bottomAnchor,constant:12),view.bottomAnchor.constraint(equalTo:content.bottomAnchor),view.leadingAnchor.constraint(equalTo:content.leadingAnchor),view.trailingAnchor.constraint(equalTo:content.trailingAnchor)])
        window = NSWindow(contentRect:NSRect(x:0,y:0,width:960,height:720),styleMask:[.titled,.closable,.resizable],backing:.buffered,defer:false)
        window.title = "Newuser Deejay D — private sign-in"; window.contentView=content; window.center(); window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps:true)
        view.load(URLRequest(url:URL(string:"https://www.deezer.com/login")!))
    }
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }
    static func deezer(_ url: URL?) -> Bool {
        guard let u=url, u.scheme == "https", u.user == nil, let h=u.host?.lowercased(), u.port == nil || u.port == 443 else { return false }
        return h == "deezer.com" || h.hasSuffix(".deezer.com")
    }
    // No custom certificate exceptions. Keep first sign-in restricted to Deezer;
    // external identity-provider sign-in remains a manual fallback.
    func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction, decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
        decisionHandler(Self.deezer(navigationAction.request.url) ? .allow : .cancel)
    }
    func webView(_ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration, for navigationAction: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
        if Self.deezer(navigationAction.request.url) { webView.load(navigationAction.request) }; return nil
    }
    @objc func transfer() {
        guard Self.deezer(view.url) else { message.stringValue="Return to Deezer first."; return }
        send.isEnabled=false
        view.configuration.websiteDataStore.httpCookieStore.getAllCookies { [weak self] cookies in
            guard let self=self else {return}
            let values=Set(cookies.filter { c in
                let h=c.domain.lowercased().trimmingCharacters(in:CharacterSet(charactersIn:"."))
                return c.name=="arl" && c.isSecure && ["deezer.com","www.deezer.com","auth.deezer.com"].contains(h) && (c.expiresDate == nil || c.expiresDate! > Date())
            }.map{$0.value})
            guard values.count==1, let secret=values.first, !secret.isEmpty, secret.utf8.count<=4096, secret.utf8.allSatisfy({$0>=33 && $0<=126 && $0 != 59}) else {self.message.stringValue="No unambiguous Deezer session. Finish sign-in or use manual entry.";self.send.isEnabled=true;return}
            let p=Process();p.executableURL=URL(fileURLWithPath:"/usr/bin/ssh")
            // Exact private directory. Refuse replacing existing session or inbox.
            let remote = #"set -eu; umask 077; d="$HOME/.local/share/org.opendeezer.sailfish/OpenDeezer"; test -d "$d" && test ! -L "$d" && test ! -e "$d/session" && test ! -L "$d/session" && test ! -e "$d/session-inbox" && test ! -L "$d/session-inbox"; t=$(mktemp "$d/.session-inbox.XXXXXX"); trap 'rm -f "$t"' EXIT; cat > "$t"; test "$(wc -c < "$t")" -le 4096 && test -s "$t"; chmod 600 "$t"; ln "$t" "$d/session-inbox""#
            p.arguments=["-o","BatchMode=yes","-S",self.socket,self.target,remote]
            let input=Pipe();p.standardInput=input;p.standardOutput=FileHandle.nullDevice;p.standardError=FileHandle.nullDevice
            p.terminationHandler={ p in DispatchQueue.main.async { self.message.stringValue=p.terminationStatus==0 ? "Transferred. Select Import Mac sign-in in Newuser Deejay D." : "Transfer failed; no existing account was replaced."; if p.terminationStatus != 0 {self.send.isEnabled=true} } }
            do { try p.run(); input.fileHandleForWriting.write(Data(secret.utf8)); input.fileHandleForWriting.closeFile() } catch {self.message.stringValue="SSH transfer failed."; self.send.isEnabled=true}
        }
    }
}
let args=CommandLine.arguments
if args.count != 3 { exit(2) }
let app=NSApplication.shared
app.setActivationPolicy(.regular)
let login=Login(args[1],args[2]);app.delegate=login;app.run()
