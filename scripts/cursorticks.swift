// Samples the pointer position every 50 ms for SECONDS (after a 2 s wait, to line up with
// overlayprobe.swift) and prints how many samples moved. Reads only; moves nothing.
// Usage: swift scripts/cursorticks.swift [SECONDS]
import CoreGraphics
import Foundation

let seconds = CommandLine.arguments.count > 1 ? Double(CommandLine.arguments[1])! : 60
Thread.sleep(forTimeInterval: 2)
var last = CGEvent(source: nil)?.location ?? .zero, moved = 0, total = 0
let end = Date().addingTimeInterval(seconds)
while Date() < end {
    Thread.sleep(forTimeInterval: 0.05)
    let p = CGEvent(source: nil)?.location ?? .zero
    total += 1
    if p != last { moved += 1; last = p }
}
print("cursor samples=\(total) moved=\(moved) (\(String(format: "%.0f", Double(moved) / Double(total) * 100)) % of 50 ms samples)")
