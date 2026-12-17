import SwiftUI

struct CaptureScene: View {
    let moment: Int
    @ObservedObject var capture: QuickCapture
    private var phase: Int { moment % 3 }
    var body: some View {
        VStack(spacing: 14) {
            ZStack {
                RoundedRectangle(cornerRadius: 18).fill(.black.opacity(0.22))
                HStack(spacing: 18) {
                    Image(systemName: "sun.horizon.fill").symbolRenderingMode(.palette)
                        .foregroundStyle(.yellow, .orange).font(.system(size: 46))
                    VStack(alignment: .leading, spacing: 5) {
                        Text("Golden hour").font(.title2.bold())
                        Text("Lake Ontario    7:42 PM").foregroundStyle(.white.opacity(0.8))
                    }
                }
                RoundedRectangle(cornerRadius: 12)
                    .stroke(.white, style: StrokeStyle(lineWidth: 2, dash: phase == 0 ? [6, 4] : []))
                    .padding(12)
                Image(systemName: phase == 0 ? "cursorarrow" : "arrow.up.left")
                    .font(.system(size: 34, weight: .bold))
                    .foregroundStyle(phase == 0 ? .white : .yellow).shadow(radius: 3)
                    .offset(x: phase == 0 ? 168 : 114, y: phase == 0 ? 54 : 35)
            }.frame(width: 360, height: 118)
            HStack(spacing: 18) {
                Image(systemName: capture.mode.symbol)
                Text(capture.shortcut.displaySymbol).fontWeight(.semibold)
                Divider().frame(height: 18)
                ForEach(["arrow.up.right", "pencil.tip", "textformat", "drop.fill"], id: \.self) { icon in
                    Image(systemName: icon).foregroundStyle(phase == 1 && icon == "arrow.up.right" ? .yellow : .white)
                }
                Text(capture.destination.action).fontWeight(.semibold)
                    .padding(.horizontal, 14).padding(.vertical, 7).background(.blue, in: Capsule())
                    .scaleEffect(phase == 2 ? 1.1 : 1)
            }.padding(10).macMenderGlassSurface(radius: 28, bordered: false)
        }.shadow(color: .black.opacity(0.18), radius: 12, y: 8)
    }
}

struct StatsScene: View {
    let moment: Int
    let layout: StatsLayout
    private var readings: [Reading] {
        let chosen = layout.order.filter(layout.strip.contains)
        return Array((chosen.isEmpty ? [.cpu, .memory, .network] : chosen).prefix(4))
    }
    var body: some View {
        HStack(spacing: 12) {
            ForEach(Array(readings.enumerated()), id: \.element) { index, item in
                VStack(spacing: 12) {
                    Image(systemName: item.icon).font(.title2).foregroundStyle(item.tint)
                    HStack(alignment: .bottom, spacing: 3) {
                        ForEach(0..<11, id: \.self) { i in
                            Capsule().fill(item.tint.gradient).frame(width: 5, height: 9 + 42 * abs(sin(Double(i + index * 3 + moment) * 0.56)))
                        }
                    }.frame(height: 54, alignment: .bottom)
                    Text(item.id).font(.headline)
                }
                .frame(width: 124, height: 154)
                .macMenderGlassSurface(radius: 24, bordered: false)
                .offset(y: index == moment % readings.count ? -9 : 4)
                .shadow(color: .black.opacity(0.14), radius: 10, y: 10)
            }
        }
    }
}

struct CleaningScene: View {
    let moment: Int
    var body: some View {
        VStack(spacing: 21) {
            HStack(spacing: 20) {
                ForEach(Array(CleanupArea.allCases.enumerated()), id: \.element) { index, area in
                    let active = index == moment % 4
                    VStack(spacing: 10) {
                        SettingsIconTile(systemImage: area.symbol, tint: [.blue, .orange, .indigo, .teal][index], size: 54)
                            .rotationEffect(.degrees(active ? -7 : 0))
                            .scaleEffect(active ? 1.14 : 1)
                            .shadow(color: .black.opacity(0.22), radius: 9, y: 6)
                        Text(area.rawValue).font(.headline)
                    }.frame(width: 102).offset(y: active ? -6 : 0)
                }
            }
            ZStack(alignment: .leading) {
                Capsule().fill(.white.opacity(0.18))
                Capsule().fill(.white).frame(width: CGFloat(moment % 4 + 1) * 122)
            }.frame(width: 488, height: 6)
        }.padding(28).macMenderGlassSurface(radius: 28, bordered: false)
    }
}
