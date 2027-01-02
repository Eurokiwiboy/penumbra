// Checks that a screenshot taken under the Red shade has no green or blue left. Usage: redcheck.swift FILE.png
// Skips the panel in the middle and the dot macOS draws in the menu bar while the screen is being recorded.
import AppKit
guard let d = NSData(contentsOfFile: CommandLine.arguments[1]), let rep = NSBitmapImageRep(data: d as Data) else { print("no picture"); exit(1) }
var bad = 0, lit = 0, n = 0
for x in stride(from: 5, to: rep.pixelsWide, by: 17) where Double(x) < Double(rep.pixelsWide) * 0.25 {
    for y in stride(from: rep.pixelsHigh / 10, to: rep.pixelsHigh, by: 17) {
        var p = [Int](repeating: 0, count: 5); rep.getPixel(&p, atX: x, y: y)  // the screen's own numbers, not converted
        n += 1; if p[0] > 20 { lit += 1 }; if p[1] > 3 + p[0] / 50 || p[2] > 3 + p[0] / 50 { bad += 1 }
    }
}
print("points \(n), lit \(lit), with green or blue \(bad)")
exit(lit > 0 && bad == 0 ? 0 : 1)
