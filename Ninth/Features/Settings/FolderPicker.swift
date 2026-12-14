import SwiftUI
import UIKit
import UniformTypeIdentifiers

/// UIKit folder picker. SwiftUI's `.fileImporter(allowedContentTypes: [.folder])` can leave
/// the "Open" button doing nothing for some iCloud app folders (e.g. Obsidian's), and its
/// errors were silently dropped. This wraps UIDocumentPickerViewController directly and
/// always reports back — a URL or a readable error.
struct FolderPicker: UIViewControllerRepresentable {
    var onPick: (Result<URL, Error>) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(onPick: onPick) }

    func makeUIViewController(context: Context) -> UIDocumentPickerViewController {
        let picker = UIDocumentPickerViewController(forOpeningContentTypes: [.folder], asCopy: false)
        picker.allowsMultipleSelection = false
        picker.shouldShowFileExtensions = true
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ controller: UIDocumentPickerViewController, context: Context) {}

    @MainActor
    final class Coordinator: NSObject, UIDocumentPickerDelegate {
        let onPick: (Result<URL, Error>) -> Void
        init(onPick: @escaping (Result<URL, Error>) -> Void) { self.onPick = onPick }

        func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
            if let url = urls.first {
                Log.notice("Folder picked: \(url.lastPathComponent)", category: "vault")
                onPick(.success(url))
            } else {
                onPick(.failure(PickerError.nothingPicked))
            }
        }

        func documentPickerWasCancelled(_ controller: UIDocumentPickerViewController) {
            Log.info("Folder picker cancelled", category: "vault")
        }
    }

    enum PickerError: LocalizedError {
        case nothingPicked
        var errorDescription: String? { "No folder was chosen." }
    }
}
