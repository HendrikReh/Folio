import FolioCore
import Foundation
import Photos
import Synchronization
import UniformTypeIdentifiers

/// Reads originals out of Apple Photos, through PhotoKit and never from the library's package.
/// The system asks the user before the first access.
public enum ApplePhotos {
    /// macOS ends a program that asks for the photos without saying in its Info.plist why. That
    /// is so with `swift run` and `folio-cli`, which have none.
    public static var isAvailable: Bool {
        Bundle.main.object(forInfoDictionaryKey: "NSPhotoLibraryUsageDescription") != nil
    }

    /// Asks for access unless the user has decided already. There is no access just for
    /// reading; Folio does nothing else with it.
    public static func requestAccess() async -> Bool {
        switch await PHPhotoLibrary.requestAuthorization(for: .readWrite) {
        case .authorized, .limited: true
        default: false
        }
    }

    /// The photos with these identifiers, in this order. One that is gone has no files.
    public static func photos(_ identifiers: [String]) -> [LibraryPhoto] {
        let options = PHFetchOptions()
        options.includeAssetSourceTypes = [.typeUserLibrary, .typeCloudShared, .typeiTunesSynced]
        var assets: [String: PHAsset] = [:]
        PHAsset.fetchAssets(withLocalIdentifiers: identifiers, options: options).enumerateObjects { asset, _, _ in
            assets[asset.localIdentifier] = asset
        }
        return identifiers.map { identifier in
            guard let asset = assets[identifier] else { return LibraryPhoto(taken: nil) { [] } }
            return LibraryPhoto(taken: asset.creationDate) { originals(of: asset) }
        }
    }

    /// The photo as it was imported, and the RAW or JPEG that belongs to it. An edited photo has
    /// its result, and a Live Photo its video, as resources of other types.
    private static func originals(of asset: PHAsset) -> [LibraryPhoto.File] {
        let resources = PHAssetResource.assetResources(for: asset)
        return [PHAssetResourceType.photo, .alternatePhoto].flatMap { type in resources.filter { $0.type == type } }
            .map { resource in
                let name = fileName(resource.originalFilename, type: resource.uniformTypeIdentifier)
                // It never changes, PhotoKit just does not say so.
                nonisolated(unsafe) let resource = resource
                return LibraryPhoto.File(name: name) { try await write(resource, to: $0) }
            }
    }

    /// The name with an extension by which Folio knows the type.
    static func fileName(_ name: String, type: String) -> String {
        guard !SupportedFormats.isSupported(URL(filePath: name)),
            let known = UTType(type)?.tags[.filenameExtension]?.first(where: SupportedFormats.all.contains)
        else { return name }
        return name + "." + known
    }

    private static func write(_ resource: PHAssetResource, to url: URL) async throws {
        guard FileManager.default.createFile(atPath: url.path, contents: nil) else {
            throw CocoaError(.fileWriteUnknown)
        }
        let transfer = Transfer(try FileHandle(forWritingTo: url))
        let options = PHAssetResourceRequestOptions()
        options.isNetworkAccessAllowed = true
        try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                transfer.begin(continuation) {
                    PHAssetResourceManager.default().requestData(for: resource, options: options) { data in
                        transfer.write(data)
                    } completionHandler: { error in
                        let isFull = (error as? PHPhotosError)?.code == .notEnoughSpace
                        transfer.end(isFull ? LibraryError.diskFull : error)
                    }
                }
            }
        } onCancel: {
            transfer.end(CancellationError())
        }
    }

    /// A file on its way out of the library. It ends once: when all is written, at the first
    /// error, or when the task is cancelled, whatever PhotoKit still says after that.
    final class Transfer: Sendable {
        private struct State {
            var file: FileHandle?
            var continuation: CheckedContinuation<Void, any Error>?
            var request: PHAssetResourceDataRequestID?
            var result: Result<Void, any Error>?
        }

        private let state: Mutex<State>
        private let cancel: @Sendable (PHAssetResourceDataRequestID) -> Void

        init(
            _ file: sending FileHandle,
            cancel: @escaping @Sendable (PHAssetResourceDataRequestID) -> Void = {
                PHAssetResourceManager.default().cancelDataRequest($0)
            }
        ) {
            state = Mutex(State(file: file))
            self.cancel = cancel
        }

        func begin(_ continuation: CheckedContinuation<Void, any Error>, _ start: () -> PHAssetResourceDataRequestID) {
            let ended = state.withLock { state in
                if state.result == nil { state.continuation = continuation }
                return state.result
            }
            if let ended { return continuation.resume(with: ended) }
            // Without the lock: PhotoKit may answer before this returns.
            let request = start()
            let hasFailed = state.withLock { state in
                state.request = request
                if case .failure = state.result { return true }
                return false
            }
            if hasFailed { cancel(request) }
        }

        func write(_ data: Data) {
            let problem = state.withLock { state -> (any Error)? in
                do {
                    try state.file?.write(contentsOf: data)
                    return nil
                } catch {
                    return error
                }
            }
            if let problem { end(problem) }
        }

        func end(_ error: (any Error)?) {
            let (continuation, request, result) = state.withLock { state in
                guard state.result == nil else {
                    return (nil as CheckedContinuation<Void, any Error>?, nil as PHAssetResourceDataRequestID?, Result<Void, any Error>.success(()))
                }
                var result = error.map { Result<Void, any Error>.failure($0) } ?? .success(())
                do { try state.file?.close() } catch { if case .success = result { result = .failure(error) } }
                state.file = nil
                state.result = result
                defer { state.continuation = nil }
                return (state.continuation, error == nil ? nil : state.request, result)
            }
            if let request { cancel(request) }
            continuation?.resume(with: result)
        }
    }
}
