//
//  PhotoSaver.swift
//  Phototizer
//
//  Created by Michael Fluharty on 2026 SEP 02.
//

import UIKit
import Photos

/// Writes captured pages straight to the camera roll.
///
/// Add-only authorisation on purpose: the app can put photographs in and can
/// never read the library back. That is the whole permission surface.
///
/// No album is created. An album would require read/write access to the whole
/// library, and the camera roll was the destination asked for.
///
/// No location is attached. `creationRequestForAsset(from:)` writes no location
/// of its own, and none is added here — the system camera setting stays the
/// single authority on whether a photograph carries a location.
enum PhotoSaver {

    enum Failure: LocalizedError {
        case permissionDenied
        case writeFailed(Error)

        var errorDescription: String? {
            switch self {
            case .permissionDenied:
                return "Phototizer needs permission to add photographs to your library. Turn it on in Settings, under Phototizer."
            case .writeFailed(let underlying):
                return "Your photographs could not be saved: \(underlying.localizedDescription)"
            }
        }
    }

    /// Current add-only Photos authorization status.
    static func authorizationStatus() -> PHAuthorizationStatus {
        PHPhotoLibrary.authorizationStatus(for: .addOnly)
    }

    /// Ensures add-only Photos permission before scanning or saving.
    /// Returns true when authorized (or limited), false when denied/restricted.
    static func requestAddOnlyAccessIfNeeded() async -> Bool {
        switch PHPhotoLibrary.authorizationStatus(for: .addOnly) {
        case .authorized, .limited:
            return true
        case .notDetermined:
            let status = await PHPhotoLibrary.requestAuthorization(for: .addOnly)
            return status == .authorized || status == .limited
        default:
            return false
        }
    }

    /// Saves the entire scanned stack as one atomic batch (all or nothing).
    /// Returns the number of photographs written.
    static func save(_ images: [UIImage]) async throws -> Int {
        guard !images.isEmpty else { return 0 }
        let granted = await requestAddOnlyAccessIfNeeded()
        guard granted else {
            throw Failure.permissionDenied
        }

        do {
            try await PHPhotoLibrary.shared().performChanges {
                for image in images {
                    PHAssetChangeRequest.creationRequestForAsset(from: image)
                }
            }
            return images.count
        } catch {
            throw Failure.writeFailed(error)
        }
    }
}
