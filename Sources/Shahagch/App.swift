import SwiftUI
import UniformTypeIdentifiers

let mongolian = Locale.preferredLanguages.first?.hasPrefix("mn") == true
func text(_ mn: String, _ en: String) -> String { mongolian ? mn : en }

func megabytes(_ bytes: Int) -> String { String(format: "%.1f MB", Double(bytes) / 1_000_000) }

struct Row: Identifiable {
    let id = UUID()
    let name: String
    var message: String
    var failed = false
    var output: URL?
}

@MainActor final class Model: ObservableObject {
    static let shared = Model()
    static let limits = [1, 2, 5, 10]
    @Published var rows: [Row] = []
    @Published var limit = UserDefaults.standard.object(forKey: "limit") as? Int ?? 2 {
        didSet { UserDefaults.standard.set(limit, forKey: "limit") }
    }

    func add(_ urls: [URL]) {
        // ponytail: decimal megabytes, so the result passes whichever definition an upload form uses.
        let bytes = limit * 1_000_000
        for url in urls {
            let row = Row(name: url.lastPathComponent, message: text("Багасгаж байна…", "Shrinking…"))
            rows.insert(row, at: 0)
            Task.detached(priority: .userInitiated) {
                let outcome = Swift.Result { try Shrink.file(url, under: bytes) }
                await self.finish(row.id, outcome)
            }
        }
    }

    private func finish(_ id: UUID, _ outcome: Swift.Result<Shrink.Result, Error>) {
        guard let index = rows.firstIndex(where: { $0.id == id }) else { return }
        switch outcome {
        case .success(let result):
            rows[index].output = result.url
            rows[index].message = "→ \(megabytes(result.bytes))"
                + (result.textLost ? text(" · текст сонгогдохгүй болсон", " · text is no longer selectable") : "")
        case .failure(let error):
            rows[index].failed = true
            switch error as? Shrink.Failure {
            case .alreadySmall:
                rows[index].message = text("Аль хэдийн жижиг байна", "Already small enough")
                rows[index].failed = false
            case .cannotReach:
                rows[index].message = text("Уншигдахуйц чанартай ийм жижиг болгож чадсангүй",
                                           "Cannot get that small and stay readable")
            case .animated:
                rows[index].message = text("Хөдөлгөөнт GIF дэмжихгүй", "Animated GIFs are not supported")
            case .cannotSave:
                rows[index].message = text("Тэр хавтсанд хадгалж чадсангүй", "Could not save next to the original")
            case .locked:
                rows[index].message = text("Нууц үгтэй PDF", "Password-protected PDF")
            default:
                rows[index].message = text("Энэ файлыг уншиж чадсангүй", "Could not read this file")
            }
        }
    }
}

struct Panel: View {
    @ObservedObject var model: Model
    @State private var targeted = false

    var body: some View {
        VStack(spacing: 12) {
            Picker(text("Хамгийн их хэмжээ", "Maximum size"), selection: $model.limit) {
                ForEach(Model.limits, id: \.self) { Text("\($0) MB").tag($0) }
            }
            .pickerStyle(.segmented)
            VStack(spacing: 6) {
                Image(systemName: "arrow.down.doc").font(.system(size: 34))
                Text(text("Зураг эсвэл PDF-ээ энд чирнэ үү, эсвэл дарж сонгоно уу", "Drop images or PDFs here, or click to choose"))
                    .multilineTextAlignment(.center)
            }
            .foregroundStyle(targeted ? Color.accentColor : .secondary)
            .frame(maxWidth: .infinity, minHeight: 120)
            .background(RoundedRectangle(cornerRadius: 12)
                .strokeBorder(style: StrokeStyle(lineWidth: 2, dash: [6]))
                .foregroundStyle(targeted ? Color.accentColor : .secondary.opacity(0.5)))
            .onTapGesture { choose() }
            .dropDestination(for: URL.self) { urls, _ in
                model.add(urls)
                return true
            } isTargeted: { targeted = $0 }
            // A file that failed must not be out of sight, so longer lists scroll.
            if model.rows.count > 5 {
                ScrollView { list }.frame(height: 220)
            } else if !model.rows.isEmpty {
                list
            }
            if model.rows.count > 1 {
                Button(text("Цэвэрлэх", "Clear")) { model.rows = [] }.buttonStyle(.borderless).font(.caption)
                    .frame(maxWidth: .infinity, alignment: .trailing)
            }
        }
        .padding(16)
        .frame(width: 380)
    }

    private var list: some View {
        VStack(spacing: 12) {
            ForEach(model.rows) { row in
                HStack {
                    Image(systemName: row.failed ? "xmark.circle.fill" : row.output == nil ? "hourglass" : "checkmark.circle.fill")
                        .foregroundStyle(row.failed ? .red : row.output == nil ? .secondary : .green)
                    VStack(alignment: .leading) {
                        Text(row.name).lineLimit(1).truncationMode(.middle)
                        Text(row.message).font(.caption).foregroundStyle(row.failed ? .red : .secondary)
                    }
                    Spacer()
                    if let output = row.output {
                        Button(text("Харах", "Show")) { NSWorkspace.shared.activateFileViewerSelecting([output]) }
                    }
                }
            }
        }
    }

    private func choose() {
        let panel = NSOpenPanel()
        panel.allowsMultipleSelection = true
        panel.allowedContentTypes = [.image, .pdf]
        if panel.runModal() == .OK { model.add(panel.urls) }
    }
}

final class Delegate: NSObject, NSApplicationDelegate {
    func application(_ application: NSApplication, open urls: [URL]) {
        Task { @MainActor in Model.shared.add(urls) }
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }
}

struct ShahagchApp: App {
    @NSApplicationDelegateAdaptor(Delegate.self) private var delegate

    var body: some Scene {
        Window("Shahagch", id: "main") { Panel(model: .shared) }
            .windowResizability(.contentSize)
    }
}

/// Renders the window content to a PNG without showing a window.
@MainActor func snapshot(to path: String) {
    _ = NSApplication.shared
    NSApp.appearance = NSAppearance(named: .aqua)
    let model = Model()
    model.limit = 2
    model.rows = [Row(name: "diplom-scan.pdf", message: "→ 1.8 MB", output: URL(fileURLWithPath: "/tmp/x")),
                  Row(name: "passport-photo.png", message: "→ 0.9 MB", output: URL(fileURLWithPath: "/tmp/y"))]
    let view = NSHostingView(rootView: Panel(model: model).background(Color(nsColor: .windowBackgroundColor)))
    view.frame.size = view.fittingSize
    let window = NSWindow(contentRect: view.frame, styleMask: .borderless, backing: .buffered, defer: false)
    window.contentView = view
    view.layoutSubtreeIfNeeded()
    guard let image = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { return }
    view.cacheDisplay(in: view.bounds, to: image)
    try? image.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: path))
}
