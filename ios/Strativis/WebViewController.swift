import CoreLocation
import CoreMotion
import UIKit
import WebKit

/// Forwards WKScriptMessageHandler calls weakly so WKUserContentController
/// does not keep WebViewController alive in a retain cycle.
private final class ScriptMessageProxy: NSObject, WKScriptMessageHandler {
    weak var target: WKScriptMessageHandler?
    init(_ target: WKScriptMessageHandler) {
        self.target = target
    }
    func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
        target?.userContentController(userContentController, didReceive: message)
    }
}

/// The one screen of the app: the web view, plus the native functions the
/// page calls. The page talks to window.AndroidBridge, as in the Android app,
/// so the web code is shared unchanged between Android and iOS.
final class WebViewController: UIViewController {

    private static let brand = UIColor(red: 0x1f / 255.0, green: 0x3a / 255.0, blue: 0x4d / 255.0, alpha: 1)

    private var webView: WKWebView!
    private var bottomConstraint: NSLayoutConstraint!
    private let motion = CMMotionManager()
    private let location = CLLocationManager()
    private var orientationActive = false
    private var geoRequests: [Int] = []
    private var saveName = ""

    override var preferredStatusBarStyle: UIStatusBarStyle {
        return .lightContent
    }

    override var supportedInterfaceOrientations: UIInterfaceOrientationMask {
        if orientationActive {
            return .portrait
        }
        return UIDevice.current.userInterfaceIdiom == .pad ? .all : .allButUpsideDown
    }

