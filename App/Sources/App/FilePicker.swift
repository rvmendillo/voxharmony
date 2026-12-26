import SwiftUI
import UniformTypeIdentifiers

extension View {
    /// Lets the singer choose a file, and gives `use` a copy of it that belongs to the app. The copy is removed after `use`.
    ///
    /// The system makes the copy. SwiftUI's own importer gives access to the original instead, and an app that singers sign
    /// themselves can be refused that access without a word.
    func filePicker(isPresented: Binding<Bool>, types: [UTType], use: @escaping @MainActor (URL) async -> Void) -> some View {
        modifier(FilePicking(isPresented: isPresented, types: types, use: use))
    }
}

/// Holds a chosen file until its window has closed, because a message cannot appear while it is closing. The system does not
/// say what comes first, the file or the end of the window, so both orders work.
struct Handover {
    private var file: URL?
    private var isOpen = false

    mutating func open() { (file, isOpen) = (nil, true) }

    /// Returns the file when it is time to use it.
    mutating func choose(_ url: URL) -> URL? {
        if isOpen { file = url; return nil }
        return url
    }

    mutating func close() -> URL? {
        defer { (file, isOpen) = (nil, false) }
        return file
    }
}

private struct FilePicking: ViewModifier {
    @Binding var isPresented: Bool
    let types: [UTType]
    let use: @MainActor (URL) async -> Void
    @State private var handover = Handover()

    func body(content: Content) -> some View {
        content
            .onChange(of: isPresented) { _, isPresented in if isPresented { handover.open() } }
            .sheet(isPresented: $isPresented, onDismiss: { start(handover.close()) }) {
                FileWindow(types: types) { url in
                    if let url { start(handover.choose(url)) }
                    isPresented = false
                }
                .ignoresSafeArea()
            }
    }

    private func start(_ url: URL?) {
        guard let url else { return }
        Task {
            await use(url)
            LocalCopy.discard(url)
        }
    }
}

private struct FileWindow: UIViewControllerRepresentable {
    let types: [UTType]
    /// Nil when the singer chose nothing.
    let finish: (URL?) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(finish: finish) }

    func makeUIViewController(context: Context) -> UIDocumentPickerViewController {
        let picker = UIDocumentPickerViewController(forOpeningContentTypes: types, asCopy: true)
        picker.delegate = context.coordinator
        picker.directoryURL = LaunchOptions.current.importFolder
        return picker
    }

    func updateUIViewController(_ picker: UIDocumentPickerViewController, context: Context) {}

    final class Coordinator: NSObject, UIDocumentPickerDelegate {
        private let finish: (URL?) -> Void

        init(finish: @escaping (URL?) -> Void) { self.finish = finish }

        func documentPicker(_ picker: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) { finish(urls.first.map(LocalCopy.adopt)) }
        func documentPickerWasCancelled(_ picker: UIDocumentPickerViewController) { finish(nil) }
    }
}
