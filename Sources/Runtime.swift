import Foundation

enum Runtime {
    static func configure(_ process: Process) {
        let root = Bundle.main.resourceURL!.appendingPathComponent("Runtime")
        process.executableURL = root.appendingPathComponent("bin/python")
        var environment = ProcessInfo.processInfo.environment
        for key in environment.keys where key.hasPrefix("PYTHON") {
            environment.removeValue(forKey: key)
        }
        environment["PYTHONNOUSERSITE"] = "1"
        environment["PYTHONUTF8"] = "1"
        environment["SSL_CERT_FILE"] = root.appendingPathComponent("lib/python3.12/site-packages/certifi/cacert.pem").path
        process.environment = environment
    }
}