    private func refreshOrientationLock() {
        if #available(iOS 16.0, *) {
            setNeedsUpdateOfSupportedInterfaceOrientations()
            if orientationActive && UIDevice.current.userInterfaceIdiom == .phone {
                view.window?.windowScene?.requestGeometryUpdate(.iOS(interfaceOrientations: .portrait))
            }
        } else {
            UIViewController.attemptRotationToDeviceOrientation()
        }
    }

    private var motionAvailable: Bool {
        return motion.isDeviceMotionAvailable
    }

    private var compassAvailable: Bool {
        return CMMotionManager.availableAttitudeReferenceFrames().contains(.xMagneticNorthZVertical)
    }

    deinit {
        NotificationCenter.default.removeObserver(self)
        motion.stopDeviceMotionUpdates()
        webView?.configuration.userContentController.removeScriptMessageHandler(forName: "strativis")
    }

    // Set-up ####

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = WebViewController.brand

        let www = (Bundle.main.resourceURL ?? Bundle.main.bundleURL).appendingPathComponent("www", isDirectory: true)
        let config = WKWebViewConfiguration()
        config.websiteDataStore = .default()
        config.setURLSchemeHandler(AssetSchemeHandler(root: www), forURLScheme: AssetSchemeHandler.scheme)
        config.userContentController.add(ScriptMessageProxy(self), name: "strativis")
        config.userContentController.addUserScript(
            WKUserScript(source: bridgeScript(), injectionTime: .atDocumentStart, forMainFrameOnly: true))
        config.userContentController.addUserScript(
            WKUserScript(source: WebViewController.viewportScript, injectionTime: .atDocumentEnd, forMainFrameOnly: true))

        webView = WKWebView(frame: .zero, configuration: config)
        webView.navigationDelegate = self
        webView.uiDelegate = self
        webView.allowsLinkPreview = false
        webView.scrollView.contentInsetAdjustmentBehavior = .never
        webView.scrollView.bounces = false
        #if DEBUG
        if #available(iOS 16.4, *) {
            webView.isInspectable = true
        }
        #endif
        webView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(webView)
        // Below the status bar (brand colour behind it); down to the screen edge
        // when the keyboard is closed (safe-area-inset-bottom pads the tab bar),
        // and lifted above the software keyboard when typing.
        bottomConstraint = webView.bottomAnchor.constraint(equalTo: view.bottomAnchor)
        NSLayoutConstraint.activate([
            webView.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            webView.leadingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.leadingAnchor),
            webView.trailingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.trailingAnchor),
            bottomConstraint
        ])

        location.delegate = self
        location.desiredAccuracy = kCLLocationAccuracyBest
        let nc = NotificationCenter.default
        nc.addObserver(self, selector: #selector(appDidEnterBackground),
                       name: UIApplication.didEnterBackgroundNotification, object: nil)
        nc.addObserver(self, selector: #selector(appWillEnterForeground),
                       name: UIApplication.willEnterForegroundNotification, object: nil)
        nc.addObserver(self, selector: #selector(keyboardWillChangeFrame(_:)),
                       name: UIResponder.keyboardWillChangeFrameNotification, object: nil)

        webView.load(URLRequest(url: AssetSchemeHandler.startURL))
    }

    @objc private func appDidEnterBackground() {
        motion.stopDeviceMotionUpdates()
    }

    @objc private func appWillEnterForeground() {
        if orientationActive {
            beginMotionUpdates()
        }
    }

    @objc private func keyboardWillChangeFrame(_ note: Notification) {
        guard let end = (note.userInfo?[UIResponder.keyboardFrameEndUserInfoKey] as? NSValue)?.cgRectValue else {
            return
        }
        let local = view.convert(end, from: nil)
        let overlap = max(0, view.bounds.maxY - local.minY)
        guard bottomConstraint.constant != -overlap else {
            return
        }
        let duration = (note.userInfo?[UIResponder.keyboardAnimationDurationUserInfoKey] as? Double) ?? 0.25
        bottomConstraint.constant = -overlap
        UIView.animate(withDuration: duration) {
            self.view.layoutIfNeeded()
        }
    }

    // JavaScript side of the bridge ####

    /// window.AndroidBridge with the same functions as the Android app, and
    /// navigator.geolocation answered by the phone's location service.
    private func bridgeScript() -> String {
        return """
        (function () {
          window.__strativisIOS = true;
          var MOTION = \(motionAvailable ? "true" : "false");
          function post(msg) { window.webkit.messageHandlers.strativis.postMessage(msg); }
          window.AndroidBridge = {
            startOrientation: function () { if (!MOTION) { return false; } post({ type: 'startOrientation' }); return true; },
            stopOrientation: function () { post({ type: 'stopOrientation' }); },
            donationsEnabled: function () { return false; },
            saveFile: function (name, mime, base64) { post({ type: 'saveFile', name: String(name), mime: String(mime), data: base64 }); }
          };
          var seq = 0;
          var calls = {};
          window.__strativisGeoArm = function (id) {
            var call = calls[id];
            if (!call) { return; }
            clearTimeout(call.timer);
            call.timer = setTimeout(function () { window.__strativisGeo(id, false, 3, 'Timeout'); }, call.ms);
          };
          window.__strativisGeo = function (id, ok, a, b, c, d) {
            var call = calls[id];
            if (!call) { return; }
            delete calls[id];
            clearTimeout(call.timer);
            if (ok) {
              call.success({ coords: { latitude: a, longitude: b, altitude: c, accuracy: d, altitudeAccuracy: null,
                heading: null, speed: null }, timestamp: Date.now() });
            } else if (call.error) {
              call.error({ code: a, message: b, PERMISSION_DENIED: 1, POSITION_UNAVAILABLE: 2, TIMEOUT: 3 });
            }
          };
          var geo = {
            getCurrentPosition: function (success, error, options) {
              var id = ++seq;
              var ms = options && options.timeout > 0 ? options.timeout : 30000;
              calls[id] = { success: success, error: error, ms: ms,
                timer: setTimeout(function () { window.__strativisGeo(id, false, 3, 'Timeout'); }, ms + 30000) };
              post({ type: 'geo', id: id });
            },
            watchPosition: function (success, error, options) { geo.getCurrentPosition(success, error, options); return 0; },
            clearWatch: function () {}
          };
          try {
            Object.defineProperty(navigator, 'geolocation', { value: geo, configurable: true });
          } catch (e) {
            try { navigator.geolocation.getCurrentPosition = geo.getCurrentPosition; } catch (e2) { /* keep the browser one */ }
          }
        })();
        """
    }

    /// No zooming of the whole page (the log preview has its own zoom), as on Android.
    private static let viewportScript = """
        (function () {
          var m = document.querySelector('meta[name=viewport]');
          if (m && m.content.indexOf('user-scalable') < 0) { m.content += ', maximum-scale=1, user-scalable=no'; }
        })();
        """

    private func run(_ js: String) {
        webView.evaluateJavaScript(js, completionHandler: nil)
    }

    /// A Swift string as a JavaScript string literal.
    private func quote(_ s: String) -> String {
        guard let data = try? JSONSerialization.data(withJSONObject: [s]),
              let text = String(data: data, encoding: .utf8) else {
            return "\"\""
        }
        return String(text.dropFirst().dropLast())
    }

    // Compass-clinometer ####

    /// The device axes in east-north-up coordinates, about 30 times a second,
    /// passed to window.__strativisAxes(x, y, z, absolute) as on Android.
    /// East, north and up are built from gravity and the calibrated magnetic
    /// field (north is magnetic north; the page applies the declination). On
    /// devices without a magnetometer (or while calibrating), relative horizontal
    /// axes from the gyroscope still give dip and plunge (absolute = false).
    private func startOrientation() {
        guard motionAvailable else {
            return
        }
        orientationActive = true
        refreshOrientationLock()
        beginMotionUpdates()
    }

    private func beginMotionUpdates() {
        guard motionAvailable else {
            return
        }
        motion.stopDeviceMotionUpdates()
        motion.deviceMotionUpdateInterval = 1.0 / 30.0
        let hasMag = compassAvailable
        motion.showsDeviceMovementDisplay = hasMag
        let frame: CMAttitudeReferenceFrame = hasMag ? .xMagneticNorthZVertical : .xArbitraryZVertical
        motion.startDeviceMotionUpdates(using: frame, to: .main) { [weak self] data, _ in
            guard let self = self, let d = data else {
                return
            }
            var u = (x: -d.gravity.x, y: -d.gravity.y, z: -d.gravity.z)
            let ul = (u.x * u.x + u.y * u.y + u.z * u.z).squareRoot()
            guard ul > 1e-6 else {
                return
            }
            u = (x: u.x / ul, y: u.y / ul, z: u.z / ul)
            let b = d.magneticField.field
            var e = (x: b.y * u.z - b.z * u.y, y: b.z * u.x - b.x * u.z, z: b.x * u.y - b.y * u.x)
            var el = (e.x * e.x + e.y * e.y + e.z * e.z).squareRoot()
            let absolute = hasMag && d.magneticField.accuracy != .uncalibrated && el > 1e-3
            if !absolute {
                // Reference X axis in device coordinates (always horizontal in *ZVertical frames)
                let r = d.attitude.rotationMatrix
                let rx = (x: r.m11, y: r.m21, z: r.m31)
                e = (x: rx.y * u.z - rx.z * u.y, y: rx.z * u.x - rx.x * u.z, z: rx.x * u.y - rx.y * u.x)
                el = (e.x * e.x + e.y * e.y + e.z * e.z).squareRoot()
                guard el > 1e-6 else {
                    return
                }
            }
            e = (x: e.x / el, y: e.y / el, z: e.z / el)
            // north = up x east
            let n = (x: u.y * e.z - u.z * e.y, y: u.z * e.x - u.x * e.z, z: u.x * e.y - u.y * e.x)
            let devX = (e: e.x, n: n.x, u: u.x)
            let devY = (e: e.y, n: n.y, u: u.y)
            let devZ = (e: e.z, n: n.z, u: u.z)
            // Remap hardware portrait axes if iPad Split View / Stage Manager keeps another UI orientation
            let uiOri = self.view.window?.windowScene?.interfaceOrientation ?? .portrait
            let axX: (e: Double, n: Double, u: Double)
            let axY: (e: Double, n: Double, u: Double)
            switch uiOri {
            case .landscapeRight:
                axX = (e: -devY.e, n: -devY.n, u: -devY.u)
                axY = devX
            case .landscapeLeft:
                axX = devY
                axY = (e: -devX.e, n: -devX.n, u: -devX.u)
            case .portraitUpsideDown:
                axX = (e: -devX.e, n: -devX.n, u: -devX.u)
                axY = (e: -devY.e, n: -devY.n, u: -devY.u)
            default:
                axX = devX
                axY = devY
            }
            self.run("window.__strativisAxes&&window.__strativisAxes([\(axX.e),\(axX.n),\(axX.u)],"
                + "[\(axY.e),\(axY.n),\(axY.u)],[\(devZ.e),\(devZ.n),\(devZ.u)],\(absolute ? "true" : "false"))")
        }
    }

    private func stopOrientation() {
        orientationActive = false
        motion.stopDeviceMotionUpdates()
        refreshOrientationLock()
    }

    // Saving files ####

    /// The file goes to a temporary folder, then iOS asks where to save it (Files).
    private func saveFile(name: String, base64: String) {
        guard presentedViewController == nil else {
            return
        }
        guard let data = Data(base64Encoded: base64, options: .ignoreUnknownCharacters) else {
            saved("Could not save: no data")
            return
        }
        var safe = name.replacingOccurrences(of: "/", with: "_").replacingOccurrences(of: ":", with: "_")
        if safe.isEmpty {
            safe = "strativis"
        }
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("export", isDirectory: true)
        try? FileManager.default.removeItem(at: dir)
        do {
            try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            let url = dir.appendingPathComponent(safe)
            try data.write(to: url, options: .atomic)
            saveName = safe
            let picker = UIDocumentPickerViewController(forExporting: [url], asCopy: true)
            picker.delegate = self
            present(picker, animated: true)
        } catch {
            saved("Could not save: \(error.localizedDescription)")
        }
    }

    private func saved(_ message: String) {
        run("window.onAndroidSaved && window.onAndroidSaved(\(quote(message)))")
    }

    // GPS position ####

    private func requestPosition(id: Int) {
        geoRequests.append(id)
        answerPositionRequests()
    }

    private func answerPositionRequests() {
        guard !geoRequests.isEmpty else {
            return
        }
        switch location.authorizationStatus {
        case .notDetermined:
            location.requestWhenInUseAuthorization()
        case .authorizedWhenInUse, .authorizedAlways:
            for id in geoRequests {
                run("window.__strativisGeoArm && window.__strativisGeoArm(\(id))")
            }
            location.requestLocation()
        default:
            failPosition(code: 1, message: "Location permission denied")
        }
    }

    private func failPosition(code: Int, message: String) {
        let ids = geoRequests
        geoRequests.removeAll()
        for id in ids {
            run("window.__strativisGeo && window.__strativisGeo(\(id), false, \(code), \(quote(message)))")
        }
    }
}

