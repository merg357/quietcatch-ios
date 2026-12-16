import Foundation
import UIKit
import WebKit
import Capacitor
import StoreKit
import CoreLocation

/// QuietCatchBridgePlugin — iOS counterpart of the Android shell's native
/// surface for QuietCatch (MainActivity.java): `BillingBridge` (Play
/// Billing, product pro_unlock) + `AndroidBridge` (file export + the
/// app-private photo store) + `LocationBridge` (foreground, tap-initiated
/// single fix) + `ReviewBridge` (in-app review, v1.3 gate). A
/// document-start user script defines all four objects with the exact
/// JS-facing names/signatures the shipped web core calls; StoreKit 2
/// (product quietcatch_pro_unlock, $0.99 non-consumable) backs billing,
/// and state is pushed through `window.__onBilling` as a JSON string in
/// the Android shape:
///   {"owned": <bool>, "status": ..., "price": "...", "debug": "..."}
///
/// Synchronous-return methods on Android (BillingBridge.getState,
/// AndroidBridge.savePhoto / photoData / allPhotos, LocationBridge.state)
/// cannot be synchronous through the Capacitor promise bridge, so the
/// shim serves them from JS-side caches/mirrors that native seeds at
/// document start and refreshes on every state change — the fleet
/// mirror pattern (ThumbLog photo store). The photo mirror holds raw
/// base64 per photo id (the Android `allPhotos` shape); the native store
/// is JPEG files in Documents/photos, exactly like the Android
/// app-private photos dir.
///
/// Location mirrors LocBridge/fetchFix in MainActivity.java exactly:
/// the page calls request() ONLY from the "Use my location" button; one
/// fix is delivered once through `window.__onLocation` as an OBJECT
/// ({ok:true, lat, lng, acc} / {ok:false, reason}) — a recent fix
/// (<= 2 min old) is reused, otherwise a fresh fix is taken with a
/// 12-second timeout and the last-known fix as fallback. No background
/// access, no tracking, nothing is transmitted: the app has no network
/// surface at all, and coordinates are stored on-device only.
/// The core's promo-code entry is cut from the iOS copy (Jim's
/// 2026-12-02 ruling: promo-code entry never ships on iOS), so the
/// promo grant path has no writer on this platform.
@objc(QuietCatchBridgePlugin)
public class QuietCatchBridgePlugin: CAPPlugin, CAPBridgedPlugin {

    public let identifier = "QuietCatchBridgePlugin"
    public let jsName = "QuietCatchBridge"
    public let pluginMethods: [CAPPluginMethod] = [
        CAPPluginMethod(name: "billingBuy", returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "billingRestore", returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "billingRefresh", returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "saveTextFile", returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "saveBlob", returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "pvSaveFile", returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "pvDeleteFile", returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "locRequest", returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "locRefreshState", returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "reviewRequest", returnType: CAPPluginReturnPromise)
    ]

