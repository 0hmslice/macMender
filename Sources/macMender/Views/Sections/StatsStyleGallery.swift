import SwiftUI

struct StatsStyleGallery: View {
    @ObservedObject var stats: MacStats
    @State private var target: Reading?
    private var key: Reading { target ?? .cpu }
    @State private var hovering: StatsWidget?
    private var targets: [Reading] { target.map { [$0] } ?? Reading.allCases }
    private var selected: StatsWidget? {
        let current = stats.layout.widgets?[key.id] ?? .values
        return targets.allSatisfy { (stats.layout.widgets?[$0.id] ?? .values) == current } ? current : nil
    }
    private var colour: StatsColour? {
        let current = stats.layout.colours?[key.id] ?? .monochrome
        return targets.allSatisfy { (stats.layout.colours?[$0.id] ?? .monochrome) == current } ? current : nil
    }

    var body: some View {
        Section {
            HStack {
                Text("Apply to")
                Picker("Apply to", selection: $target) {
                    Text("All readings").tag(nil as Reading?)
                    Divider()
                    ForEach(stats.layout.order) { reading in
                        Label(reading.rawValue, systemImage: reading.icon).tag(Optional(reading))
                    }
                }.labelsHidden().frame(width: 152)
                Spacer()
                if let target {
                    Toggle("Include in menu bar", isOn: Binding(
                        get: { stats.layout.strip.contains(target) },
                        set: { if $0 { stats.layout.strip.insert(target) } else { stats.layout.strip.remove(target) } }
                    )).toggleStyle(.checkbox)
                }
                Button("Classic Stats") {
                    stats.layout.classicStats()
                    target = nil
                }.help("Show watts, CPU, GPU, RAM, disk bytes and network bits in monochrome.")
            }
            HStack {
                Menu {
                    ForEach([StatsColour.monochrome, .metric, .accent, .load], id: \.title) { choice in
                        Button { stats.layout.setColour(choice, for: target) } label: {
                            if colour == choice { Label(choice.title, systemImage: "checkmark") }
                            else { Text(choice.title) }
                        }
                    }
                    if target == .network || target == .disk || target == nil {
                        Button("Two-tone transfer rates") {
                            for item in targets where item == .disk || item == .network {
                                stats.layout.setColour(.direction, for: item)
                            }
                        }
                    }
                } label: { Text("Colour · " + (colour?.title ?? "Mixed")) }
                .fixedSize()
                Text("Custom")
                ColorPicker("Custom colour", selection: Binding(
                    get: { Color(nsColor: (colour ?? .accent).ink(key, data: stats.history[key] ?? [], base: .labelColor)) },
                    set: { value in
                        guard let rgb = NSColor(value).usingColorSpace(.sRGB) else { return }
                        stats.layout.setColour(.custom(rgb.redComponent, rgb.greenComponent, rgb.blueComponent), for: target)
                    }
                ), supportsOpacity: false).labelsHidden().frame(width: 48)
                Spacer()
                if target == nil || target == .network {
                    Text("Network")
                    Picker("Network", selection: Binding(get: { stats.layout.networkBits == true }, set: { stats.layout.networkBits = $0 })) {
                        Text("Bytes/s").tag(false)
                        Text("Bits/s").tag(true)
                    }.labelsHidden().pickerStyle(.segmented).frame(width: 134)
                }
            }
            VStack(spacing: 12) {
                preview
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 3), spacing: 8) {
                    ForEach(StatsWidget.allCases) { style in option(style) }
                }
            }.padding(.vertical, 5)
        } header: { Text("Menu bar appearance") } footer: {
            Text("Hover to preview a style. Click to apply it to \(target?.rawValue ?? "all readings"). " + hint)
        }
    }

    private var hint: String {
        switch hovering ?? selected {
        case .compact where key == .disk || key == .network: "Value shows the combined transfer rate."
        case .icon: "Icon shows the symbol only."
        case .values: "Numbers show the label and value or both transfer rates."
        default: "The preview includes your other menu bar readings."
        }
    }

    private var preview: some View {
        let keys = stats.layout.order.filter { stats.layout.strip.contains($0) || $0 == target || (target == nil && stats.layout.strip.isEmpty) }
        var widgets = stats.layout.widgets ?? [:]
        if let hovering { for item in targets { widgets[item.id] = hovering } }
        return HStack {
            if let sample = stats.sample {
                let bar = StatsWidget.strip(keys: keys, widgets: widgets, sample: sample, history: stats.history,
                                            colours: stats.layout.colours ?? [:], bits: stats.layout.networkBits == true, foreground: .white)
                ViewThatFits(in: .horizontal) {
                    Image(nsImage: bar).renderingMode(bar.isTemplate ? .template : .original).fixedSize()
                    Image(nsImage: bar).renderingMode(bar.isTemplate ? .template : .original).resizable().scaledToFit()
                }
            } else {
                Text(stats.paused ? "Monitoring paused" : "Waiting for readings…").font(.callout)
            }
        }
        .foregroundStyle(.white).padding(.horizontal, 14).frame(maxWidth: .infinity, minHeight: 44)
        .background(LinearGradient(colors: [Color.indigo, Color(red: 0.12, green: 0.24, blue: 0.42), Color.teal.opacity(0.95)],
                                   startPoint: .topLeading, endPoint: .bottomTrailing), in: .rect(cornerRadius: 13))
        .accessibilityElement(children: .ignore).accessibilityLabel("Menu bar preview for \(target?.id ?? "all readings")")
    }

    private func option(_ style: StatsWidget) -> some View {
        let active = style == selected
        return Button {
            stats.layout.setStyle(style, for: target)
        } label: {
            HStack(spacing: 6) {
                Image(nsImage: example(style)).renderingMode(.template).frame(width: 64)
                Text(style.rawValue).font(.callout.weight(.medium)).lineLimit(1)
                Spacer(minLength: 0)
                if active { Image(systemName: "checkmark.circle.fill").foregroundStyle(Color.accentColor) }
            }
            .padding(.horizontal, 8).frame(maxWidth: .infinity, minHeight: 38)
            .background(active ? Color.accentColor.opacity(0.13) : Color.secondary.opacity(hovering == style ? 0.16 : 0.07), in: .rect(cornerRadius: 10))
            .overlay { RoundedRectangle(cornerRadius: 10).strokeBorder(active ? Color.accentColor : Color.clear, lineWidth: 1.5) }
            .contentShape(.rect)
        }
        .buttonStyle(.plain).accessibilityLabel(style.rawValue).accessibilityAddTraits(active ? .isSelected : [])
        .onHover { inside in
            if inside { hovering = style } else if hovering == style { hovering = nil }
        }
    }

    // Stable examples keep the shapes distinguishable when activity is flat or a sensor is absent.
    private func example(_ style: StatsWidget) -> NSImage {
        let reading = key
        let lines: [String] = switch reading {
        case .disk: ["R 24M", "W 8M"]
        case .network: ["↑ 8M", "↓ 24M"]
        case .temperature: ["CPU", "62°C"]
        case .fans: ["RPM", "2100"]
        case .power: ["Power", "18 W"]
        default: [reading.id, "62%"]
        }
        let image = NSImage(size: NSSize(width: style.width(for: reading), height: 20), flipped: false) { _ in
            style.draw(key: reading, at: 0, lines: lines, data: [22, 36, 26, 74, 45, 53, 92, 38, 48, 62])
            return true
        }
        image.isTemplate = true
        return image
    }
}
