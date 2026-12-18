//
//  ContentView.swift
//  Phototizer
//
//  Created by Michael Fluharty on 2026 SEP 02.
//

import SwiftUI
import AVFoundation
import Photos
import VisionKit

struct ContentView: View {

    private enum Outcome: Equatable {
        case waiting
        case saving(Int)
        case saved(Int)
        case failed(String)
        case permissionNeeded
    }

    /// Comfortable readable column width for wide screens (open Duo, iPad).
    private static let readableMaxWidth: CGFloat = 540

    @State private var isScanning = false
    @State private var outcome: Outcome = .waiting
    @State private var pendingImages: [UIImage] = []
    @State private var showingScannerErrorAlert = false
    @State private var scannerErrorNeedsSettings = false
    @State private var isHingePartiallyOpen = false
    @State private var didApplyLaunchState = false

    @ScaledMetric(relativeTo: .largeTitle) private var iconMetric: CGFloat = 64

    var body: some View {
        GeometryReader { proxy in
            adaptiveContainer(for: proxy)
        }
        .modifier(DuoHingeObserverModifier(isPartiallyOpen: $isHingePartiallyOpen))
        .fullScreenCover(isPresented: $isScanning) {
            DocumentScannerView(
                onFinish: { images in
                    guard !images.isEmpty else { return }
                    pendingImages = images
                    savePendingImages()
                },
                onCancel: { },
                onError: { _ in
                    handleScannerError()
                }
            )
            .ignoresSafeArea()
        }
        .alert("The camera couldn’t scan. Try again.", isPresented: $showingScannerErrorAlert) {
            if scannerErrorNeedsSettings {
                Button("Open Settings") {
                    openSettings()
                }
            }
            Button("OK", role: .cancel) { }
        }
        .onAppear {
            #if DEBUG
            applyUITestLaunchStateIfNeeded()
            #endif
        }
    }

    // MARK: - Adaptive Duo & Scrollable Layout (01.003, 02.002, 02.003, 02.004)

    @ViewBuilder
    private func adaptiveContainer(for proxy: GeometryProxy) -> some View {
        if let division = activeDivisionRect(in: proxy) {
            if division.height >= division.width {
                // Vertical hinge (book posture): keep the welcome column cleanly
                // inside one half so no text or button sits across the fold.
                let leadingWidth = max(0, division.minX)
                let trailingWidth = max(0, proxy.size.width - division.maxX)
                let useLeading = leadingWidth >= trailingWidth

                HStack(spacing: 0) {
                    if useLeading {
                        scrollableWelcomeColumn(availableHeight: proxy.size.height)
                            .frame(width: leadingWidth, height: proxy.size.height)
                        Spacer(minLength: division.width)
                        Color.clear
                            .frame(width: trailingWidth, height: proxy.size.height)
                            .accessibilityHidden(true)
                    } else {
                        Color.clear
                            .frame(width: leadingWidth, height: proxy.size.height)
                            .accessibilityHidden(true)
                        Spacer(minLength: division.width)
                        scrollableWelcomeColumn(availableHeight: proxy.size.height)
                            .frame(width: trailingWidth, height: proxy.size.height)
                    }
                }
                .frame(width: proxy.size.width, height: proxy.size.height)
            } else {
                // Horizontal hinge (tabletop / stacked posture): split viewing
                // content into the upper half and the Scan action into the lower
                // half when both halves fit comfortably, otherwise use the larger half.
                let topHeight = max(0, division.minY)
                let bottomHeight = max(0, proxy.size.height - division.maxY)

                if topHeight >= 200 && bottomHeight >= 180 {
                    VStack(spacing: 0) {
                        ScrollView {
                            VStack(spacing: 20) {
                                Spacer(minLength: 8)
                                headerSection
                                statusSection
                                Spacer(minLength: 8)
                            }
                            .frame(maxWidth: Self.readableMaxWidth)
                            .padding(.horizontal, 24)
                            .padding(.vertical, 16)
                            .frame(maxWidth: .infinity, minHeight: topHeight)
                        }
                        .frame(height: topHeight)

                        Spacer(minLength: division.height)

                        ScrollView {
                            VStack(spacing: 16) {
                                Spacer(minLength: 8)
                                flashTipText
                                scanButton
                                Spacer(minLength: 8)
                            }
                            .frame(maxWidth: Self.readableMaxWidth)
                            .padding(.horizontal, 24)
                            .padding(.vertical, 16)
                            .frame(maxWidth: .infinity, minHeight: bottomHeight)
                        }
                        .frame(height: bottomHeight)
                    }
                    .frame(width: proxy.size.width, height: proxy.size.height)
                } else {
                    let useTop = topHeight >= bottomHeight
                    VStack(spacing: 0) {
                        if useTop {
                            scrollableWelcomeColumn(availableHeight: topHeight)
                                .frame(height: topHeight)
                            Spacer(minLength: division.height)
                            Color.clear
                                .frame(height: bottomHeight)
                                .accessibilityHidden(true)
                        } else {
                            Color.clear
                                .frame(height: topHeight)
                                .accessibilityHidden(true)
                            Spacer(minLength: division.height)
                            scrollableWelcomeColumn(availableHeight: bottomHeight)
                                .frame(height: bottomHeight)
                        }
                    }
                    .frame(width: proxy.size.width, height: proxy.size.height)
                }
            }
        } else {
            scrollableWelcomeColumn(availableHeight: proxy.size.height)
                .frame(width: proxy.size.width, height: proxy.size.height)
        }
    }