// Messages from the page ####

extension WebViewController: WKScriptMessageHandler {

    func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
        guard let body = message.body as? [String: Any], let type = body["type"] as? String else {
            return
        }
        switch type {
        case "startOrientation":
            startOrientation()
        case "stopOrientation":
            stopOrientation()
        case "saveFile":
            saveFile(name: body["name"] as? String ?? "", base64: body["data"] as? String ?? "")
        case "geo":
            if let id = body["id"] as? Int {
                requestPosition(id: id)
            }
        default:
            break
        }
    }
}

// Links and reloads ####

extension WebViewController: WKNavigationDelegate {

    /// The app's own pages stay in the web view; other links open in the browser.
    func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction,
                 decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
        guard let url = navigationAction.request.url else {
            decisionHandler(.cancel)
            return
        }
        let scheme = (url.scheme ?? "").lowercased()
        if scheme == AssetSchemeHandler.scheme || scheme == "about" || scheme == "blob" || scheme == "data" {
            decisionHandler(.allow)
            return
        }
        if scheme == "http" || scheme == "https" || scheme == "mailto" {
            UIApplication.shared.open(url, options: [:], completionHandler: nil)
        }
        decisionHandler(.cancel)
    }

    /// iOS may stop the page of an app in the background to free memory:
    /// load it again (the sections are in the saved data).
    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
        stopOrientation()
        geoRequests.removeAll()
        webView.load(URLRequest(url: AssetSchemeHandler.startURL))
    }
}

