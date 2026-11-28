import SwiftUI
import UniformTypeIdentifiers

@main
struct AuroraApp: App {
    var body: some Scene { WindowGroup { Observatory() } }
}

private enum Lens: String, CaseIterable, Identifiable {
    case pages = "Pages", grid = "Tables", source = "Source", cinema = "Cinema", sound = "Sound"
    var id: Self { self }
    var extensions: [String] {
        switch self {
        case .pages: return ["pdf", "doc", "docx"]
        case .grid: return ["xls", "xlsx", "csv"]
        case .source: return ["tex"]
        case .cinema: return ["mp4", "mov", "m4v"]
        case .sound: return ["mp3"]
        }
    }
    var symbol: String {
        switch self { case .pages: return "doc.richtext"; case .grid: return "tablecells"; case .source: return "chevron.left.forwardslash.chevron.right"; case .cinema: return "film"; case .sound: return "waveform" }
    }
    var color: Color {
        switch self { case .pages: return .cyan; case .grid: return .mint; case .source: return .orange; case .cinema: return .purple; case .sound: return .pink }
    }
}

private struct Observatory: View {
    @State private var path: [URL] = []
    @State private var lens: Lens?
    @State private var picking = false
    @State private var problem: String?
    @Environment(\.accessibilityReduceTransparency) private var solid
    private var types: [UTType] {
        (lens?.extensions ?? Lens.allCases.flatMap(\.extensions)).compactMap { UTType(filenameExtension: $0) }
    }
    var body: some View {
        NavigationStack(path: $path) {
            ZStack {
                LinearGradient(colors: [Color(red: 0.06, green: 0.18, blue: 0.23), Color(red: 0.08, green: 0.07, blue: 0.17), .black], startPoint: .topLeading, endPoint: .bottomTrailing).ignoresSafeArea()
                ScrollView {
                    VStack(alignment: .leading, spacing: 18) {
                        Label("FILE OBSERVATORY", systemImage: "scope").font(.caption.bold()).tracking(2).foregroundStyle(.mint)
                        Text("Aurora").font(.system(.largeTitle, design: .rounded).weight(.bold))
                        VStack(alignment: .leading, spacing: 14) {
                            ZStack { ForEach(0..<3) { i in Ellipse().strokeBorder(Color.mint.opacity(0.35 + Double(i) * 0.15), lineWidth: 1.5).frame(width: 83, height: 30).rotationEffect(.degrees(Double(i) * 60)) }; Circle().fill(.white).frame(width: 8, height: 8) }.frame(width: 90, height: 80).accessibilityHidden(true)
                            Text("Open a file").font(.title.bold())
                            Text("Read a paper, inspect a dataset, or play a recording.").foregroundStyle(.secondary)
                            Button { pick(nil) } label: { Label("Browse Files", systemImage: "folder").font(.headline).frame(minHeight: 32) }.buttonStyle(.borderedProminent).tint(.mint).foregroundStyle(.black)
                        }.frame(maxWidth: .infinity, alignment: .leading).padding(22).background(panel, in: RoundedRectangle(cornerRadius: 26)).overlay(border(26))
                        Text("Format lenses").font(.title2.bold())
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 145), spacing: 10)], spacing: 10) {
                            ForEach(Lens.allCases) { item in
                                Button { pick(item) } label: {
                                    VStack(alignment: .leading, spacing: 8) {
                                        Image(systemName: item.symbol).font(.title3).foregroundStyle(item.color)
                                        Text(item.rawValue).font(.headline)
                                        Text(item.extensions.joined(separator: " · ").uppercased()).font(.caption2.monospaced()).foregroundStyle(.secondary)
                                    }.frame(maxWidth: .infinity, alignment: .leading).padding().background(panel, in: RoundedRectangle(cornerRadius: 18)).overlay(border(18))
                                }.buttonStyle(.plain).accessibilityHint("Browse matching files")
                            }
                        }
                        Button(action: openSample) { Label("Explore the night-sky sample CSV", systemImage: "sparkles").frame(minHeight: 44) }.foregroundStyle(.mint)
                    }.padding(20).frame(maxWidth: 640)
                }
            }
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(for: URL.self) { FilePreview(url: $0) }
            .fileImporter(isPresented: $picking, allowedContentTypes: types) { result in
                switch result { case .success(let url): path.append(url); case .failure(let err): if (err as NSError).code != NSUserCancelledError { problem = err.localizedDescription } }
            }
            .alert("Couldn’t open file", isPresented: Binding(get: { problem != nil }, set: { if !$0 { problem = nil } })) { Button("OK") { problem = nil } } message: { Text(problem ?? "") }
        }.preferredColorScheme(.dark).tint(.mint)
    }
    private var panel: AnyShapeStyle { solid ? AnyShapeStyle(Color(white: 0.14)) : AnyShapeStyle(.ultraThinMaterial) }
    private func border(_ radius: CGFloat) -> some View { RoundedRectangle(cornerRadius: radius).strokeBorder(.white.opacity(0.18), lineWidth: 1).allowsHitTesting(false) }
    private func pick(_ selection: Lens?) { lens = selection; picking = true }
    private func openSample() {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("Night sky.csv")
        do {
            try "Object,Constellation,Type\nVega,Lyra,Star\nRing Nebula,Lyra,Planetary nebula\nM31,Andromeda,Spiral galaxy\nAlbireo,Cygnus,Double star\n".write(to: url, atomically: true, encoding: .utf8)
            path.append(url)
        } catch { problem = error.localizedDescription }
    }
}
