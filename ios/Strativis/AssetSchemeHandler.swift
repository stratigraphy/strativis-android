import Foundation
import WebKit

/// Serves the web app (the www folder in the app bundle) at
/// strativis://app/. A fixed origin keeps the saved sections (localStorage,
/// IndexedDB) between launches and updates. This replaces the local HTTP
/// server of the Android app (AssetServer.java).
final class AssetSchemeHandler: NSObject, WKURLSchemeHandler {

    static let scheme = "strativis"
    static let startURL = URL(string: "strativis://app/index.html")!

    /// The iOS edition of the shared web app, served in place of www/edition.js
    /// (which carries the PayPal donation link of the direct Android build).
    /// App Store Review Guideline 3.1.1: no external donation link, so no
    /// support menu item and no rating link to another store either.
    static let iosEdition = """
        // iOS (App Store) edition, served by AssetSchemeHandler.swift in place of edition.js
        export const PLAY_STORE = false;
        export const SUPPORT_URL = '';
        export const SUPPORT_MENU_TEXT = '';
        export const ABOUT_FOOT_TEXT = 'About';
        export function editionSupportBlock() {
          return `<p><b>Strativis is free.</b> No adverts, no account, no data leaves your phone.</p>`;
        }

        """

    private let root: URL
    private let rootPrefix: String
    private var stopped = Set<ObjectIdentifier>()

    init(root: URL) {
        let resolved = root.resolvingSymlinksInPath().standardizedFileURL
        self.root = resolved
        self.rootPrefix = resolved.path.hasSuffix("/") ? resolved.path : resolved.path + "/"
    }

    static func mime(_ path: String) -> String {
        let p = path.lowercased()
        if p.hasSuffix(".html") { return "text/html; charset=utf-8" }
        if p.hasSuffix(".js") || p.hasSuffix(".mjs") { return "text/javascript; charset=utf-8" }
        if p.hasSuffix(".css") { return "text/css; charset=utf-8" }
        if p.hasSuffix(".json") { return "application/json; charset=utf-8" }
        if p.hasSuffix(".wasm") { return "application/wasm" }
        if p.hasSuffix(".txt") || p.hasSuffix(".r") { return "text/plain; charset=utf-8" }
        if p.hasSuffix(".png") { return "image/png" }
        if p.hasSuffix(".jpg") || p.hasSuffix(".jpeg") { return "image/jpeg" }
        if p.hasSuffix(".svg") { return "image/svg+xml" }
        if p.hasSuffix(".ico") { return "image/x-icon" }
        return "application/octet-stream"
    }

    func webView(_ webView: WKWebView, start urlSchemeTask: WKURLSchemeTask) {
        let key = ObjectIdentifier(urlSchemeTask)
        defer { stopped.remove(key) }
        guard !stopped.contains(key) else {
            return
        }
        guard let url = urlSchemeTask.request.url else {
            urlSchemeTask.didFailWithError(URLError(.badURL))
            return
        }
        if urlSchemeTask.request.httpMethod?.uppercased() == "OPTIONS" {
            send(urlSchemeTask, key: key, url: url, status: 204, type: "text/plain; charset=utf-8", body: Data())
            return
        }
        // url.path is already percent-decoded and has no query or fragment
        var path = url.path
        while path.hasPrefix("/") {
            path.removeFirst()
        }
        if path.isEmpty || path.hasSuffix("/") {
            path += "index.html"
        }
        if path == "edition.js" {
            let head = urlSchemeTask.request.httpMethod?.uppercased() == "HEAD"
            send(urlSchemeTask, key: key, url: url, status: 200, type: AssetSchemeHandler.mime(path),
                 body: Data(AssetSchemeHandler.iosEdition.utf8), headOnly: head)
            return
        }
        let file = root.appendingPathComponent(path).resolvingSymlinksInPath().standardizedFileURL
        let inside = !path.contains("..") && file.path.hasPrefix(rootPrefix)
        guard inside, let body = try? Data(contentsOf: file) else {
            send(urlSchemeTask, key: key, url: url, status: 404, type: "text/plain; charset=utf-8",
                 body: Data("not found: \(path)".utf8))
            return
        }
        let head = urlSchemeTask.request.httpMethod?.uppercased() == "HEAD"
        send(urlSchemeTask, key: key, url: url, status: 200, type: AssetSchemeHandler.mime(path),
             body: body, headOnly: head)
    }

    func webView(_ webView: WKWebView, stop urlSchemeTask: WKURLSchemeTask) {
        stopped.insert(ObjectIdentifier(urlSchemeTask))
    }

    private func send(_ task: WKURLSchemeTask, key: ObjectIdentifier, url: URL, status: Int, type: String,
                      body: Data, headOnly: Bool = false) {
        guard !stopped.contains(key) else {
            return
        }
        let headers = [
            "Content-Type": type,
            "Content-Length": String(body.count),
            "Cache-Control": "no-cache",
            "Access-Control-Allow-Origin": "*",
            "Access-Control-Allow-Methods": "GET, HEAD, OPTIONS",
            "Access-Control-Allow-Headers": "*"
        ]
        guard let response = HTTPURLResponse(url: url, statusCode: status, httpVersion: "HTTP/1.1",
                                             headerFields: headers) else {
            task.didFailWithError(URLError(.cannotParseResponse))
            return
        }
        task.didReceive(response)
        if !body.isEmpty && !headOnly {
            task.didReceive(body)
        }
        task.didFinish()
    }
}