// alert() and confirm() of the page ####

extension WebViewController: WKUIDelegate {

    private func systemText(_ key: String) -> String {
        return Bundle(for: UIApplication.self).localizedString(forKey: key, value: key, table: nil)
    }

    func webView(_ webView: WKWebView, runJavaScriptAlertPanelWithMessage message: String,
                 initiatedByFrame frame: WKFrameInfo, completionHandler: @escaping () -> Void) {
        guard presentedViewController == nil else {
            completionHandler()
            return
        }
        let box = UIAlertController(title: nil, message: message, preferredStyle: .alert)
        box.addAction(UIAlertAction(title: systemText("OK"), style: .default) { _ in completionHandler() })
        present(box, animated: true)
    }

    func webView(_ webView: WKWebView, runJavaScriptConfirmPanelWithMessage message: String,
                 initiatedByFrame frame: WKFrameInfo, completionHandler: @escaping (Bool) -> Void) {
        guard presentedViewController == nil else {
            completionHandler(false)
            return
        }
        let box = UIAlertController(title: nil, message: message, preferredStyle: .alert)
        box.addAction(UIAlertAction(title: systemText("Cancel"), style: .cancel) { _ in completionHandler(false) })
        box.addAction(UIAlertAction(title: systemText("OK"), style: .default) { _ in completionHandler(true) })
        present(box, animated: true)
    }

