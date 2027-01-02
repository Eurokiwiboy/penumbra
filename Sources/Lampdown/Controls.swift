import SwiftUI

extension View {
    /// A quiet card behind a group of controls. Not glass: the popover already is, and Apple advises against stacking it.
    func card() -> some View {
        padding(12).background(.quaternary.opacity(0.5), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }
}

/// The controls, shown in the menu bar popover and in the panel.
struct Controls: View {
    @ObservedObject var shade: Shade
    var openSettings: () -> Void = {}
    static let width = 300.0

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Shade").font(.headline)
                    Text(shade.status).font(.subheadline).foregroundStyle(.secondary)
                }
                Spacer()
                Toggle("Shade", isOn: $shade.isOn).toggleStyle(.switch).labelsHidden()
                    .accessibilityHint(shade.status)
            }
            ForEach(shade.displays) { DisplayRow(shade: shade, display: $0) }
            ColourRow(shade: shade)
            HStack {
                Text("⌃⌥⌘0 clears the shade").font(.caption).foregroundStyle(.secondary)
                    .accessibilityLabel("Control Option Command 0 clears the shade")
                Spacer()
                Button(action: openSettings) { Image(systemName: "gearshape") }
                    .help("Settings").accessibilityLabel("Settings")
                Button { NSApplication.shared.terminate(nil) } label: { Image(systemName: "power") }
                    .help("Quit Lampdown").accessibilityLabel("Quit Lampdown")
            }
            .buttonStyle(.borderless)
        }
        .tint(.orange)
        .padding(16)
        .frame(width: Self.width)
    }
}

/// One display: its name, its level and a slider from bright to dark.
struct DisplayRow: View {
    @ObservedObject var shade: Shade
    let display: Shade.Display

    private var percent: String { "\(Int((shade.level(for: display.id) * 100).rounded()))%" }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(display.name).lineLimit(1).truncationMode(.middle)
                Spacer()
                Text(percent).monospacedDigit().foregroundStyle(.secondary)
            }
            .accessibilityHidden(true)  // the slider says both
            HStack {
                Image(systemName: "sun.max").foregroundStyle(.secondary).accessibilityHidden(true)
                // No `step`: macOS would draw tick marks. The level snaps to 5 % by itself.
                Slider(value: Binding(get: { shade.level(for: display.id) }, set: { shade.dim(to: $0, for: display.id) }),
                       in: 0...Shade.maxLevel) { Text("Dim \(display.name)") }
                    .labelsHidden()
                    .accessibilityValue(percent)
                    .accessibilityAdjustableAction { d in
                        shade.dim(to: shade.level(for: display.id) + (d == .increment ? Shade.step : -Shade.step), for: display.id)
                    }
                Image(systemName: "moon").foregroundStyle(.secondary).accessibilityHidden(true)
            }
        }
        .card()
    }
}

/// The colour of the shade: a slider from Neutral to Red, with the named colours under it to click.
struct ColourRow: View {
    @ObservedObject var shade: Shade

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("Colour")
                Spacer()
                Text(shade.tint.name).foregroundStyle(.secondary)
            }
            .accessibilityHidden(true)  // the slider says both
            Slider(value: Binding(get: { shade.tint.slider }, set: { shade.pick(Tint(slider: $0)) })) { Text("Shade colour") }
                .labelsHidden()
                .tint(Color(cgColor: ShadeWindow.cgColor(shade.tint)))
                .accessibilityValue(shade.tint.name)
                .accessibilityAdjustableAction { d in
                    shade.pick(Tint(step: shade.tint.step + (d == .increment ? 5 : -5)))
                }
            GeometryReader { g in
                ForEach(Tint.stops, id: \.name) { stop in
                    let picked = shade.tint == stop.tint
                    Button(stop.name) { shade.pick(stop.tint) }
                        .buttonStyle(.plain)
                        .font(.caption.weight(picked ? .semibold : .regular))
                        .foregroundStyle(picked ? .primary : .secondary)
                        .accessibilityAddTraits(picked ? .isSelected : [])
                        .fixedSize()
                        .frame(width: 60, height: 18, alignment: stop.tint == .neutral ? .leading : stop.tint == .red ? .trailing : .center)
                        .contentShape(Rectangle())
                        .position(x: Self.place(stop.tint, in: g.size.width), y: 9)
                }
            }
            .frame(height: 18)
        }
        .card()
    }

    /// Under the knob's place on the track, which starts about 10 points in. The outer two stay inside the card.
    static func place(_ t: Tint, in width: Double) -> Double {
        min(max(10 + t.slider * (width - 20), 30), width - 30)
    }
}
