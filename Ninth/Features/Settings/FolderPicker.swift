import SwiftUI
import UIKit
import UniformTypeIdentifiers

/// Folder picker presented the UIKit way (modally from the top view controller). Embedding
/// UIDocumentPickerViewController inside a SwiftUI sheet made "Open" unreliable on some
/// iOS versions, and it looked like it wanted a file. This always reports back a URL or an error.
@MainActor
final class FolderPickerPresenter: NSObject, UIDocumentPickerDelegate {
    static let shared = FolderPickerPresenter()
    private var onPick: ((Result<URL, Error>) -> Void)?

    func present(onPick: @escaping (Result<URL, Error>) -> Void) {
        self.onPick = onPick
        let picker = UIDocumentPickerViewController(forOpeningContentTypes: [.folder], asCopy: false)
        picker.allowsMultipleSelection = false
        picker.shouldShowFileExtensions = true
        picker.delegate = self
        picker.modalPresentationStyle = .formSheet
        guard let top = Self.topViewController() else {
            onPick(.failure(PickerError.noWindow))
            return
        }
        top.present(picker, animated: true)
    }

    func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
        if let url = urls.first {
            Log.notice("Folder picked: \(url.lastPathComponent)", category: "vault")
            onPick?(.success(url))
        } else {
            onPick?(.failure(PickerError.nothingPicked))
        }
        onPick = nil
    }

    func documentPickerWasCancelled(_ controller: UIDocumentPickerViewController) {
        Log.info("Folder picker cancelled", category: "vault")
        onPick = nil
    }

    private static func topViewController() -> UIViewController? {
        let scene = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
            .first { $0.activationState == .foregroundActive } ?? UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first
        var top = scene?.windows.first { $0.isKeyWindow }?.rootViewController ?? scene?.windows.first?.rootViewController
        while let presented = top?.presentedViewController { top = presented }
        return top
    }

    enum PickerError: LocalizedError {
        case nothingPicked, noWindow
        var errorDescription: String? {
            switch self {
            case .nothingPicked: "No folder was chosen."
            case .noWindow: "Couldn't open the folder picker — try again."
            }
        }
    }
}

/// A short "how to pick a folder" card, shown above every folder button.
struct FolderPickHint: View {
    var example: String

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Label("Picking a folder on iPhone", systemImage: "hand.tap").font(.caption.weight(.bold))
            Text("Tap the folder (**\(example)**) so you're **inside** it — you'll see its files — then tap **Open** at the top right. Picking the folder that *contains* it works too; I'll find it.")
                .font(.caption).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(10)
        .background(RoundedRectangle(cornerRadius: 8).fill(Theme.sky.opacity(0.12)))
    }
}
