import SwiftUI
import Foundation
import QuickLook
import AVFoundation
import AVKit
import Combine

struct FilePreview: View {
    let url: URL

    var body: some View {
        PreviewPage(url: url)
            .id(url)
            .navigationTitle(url.lastPathComponent)
            .navigationBarTitleDisplayMode(.inline)
    }
}

private struct PreviewProblem: LocalizedError {
    let message: String
    init(_ message: String) { self.message = message }
    var errorDescription: String? { message }
}

private struct PreviewNotice: View {
    let message: String
    var body: some View {
        VStack(spacing: 10) {
            Image(systemName: "doc.badge.ellipsis").font(.largeTitle).accessibilityHidden(true)
            Text(verbatim: message).multilineTextAlignment(.center)
        }
        .foregroundColor(.secondary)
        .padding()
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

// A sandbox-local URL may not need (or grant) scoped access. Balance only a successful start.
private final class PreviewFileAccess: Sendable {
    let url: URL
    private let scoped: Bool
    init(_ url: URL) {
        self.url = url
        scoped = url.startAccessingSecurityScopedResource()
    }
    deinit { if scoped { url.stopAccessingSecurityScopedResource() } }
}

private struct PreviewTable: Decodable, Sendable {
    let title: String
    let rows: [[String]]
    let truncated: Bool
    let error: String?
}

private enum PreviewContent: Sendable {
    case document(PreviewFileAccess), media(PreviewFileAccess)
    case table(PreviewTable), source(String, clipped: Bool)
}

private enum PreviewReader {
    // Nonisolated async work keeps synchronous native parsing and file reads off the UI actor.
    nonisolated static func load(_ url: URL) async throws -> PreviewContent {
        try Task.checkCancellation()
        guard url.isFileURL else { throw PreviewProblem("Choose a local file to preview.") }
        let access = PreviewFileAccess(url)
        defer { withExtendedLifetime(access) {} }
        let info = try url.resourceValues(forKeys: [.isRegularFileKey])
        guard info.isRegularFile == true, FileManager.default.isReadableFile(atPath: url.path) else {
            throw PreviewProblem("This file is missing or cannot be read.")
        }
        switch url.pathExtension.lowercased() {
        case "doc", "docx", "pdf": return .document(access)
        case "mp3", "mp4", "mov", "m4v": return .media(access)
        case "csv", "xls", "xlsx": return .table(try readTable(url))
        case "tex": return try readSource(url)
        default: throw PreviewProblem("This file type does not have a preview.")
        }
    }

    private static func readTable(_ url: URL) throws -> PreviewTable {
        let bytes: Data = try url.withUnsafeFileSystemRepresentation { path in
            guard let path = path, let result = aurora_preview(path) else {
                throw PreviewProblem("The spreadsheet reader returned no preview.")
            }
            defer { aurora_free(result) }
            return Data(bytes: result, count: strlen(result))
        }
        guard let table = try? JSONDecoder().decode(PreviewTable.self, from: bytes) else {
            throw PreviewProblem("The spreadsheet reader returned an invalid preview.")
        }
        if let error = table.error, !error.isEmpty { throw PreviewProblem(error) }
        return table
    }

    private static func readSource(_ url: URL) throws -> PreviewContent {
        let limit = 256 * 1024
        let file = try FileHandle(forReadingFrom: url)
        defer { try? file.close() }
        var data = Data()
        while data.count <= limit {
            guard let chunk = try file.read(upToCount: limit + 1 - data.count), !chunk.isEmpty else { break }
            data.append(chunk)
        }
        let clipped = data.count > limit
        var end = min(data.count, limit)
        // If the first omitted byte continues a scalar, leave the whole scalar out.
        if clipped {
            while end > limit - 3 && data[end] & 0xC0 == 0x80 { end -= 1 }
        }
        guard var text = String(data: data.prefix(end), encoding: .utf8) else {
            throw PreviewProblem("This TeX source is not valid UTF-8.")
        }
        if text.hasPrefix("\u{FEFF}") { text.removeFirst() }
        return .source(text, clipped: clipped)
    }
}

private struct PreviewPage: View {
    let url: URL
    @State private var content: PreviewContent?
    @State private var failure: String?

    var body: some View {
        Group {
            if let failure = failure {
                PreviewNotice(message: failure)
            } else if let content = content {
                switch content {
                case .document(let access):
                    if QLPreviewController.canPreview(access.url as NSURL) {
                        PreviewDocument(url: access.url)
                    } else { PreviewNotice(message: "Quick Look cannot open this document.") }
                case .table(let table): PreviewGrid(table: table)
                case .source(let text, let clipped):
                    if text.isEmpty { PreviewNotice(message: "The source file is empty.") }
                    else {
                        VStack(alignment: .leading, spacing: 0) {
                            if clipped { Text("Showing the first 256 KiB of source.").font(.footnote).padding(8) }
                            ScrollView {
                                Text(verbatim: text).font(.system(.body, design: .monospaced))
                                    .textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading).padding()
                            }
                        }
                    }
                case .media(let access): PreviewMedia(url: access.url)
                }
            } else { ProgressView("Opening file…") }
        }
        .task {
            guard content == nil, failure == nil else { return }
            do {
                let value = try await PreviewReader.load(url)
                try Task.checkCancellation()
                content = value
            } catch {
                if !Task.isCancelled { failure = error.localizedDescription }
            }
        }
    }
}

private struct PreviewDocument: UIViewControllerRepresentable {
    let url: URL
    final class Coordinator: NSObject, QLPreviewControllerDataSource {
        let item: NSURL
        init(url: URL) { item = url as NSURL }
        func numberOfPreviewItems(in controller: QLPreviewController) -> Int { 1 }
        func previewController(_ controller: QLPreviewController, previewItemAt index: Int) -> QLPreviewItem { item }
    }
    func makeCoordinator() -> Coordinator { Coordinator(url: url) }
    func makeUIViewController(context: Context) -> QLPreviewController {
        let controller = QLPreviewController()
        controller.dataSource = context.coordinator
        return controller
    }
    func updateUIViewController(_ controller: QLPreviewController, context: Context) {}
}

private struct PreviewGrid: View {
    let table: PreviewTable
    @ScaledMetric(relativeTo: .body) private var cellWidth: CGFloat = 150
    var body: some View {
        let columns = table.rows.map(\.count).max() ?? 0
        VStack(alignment: .leading, spacing: 8) {
            if !table.title.isEmpty { Text(verbatim: table.title).font(.headline).padding(.horizontal) }
            if table.truncated { Text("Showing a partial spreadsheet.").font(.footnote).padding(.horizontal) }
            if columns == 0 { PreviewNotice(message: "There are no cells to display.") }
            else {
                ScrollView([.vertical, .horizontal]) {
                    LazyVStack(alignment: .leading, spacing: 0) {
                        ForEach(table.rows.indices, id: \.self) { r in
                            HStack(alignment: .top, spacing: 0) {
                                Text("\(r + 1)").font(.caption.monospacedDigit()).foregroundColor(.secondary)
                                    .padding(.vertical, 8).frame(width: 44)
                                ForEach(0..<columns, id: \.self) { c in
                                    HStack(alignment: .top, spacing: 0) {
                                        Divider()
                                        Text(verbatim: c < table.rows[r].count ? table.rows[r][c] : "")
                                            .font(.body).textSelection(.enabled).fixedSize(horizontal: false, vertical: true).padding(8)
                                    }.frame(width: cellWidth, alignment: .leading)
                                }
                            }
                            .background(r.isMultiple(of: 2) ? Color.secondary.opacity(0.08) : Color.clear)
                            Divider()
                        }
                    }.padding(.horizontal, 8)
                }
            }
        }.padding(.vertical, 8)
    }
}

private struct PreviewMedia: View {
    let url: URL
    @Environment(\.scenePhase) private var phase
    @State private var player: AVPlayer?
    @State private var failure: String?

    var body: some View {
        Group {
            if let player = player, let item = player.currentItem {
                Group {
                    if let failure = failure { PreviewNotice(message: failure) }
                    else { VideoPlayer(player: player) }
                }
                .onReceive(item.publisher(for: \.status).receive(on: RunLoop.main)) { status in
                    if status == .failed { failure = item.error?.localizedDescription ?? "This media cannot be played." }
                }
                .onReceive(NotificationCenter.default.publisher(for: .AVPlayerItemFailedToPlayToEndTime, object: item).receive(on: RunLoop.main)) { note in
                    failure = (note.userInfo?[AVPlayerItemFailedToPlayToEndTimeErrorKey] as? Error)?.localizedDescription ?? "Playback was interrupted by an error."
                }
            } else { ProgressView("Preparing player…") }
        }
        .onAppear {
            if player == nil { failure = nil; player = AVPlayer(url: url) }
        }
        .onChange(of: phase) { value in if value != .active { player?.pause() } }
        .onDisappear {
            player?.pause()
            player?.replaceCurrentItem(with: nil)
            player = nil
        }
    }
}
