import SwiftUI
import UniformTypeIdentifiers

extension View {
    /// Lets the singer choose a file, and gives `use` a copy of it that belongs to the app.
    ///
    /// The system makes the copy. SwiftUI's own importer gives access to the original instead, and an app that singers sign
    /// themselves can be refused that access without a word.
    func filePicker(isPresented: Binding<Bool>, types: [UTType], use: @escaping (URL) -> Void) -> some View {
        modifier(FilePicking(isPresented: isPresented, types: types, use: use))
    }
}

private struct FilePicking: ViewModifier {
    @Binding var isPresented: Bool
    let types: [UTType]
    let use: (URL) -> Void
    @State private var picked: URL?

    func body(content: Content) -> some View {
        // Used only when the window has closed, because a message cannot appear while it is closing.
        content.sheet(isPresented: $isPresented, onDismiss: usePicked) {
            FileWindow(types: types) { url in
                picked = url
                isPresented = false
            }
            .ignoresSafeArea()
        }
    }

    private func usePicked() {
        guard let url = picked else { return }
        picked = nil
        use(url)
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
