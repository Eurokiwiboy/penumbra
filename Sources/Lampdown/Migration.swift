import Foundation

/// Copies the settings of Penumbra (this app's name up to 0.3.0) once. The old settings are only read, never changed.
enum Migration {
    static let oldDomain = "com.ekblabs.penumbra"
    static let keys = ["levels", "level", "isOn", "firstRunDone"]

    @discardableResult
    static func run(from old: [String: Any]?, to new: UserDefaults) -> Bool {
        guard new.object(forKey: "migrated") == nil else { return false }
        new.set(true, forKey: "migrated")
        guard let old, new.object(forKey: "isOn") == nil else { return false }  // never overwrite settings made here
        let found = keys.filter { old[$0] != nil }
        found.forEach { new.set(old[$0], forKey: $0) }
        return !found.isEmpty
    }
}