    private func activeDivisionRect(in proxy: GeometryProxy) -> CGRect? {
        if #available(iOS 27.1, *) {
            if let region = proxy.reservedRegions(kind: .division)
                .first(where: { $0.isActive && !$0.frame.isEmpty }) {
                return region.frame
            }
        }
        #if DEBUG
        let args = ProcessInfo.processInfo.arguments
        if args.contains("-UITEST_SIMULATE_VERTICAL_HINGE"), proxy.size.width > 300 {
            return CGRect(x: proxy.size.width / 2 - 12, y: 0, width: 24, height: proxy.size.height)
        }
        if args.contains("-UITEST_SIMULATE_HORIZONTAL_HINGE"), proxy.size.height > 300 {
            return CGRect(x: 0, y: proxy.size.height / 2 - 12, width: proxy.size.width, height: 24)
        }
        #endif
        return nil
    }

    private func scrollableWelcomeColumn(availableHeight: CGFloat) -> some View {
        ScrollView {
            VStack(spacing: 24) {
                Spacer(minLength: 16)

                headerSection

                statusSection

                Spacer(minLength: 16)

                VStack(spacing: 12) {
                    flashTipText
                    scanButton
                }
            }
            .frame(maxWidth: Self.readableMaxWidth)
            .padding(.horizontal, 24)
            .padding(.vertical, 24)
            .frame(maxWidth: .infinity, minHeight: max(0, availableHeight))
        }
    }

    // MARK: - Sections

    private var headerSection: some View {
        VStack(spacing: 20) {
            Image(systemName: "photo.stack")
                .font(.system(size: min(iconMetric, 84), weight: .light))
                .foregroundStyle(.tint)
                .accessibilityHidden(true)

            VStack(spacing: 8) {
                Text("Phototizer")
                    .font(.largeTitle.weight(.semibold))
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)

                Text("Scan prints straight to your camera roll.")
                    .font(.title3)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private var statusSection: some View {
        statusView
            .frame(maxWidth: .infinity)
            .padding(.horizontal, 4)
    }

    private var flashTipText: some View {
        Text("Turn the flash off for glossy prints.")
            .font(.subheadline)
            .foregroundStyle(.primary)
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
    }

    private var scanButton: some View {
        Button {
            beginScan()
        } label: {
            Label(scanButtonTitle, systemImage: "camera.viewfinder")
                .font(.title2.weight(.semibold))
                .frame(maxWidth: .infinity, minHeight: 44)
        }
        .buttonStyle(.borderedProminent)
        .controlSize(.large)
        .disabled(isSaving)
    }

    private var scanButtonTitle: String {
        if case .saved = outcome { return "Scan More" }
        return "Scan Photos"
    }

    private var isSaving: Bool {
        if case .saving = outcome { return true }
        return false
    }

    @ViewBuilder
    private var statusView: some View {
        switch outcome {
        case .waiting:
            Text("Point at a print. Shoot as many as you like — every one lands in your camera roll.")
                .font(.body)
                .foregroundStyle(.primary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)

        case .saving(let total):
            VStack(spacing: 12) {
                ProgressView()
                Text(total == 1 ? "Saving 1 photograph…" : "Saving \(total) photographs…")
                    .font(.title3)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }

        case .saved(let count):
            Label {
                Text(count == 1 ? "1 photograph saved" : "\(count) photographs saved")
                    .foregroundStyle(.primary)
            } icon: {
                Image(systemName: "checkmark.circle.fill")
                    .foregroundStyle(.green)
            }
            .font(.title2.weight(.medium))
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)

        case .permissionNeeded:
            VStack(spacing: 14) {
                Text("Phototizer needs permission to add photographs to your library.")
                    .font(.body)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)

                Button("Open Settings") {
                    openSettings()
                }
                .buttonStyle(.bordered)
                .controlSize(.large)
                .tint(.primary)

                if !pendingImages.isEmpty {
                    Button("Try Again") {
                        savePendingImages()
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.large)
                    .tint(.primary)
                }
            }

        case .failed(let message):
            VStack(spacing: 14) {
                Label {
                    Text(message)
                        .foregroundStyle(.primary)
                } icon: {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .foregroundStyle(.red)
                }
                .font(.body)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)

                if !pendingImages.isEmpty {
                    Button("Try Again") {
                        savePendingImages()
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.large)
                    .tint(.primary)
                }
            }
        }
    }

    // MARK: - Actions

    private func beginScan() {
        let status = PhotoSaver.authorizationStatus()
        switch status {
        case .denied, .restricted:
            outcome = .permissionNeeded
            return
        case .authorized, .limited:
            presentScannerIfSupported()
            return
        case .notDetermined:
            Task {
                let granted = await PhotoSaver.requestAddOnlyAccessIfNeeded()
                if granted {
                    presentScannerIfSupported()
                } else {
                    outcome = .permissionNeeded
                }
            }
        @unknown default:
            outcome = .permissionNeeded
        }
    }

    private func presentScannerIfSupported() {
        guard VNDocumentCameraViewController.isSupported else {
            handleScannerError()
            return
        }
        outcome = .waiting
        isScanning = true
    }

    private func savePendingImages() {
        guard !pendingImages.isEmpty else { return }
        let batch = pendingImages
        outcome = .saving(batch.count)

        Task {
            do {
                let written = try await PhotoSaver.save(batch)
                pendingImages = []
                outcome = .saved(written)
            } catch PhotoSaver.Failure.permissionDenied {
                outcome = .permissionNeeded
            } catch {
                outcome = .failed(error.localizedDescription)
            }
        }
    }

    private func handleScannerError() {
        let cameraStatus = AVCaptureDevice.authorizationStatus(for: .video)
        scannerErrorNeedsSettings = (cameraStatus == .denied || cameraStatus == .restricted)
        showingScannerErrorAlert = true
    }

    private func openSettings() {
        if let url = URL(string: UIApplication.openSettingsURLString) {
            UIApplication.shared.open(url)
        }
    }

    #if DEBUG
    private func applyUITestLaunchStateIfNeeded() {
        guard !didApplyLaunchState else { return }
        didApplyLaunchState = true

        let args = ProcessInfo.processInfo.arguments
        guard let idx = args.firstIndex(of: "-UITEST_STATE"), idx + 1 < args.count else {
            return
        }
        switch args[idx + 1] {
        case "permissionNeeded":
            outcome = .permissionNeeded
        case "saved":
            outcome = .saved(3)
        case "failed":
            pendingImages = [UIImage()]
            outcome = .failed("Your photographs could not be saved. Try again.")
        case "scannerError":
            scannerErrorNeedsSettings = true
            showingScannerErrorAlert = true
        default:
            break
        }
    }
    #endif
}

private struct DuoHingeObserverModifier: ViewModifier {
    @Binding var isPartiallyOpen: Bool

    func body(content: Content) -> some View {
        if #available(iOS 27.1, *) {
            content.onHingeChange { _, newContext in
                isPartiallyOpen = (newContext.hinge?.status == .partiallyOpen)
            }
        } else {
            content
        }
    }
}

#Preview {
    ContentView()
}