    /// Links that ask for a new window open in the browser.
    func webView(_ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration,
                 for navigationAction: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
        if let url = navigationAction.request.url, let scheme = url.scheme?.lowercased(),
           scheme == "http" || scheme == "https" || scheme == "mailto" {
            UIApplication.shared.open(url, options: [:], completionHandler: nil)
        }
        return nil
    }
}

// Where to save ####

extension WebViewController: UIDocumentPickerDelegate {

    private func cleanExportTemp(after seconds: TimeInterval) {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("export", isDirectory: true)
        if seconds <= 0 {
            try? FileManager.default.removeItem(at: dir)
        } else {
            DispatchQueue.main.asyncAfter(deadline: .now() + seconds) { [weak self] in
                if self?.presentedViewController == nil {
                    try? FileManager.default.removeItem(at: dir)
                }
            }
        }
    }

    func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
        saved("Saved \(saveName)")
        cleanExportTemp(after: 15)
    }

    func documentPickerWasCancelled(_ controller: UIDocumentPickerViewController) {
        saved("Not saved")
        cleanExportTemp(after: 0)
    }
}

// Location service ####

extension WebViewController: CLLocationManagerDelegate {

    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        if manager.authorizationStatus != .notDetermined {
            answerPositionRequests()
        }
    }

    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let p = locations.last else {
            return
        }
        let altitude = p.verticalAccuracy >= 0 ? String(p.altitude) : "null"
        let ids = geoRequests
        geoRequests.removeAll()
        for id in ids {
            run("window.__strativisGeo && window.__strativisGeo(\(id), true, \(p.coordinate.latitude), "
                + "\(p.coordinate.longitude), \(altitude), \(p.horizontalAccuracy))")
        }
    }

    func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        if let clErr = error as? CLError, clErr.code == .locationUnknown {
            return
        }
        failPosition(code: 2, message: error.localizedDescription)
    }
}
