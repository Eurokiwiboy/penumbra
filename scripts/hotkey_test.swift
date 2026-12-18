// Presses the global shortcuts with real key events and times how long the overlay takes to change.
// Run with Penumbra open at level 30 %, shade on. Exits 1 on any failure.
import CoreGraphics
import Foundation

func alphas() -> [Double] {
    let l = CGWindowListCopyWindowInfo([.optionOnScreenOnly], kCGNullWindowID) as? [[String: Any]] ?? []
    return l.filter { ($0[kCGWindowOwnerName as String] as? String) == "Penumbra" && ($0[kCGWindowLayer as String] as? Int) == 1000 }
        .map { (($0[kCGWindowAlpha as String] as? Double ?? 0) * 100).rounded() / 100 }
}
func press(_ key: CGKeyCode) {
    var flags: CGEventFlags = [.maskControl, .maskAlternate, .maskCommand]
    if key == 0x7D || key == 0x7E { flags.formUnion([.maskSecondaryFn, .maskNumericPad]) }  // as a real arrow key sends
    for down in [true, false] {
        let e = CGEvent(keyboardEventSource: nil, virtualKey: key, keyDown: down)!
        e.flags = flags
        e.post(tap: .cghidEventTap)
    }
}
/// Presses and waits up to 1 s for the overlays to read `want` (an empty list means none on screen).
func step(_ name: String, _ key: CGKeyCode, _ want: Double?) -> Double? {
    let t0 = Date()
    press(key)
    while Date().timeIntervalSince(t0) < 1 {
        let a = alphas()
        // Off counts as soon as every overlay reads alpha 0 or is gone: alpha 0 is what the eye sees.
        let ok = want == nil ? a.allSatisfy { $0 == 0 } : (!a.isEmpty && a.allSatisfy { abs($0 - want!) < 0.011 })
        if ok { let ms = Date().timeIntervalSince(t0) * 1000; print(String(format: "PASS %@ in %.1f ms %@", name, ms, "\(a)")); return ms }
        usleep(2000)
    }
    print("FAIL \(name): want \(want.map { "\($0)" } ?? "none"), got \(alphas())"); return nil
}
let down: CGKeyCode = 0x7D, up: CGKeyCode = 0x7E, s: CGKeyCode = 0x01, zero: CGKeyCode = 0x1D
var times: [Double] = []; var fails = 0
func run(_ n: String, _ k: CGKeyCode, _ w: Double?) { if let t = step(n, k, w) { times.append(t) } else { fails += 1 }; usleep(150_000) }
guard alphas().allSatisfy({ abs($0 - 0.3) < 0.011 }), !alphas().isEmpty else { print("FAIL precondition: want 0.3, got \(alphas())"); exit(1) }
for i in 1...6 { run("dim \(i)", down, min(0.3 + 0.05 * Double(i), 0.9)) }       // 0.35 ... 0.6
for i in 1...4 { run("brighten \(i)", up, 0.6 - 0.05 * Double(i)) }             // 0.55 ... 0.4
run("toggle off", s, nil); run("toggle on", s, 0.4)
for i in 1...3 { run("dim again \(i)", down, 0.4 + 0.05 * Double(i)) }          // 0.45 ... 0.55
for i in 1...12 { run("dim to cap \(i)", down, min(0.55 + 0.05 * Double(i), 0.9)) } // reaches 0.9 and stays
run("panic", zero, nil)
let sorted = times.sorted()
print(String(format: "presses=%d fails=%d median=%.1f ms max=%.1f ms", times.count + fails, fails, sorted.isEmpty ? 0 : sorted[sorted.count / 2], sorted.last ?? 0))
exit(fails == 0 && (sorted.last ?? 999) < 100 ? 0 : 1)
