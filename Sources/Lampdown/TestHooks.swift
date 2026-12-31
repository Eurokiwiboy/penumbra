import Foundation

/// Switches used by the test scripts. They exist only in builds made with HOOKS=1; release builds always answer nil.
enum TestHooks {
    static func value(_ name: String) -> String? {
        #if TEST_HOOKS
        return ProcessInfo.processInfo.environment["LAMPDOWN_" + name]
        #else
        return nil
        #endif
    }
    static let trace = value("TRACE") != nil
}