    private static let shimJS = #"""
(function(){
  if (window.BillingBridge) return;
  function plugin(){ return window.Capacitor && window.Capacitor.Plugins && window.Capacitor.Plugins.QuietCatchBridge; }
  function callNative(name, opts){ var p = plugin(); if (p && p[name]) { try { var r = p[name](opts || {}); if (r && r.catch) r.catch(function(){}); } catch(e){} } }
  window.__qcBillingState = '';
  window.__qcLocState = 'prompt';
  window.__qcPhotos = {};
  window.__qcSeed = function(map){ if (map) { for (var k in map) window.__qcPhotos[k] = map[k]; } };
  window.BillingBridge = {
    getState: function(){ callNative('billingRefresh', {}); return window.__qcBillingState || ''; },
    refresh: function(){ callNative('billingRefresh', {}); },
    buy: function(){ callNative('billingBuy', {}); },
    restore: function(){ callNative('billingRestore', {}); }
  };
  window.AndroidBridge = {
    setBackDepth: function(n){ window.__qcBackDepth = n; },
    saveTextFile: function(name, content){ callNative('saveTextFile', {name: name || 'export.txt', content: content || ''}); },
    saveBlob: function(b64, name){ callNative('saveBlob', {base64: b64 || '', name: name || 'export.txt'}); },
    savePhoto: function(b64){ var id = 'p' + Date.now() + Math.floor(Math.random()*65536).toString(16); window.__qcPhotos[id] = b64; callNative('pvSaveFile', {id: id, base64: b64}); return id; },
    savePhotoWithId: function(id, b64){ if (!/^[A-Za-z0-9_-]+$/.test(id || '')) return false; window.__qcPhotos[id] = b64; callNative('pvSaveFile', {id: id, base64: b64}); return true; },
    photoData: function(id){ var b = window.__qcPhotos[id]; return b ? ('data:image/jpeg;base64,' + b) : ''; },
    allPhotos: function(){ return JSON.stringify(window.__qcPhotos); },
    deletePhoto: function(id){ delete window.__qcPhotos[id]; callNative('pvDeleteFile', {id: id}); }
  };
  window.LocationBridge = {
    state: function(){ callNative('locRefreshState', {}); return window.__qcLocState || 'prompt'; },
    request: function(){ callNative('locRequest', {}); }
  };
  window.ReviewBridge = {
    requestReview: function(){ callNative('reviewRequest', {}); }
  };
  // Blob-download shim — mirrors the Android shell's BLOB_SHIM exactly:
  // intercept <a download> clicks on blob: URLs and hand the bytes to native.
  function blobToB64(blob, cb){ var r = new FileReader(); r.onload = function(){ cb((r.result || '').split(',')[1] || ''); }; r.readAsDataURL(blob); }
  document.addEventListener('click', function(e){
    var a = e.target && e.target.closest ? e.target.closest('a[download]') : null;
    if (!a) return;
    var href = a.getAttribute('href') || '';
    if (href.indexOf('blob:') === 0) {
      e.preventDefault();
      fetch(href).then(function(r){ return r.blob(); }).then(function(b){
        blobToB64(b, function(b64){ try { window.AndroidBridge.saveBlob(b64, a.getAttribute('download') || 'export.txt'); } catch(x){} });
      }).catch(function(){});
    }
  }, true);
  // Safe-area insets -> the page's __setInsets transport (Android parity).
  function probeInsets(){ try {
    var d = document.createElement('div');
    d.style.cssText = 'position:fixed;top:0;left:0;width:0;visibility:hidden;padding-top:env(safe-area-inset-top,0px);padding-bottom:env(safe-area-inset-bottom,0px)';
    (document.documentElement || document.body).appendChild(d);
    var cs = getComputedStyle(d);
    var t = parseFloat(cs.paddingTop) || 0, b = parseFloat(cs.paddingBottom) || 0;
    d.remove();
    if (window.__setInsets) window.__setInsets(Math.round(t), Math.round(b));
  } catch(e){} }
  document.addEventListener('DOMContentLoaded', function(){ probeInsets(); setTimeout(probeInsets, 600); });
  window.addEventListener('resize', probeInsets);
})();
"""#

    private let store = StoreKitManager()
    private let locator = QuietCatchLocator()

    private var photosDir: URL {
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        let d = docs.appendingPathComponent("photos", isDirectory: true)
        try? FileManager.default.createDirectory(at: d, withIntermediateDirectories: true)
        return d
    }

    override public func load() {
        if let webView = bridge?.webView {
            let ucs = webView.configuration.userContentController
            ucs.addUserScript(WKUserScript(source: QuietCatchBridgePlugin.shimJS, injectionTime: .atDocumentStart, forMainFrameOnly: true))
            ucs.addUserScript(WKUserScript(source: seedScript(), injectionTime: .atDocumentStart, forMainFrameOnly: true))
        }
        store.onState = { [weak self] json in self?.pushBilling(json) }
        store.onToast = { [weak self] msg in self?.toast(msg) }
        store.refresh()
        locator.onLocation = { [weak self] json in self?.pushLocation(json) }
        locator.onState = { [weak self] state in self?.pushLocState(state) }
        locator.refreshState()
        NotificationCenter.default.addObserver(self, selector: #selector(appDidBecomeActive),
                                               name: UIApplication.didBecomeActiveNotification, object: nil)
        for delay in [0.5, 2.0, 5.0] {
            DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self] in
                guard let self else { return }
                self.pushBilling(self.store.stateJSON())
                self.pushInsets()
                self.locator.refreshState()
            }
        }
    }

    @objc private func appDidBecomeActive() {
        store.refresh()
        pushInsets()
        locator.refreshState()
        eval("window.__onNativeResume&&window.__onNativeResume()")
    }

    private func eval(_ js: String) {
        DispatchQueue.main.async { [weak self] in
            self?.bridge?.webView?.evaluateJavaScript(js, completionHandler: nil)
        }
    }

    private func jsStringLiteral(_ s: String) -> String {
        guard let data = try? JSONSerialization.data(withJSONObject: [s]),
              let arr = String(data: data, encoding: .utf8),
              arr.count >= 2 else { return "\"\"" }
        return String(arr.dropFirst().dropLast())
    }

    private func pushBilling(_ json: String) {
        eval("window.__qcBillingState=\(jsStringLiteral(json));window.__onBilling&&window.__onBilling(\(jsStringLiteral(json)))")
    }

    private func pushLocState(_ state: String) {
        eval("window.__qcLocState=\(jsStringLiteral(state))")
    }

    private func pushLocation(_ json: String) {
        // Android pushes an OBJECT (evaluateJavascript with the raw JSON),
        // and the page's __onLocation reads r.ok / r.lat / r.reason.
        eval("window.__onLocation&&window.__onLocation(\(json))")
    }

    private func pushInsets() {
        guard let webView = bridge?.webView else { return }
        let top = Int(webView.safeAreaInsets.top.rounded())
        let bottom = Int(webView.safeAreaInsets.bottom.rounded())
        eval("window.__setInsets&&window.__setInsets(\(top),\(bottom))")
    }

    private func toast(_ msg: String) {
        eval("window.toast&&window.toast(\(jsStringLiteral(msg)))")
    }

    @objc func billingBuy(_ call: CAPPluginCall) { store.buy(); call.resolve() }
    @objc func billingRestore(_ call: CAPPluginCall) { store.restore(); call.resolve() }
    @objc func billingRefresh(_ call: CAPPluginCall) { store.refresh(); call.resolve() }

    // MARK: - Share-sheet export (Android: write to app downloads + toast)

    private func presentShare(items: [Any], _ call: CAPPluginCall) {
        DispatchQueue.main.async { [weak self] in
            guard let vc = self?.bridge?.viewController else { call.resolve(); return }
            let activity = UIActivityViewController(activityItems: items, applicationActivities: nil)
            if let pop = activity.popoverPresentationController {
                pop.sourceView = vc.view
                pop.sourceRect = CGRect(x: vc.view.bounds.midX, y: vc.view.bounds.midY, width: 0, height: 0)
            }
            vc.present(activity, animated: true, completion: nil)
            call.resolve()
        }
    }

    @objc func saveTextFile(_ call: CAPPluginCall) {
        let name = call.getString("name") ?? "export.txt"
        let content = call.getString("content") ?? ""
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(name)
        do {
            try content.write(to: url, atomically: true, encoding: .utf8)
            presentShare(items: [url], call)
        } catch {
            presentShare(items: [content], call)
        }
    }

    @objc func saveBlob(_ call: CAPPluginCall) {
        let name = call.getString("name") ?? "export.txt"
        let base64 = call.getString("base64") ?? ""
        guard let data = Data(base64Encoded: base64) else {
            presentShare(items: [base64], call)
            return
        }
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(name)
        do {
            try data.write(to: url, options: .atomic)
            presentShare(items: [url], call)
        } catch {
            call.resolve()
        }
    }

    // MARK: - Photo store (Android: app-private photos dir, JS holds ids only)

    private func seedScript() -> String {
        var map: [String: String] = [:]
        if let files = try? FileManager.default.contentsOfDirectory(at: photosDir, includingPropertiesForKeys: nil) {
            for f in files where f.pathExtension == "jpg" {
                if let data = try? Data(contentsOf: f), !data.isEmpty, data.count <= 12_000_000 {
                    map[f.deletingPathExtension().lastPathComponent] = data.base64EncodedString()
                }
            }
        }
        guard let data = try? JSONSerialization.data(withJSONObject: map),
              let s = String(data: data, encoding: .utf8) else { return "" }
        return "window.__qcSeed&&window.__qcSeed(\(s));"
    }

    private func validPhotoID(_ id: String) -> Bool {
        return !id.isEmpty && id.range(of: "^[A-Za-z0-9_-]+$", options: .regularExpression) != nil
    }

    @objc func pvSaveFile(_ call: CAPPluginCall) {
        if let id = call.getString("id"), validPhotoID(id),
           let b64 = call.getString("base64"), let data = Data(base64Encoded: b64) {
            try? data.write(to: photosDir.appendingPathComponent(id + ".jpg"), options: .atomic)
        }
        call.resolve()
    }

    @objc func pvDeleteFile(_ call: CAPPluginCall) {
        if let id = call.getString("id"), validPhotoID(id) {
            try? FileManager.default.removeItem(at: photosDir.appendingPathComponent(id + ".jpg"))
        }
        call.resolve()
    }

    // MARK: - LocationBridge (foreground, tap-initiated single fix)

    @objc func locRequest(_ call: CAPPluginCall) {
        locator.request()
        call.resolve()
    }

    @objc func locRefreshState(_ call: CAPPluginCall) {
        locator.refreshState()
        call.resolve()
    }

    // MARK: - ReviewBridge (gated in-app review prompt)

    @objc func reviewRequest(_ call: CAPPluginCall) {
        DispatchQueue.main.async { [weak self] in
            if let scene = self?.bridge?.viewController?.view.window?.windowScene {
                SKStoreReviewController.requestReview(in: scene)
            }
            self?.eval("window.__onReviewResult&&window.__onReviewResult(true)")
        }
        call.resolve()
    }
}

/// QuietCatchLocator — CoreLocation mirror of the Android LocBridge +
/// fetchFix: foreground only, one fix per tap, then updates stop.
/// Reasons match the Android contract the page renders: denied / off /
/// timeout / unavailable.
final class QuietCatchLocator: NSObject, CLLocationManagerDelegate {
    var onLocation: ((String) -> Void)?
    var onState: ((String) -> Void)?

    private let manager = CLLocationManager()
    private var pendingRequest = false
    private var fetching = false
    private var timeoutWork: DispatchWorkItem?

    override init() {
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyBest
    }

    func stateString() -> String {
        switch manager.authorizationStatus {
        case .authorizedWhenInUse, .authorizedAlways: return "granted"
        default: return "prompt"
        }
    }

    func refreshState() {
        onState?(stateString())
    }

    func request() {
        switch manager.authorizationStatus {
        case .authorizedWhenInUse, .authorizedAlways:
            fetchFix()
        case .notDetermined:
            if !pendingRequest {
                pendingRequest = true
                manager.requestWhenInUseAuthorization()
            }
        case .denied, .restricted:
            pushError("denied")
        @unknown default:
            pushError("unavailable")
        }
    }

    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        refreshState()
        guard pendingRequest else { return }
        pendingRequest = false
        switch manager.authorizationStatus {
        case .authorizedWhenInUse, .authorizedAlways:
            fetchFix()
        case .notDetermined:
            break // no verdict yet; the pending flag was consumed by the prompt itself
        default:
            pushError("denied")
        }
    }

    private func fetchFix() {
        guard !fetching else { return }
        guard CLLocationManager.locationServicesEnabled() else { pushError("off"); return }
        // A recent last-known fix (<= 2 min old) is good enough for a spot
        // pin and saves the wait — the Android rule, mirrored.
        if let best = manager.location,
           Date().timeIntervalSince(best.timestamp) < 120 {
            pushFix(best)
            return
        }
        fetching = true
        manager.startUpdatingLocation()
        let fallback = manager.location
        let work = DispatchWorkItem { [weak self] in
            guard let self, self.fetching else { return }
            self.fetching = false
            self.manager.stopUpdatingLocation()
            if let fallback { self.pushFix(fallback) } else { self.pushError("timeout") }
        }
        timeoutWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 12, execute: work)
    }

    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard fetching, let loc = locations.last else { return }
        fetching = false
        timeoutWork?.cancel()
        manager.stopUpdatingLocation()
        pushFix(loc)
    }

    func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        if let cl = error as? CLError, cl.code == .denied {
            if fetching {
                fetching = false
                timeoutWork?.cancel()
                manager.stopUpdatingLocation()
            }
            pushError("denied")
            return
        }
        guard fetching else { return }
        fetching = false
        timeoutWork?.cancel()
        manager.stopUpdatingLocation()
        pushError("unavailable")
    }

    private func pushFix(_ loc: CLLocation) {
        let acc = loc.horizontalAccuracy >= 0 ? Int(loc.horizontalAccuracy.rounded()) : -1
        let obj: [String: Any] = ["ok": true, "lat": loc.coordinate.latitude,
                                  "lng": loc.coordinate.longitude, "acc": acc]
        pushJSON(obj)
    }

    private func pushError(_ reason: String) {
        pushJSON(["ok": false, "reason": reason])
    }

    private func pushJSON(_ obj: [String: Any]) {
        guard let data = try? JSONSerialization.data(withJSONObject: obj),
              let s = String(data: data, encoding: .utf8) else { return }
        DispatchQueue.main.async { [weak self] in self?.onLocation?(s) }
    }
}
