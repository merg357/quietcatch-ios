import UIKit
import Capacitor

/// Bridge view controller for QuietCatch. Registers the app-local
/// QuietCatchBridgePlugin plugin before the page loads.
class ViewController: CAPBridgeViewController {
    override func capacitorDidLoad() {
        bridge?.registerPluginInstance(QuietCatchBridgePlugin())
    }
}
