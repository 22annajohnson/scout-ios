import PhotosUI
import ScoutDomain
import SwiftUI
import UniformTypeIdentifiers

/// A selection is a handle, not decoded photo bytes. Request the image only after dismissal.
private struct SinglePhotoPicker: UIViewControllerRepresentable {
    let finish: (NSItemProvider?) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(finish: finish) }
    func makeUIViewController(context: Context) -> PHPickerViewController {
        var configuration = PHPickerConfiguration()
        configuration.selectionLimit = 1
        configuration.filter = .images
        configuration.preferredAssetRepresentationMode = .current
        let picker = PHPickerViewController(configuration: configuration)
        picker.delegate = context.coordinator
        return picker
    }
    func updateUIViewController(_ picker: PHPickerViewController, context: Context) {}

    final class Coordinator: NSObject, PHPickerViewControllerDelegate {
        private let finish: (NSItemProvider?) -> Void
        init(finish: @escaping (NSItemProvider?) -> Void) { self.finish = finish }
        func picker(_ picker: PHPickerViewController, didFinishPicking results: [PHPickerResult]) {
            finish(results.first?.itemProvider)
        }
    }
}

@MainActor
struct PhotoTransfer {
    private var pending: NSItemProvider?
    private(set) var ready: NSItemProvider?
    private(set) var request = 0

    mutating func finish(_ provider: NSItemProvider?) { pending = provider }
    mutating func didDismiss() {
        ready = pending
        pending = nil
        if ready != nil { request += 1 }
    }

    mutating func take() -> NSItemProvider? {
        defer { ready = nil }
        return ready
    }

    static func read(_ provider: NSItemProvider) async throws -> Data {
        try Task.checkCancellation()
        let data: Data = try await withCheckedThrowingContinuation { continuation in
            provider.loadDataRepresentation(forTypeIdentifier: UTType.image.identifier) { data, _ in
                if let data { continuation.resume(returning: data) }
                else { continuation.resume(throwing: OnboardingDeviceFailure.invalidPhoto) }
            }
        }
        return data
    }
}

private struct PhotoSelection: ViewModifier {
    @Binding var presented: Bool
    @Binding var processing: Bool
    @State private var transfer = PhotoTransfer()
    let receive: (Data) async throws -> Void
    let failed: (Error) -> Void

    func body(content: Content) -> some View {
        content.sheet(isPresented: $presented, onDismiss: {
            transfer.didDismiss()
            processing = transfer.ready != nil
        }) {
            SinglePhotoPicker { provider in
                transfer.finish(provider)
                presented = false
            }.ignoresSafeArea()
        }
        .task(id: transfer.request) {
            guard let selected = transfer.take() else { return }
            defer { processing = false }
            do {
                let data = try await PhotoTransfer.read(selected)
                try Task.checkCancellation()
                try await receive(data)
            } catch is CancellationError { return }
            catch { if !Task.isCancelled { failed(error) } }
        }
    }
}

extension View {
    func scoutPhotoPicker(presented: Binding<Bool>, processing: Binding<Bool>,
                          receive: @escaping (Data) async throws -> Void, failed: @escaping (Error) -> Void) -> some View {
        modifier(PhotoSelection(presented: presented, processing: processing, receive: receive, failed: failed))
    }
}
