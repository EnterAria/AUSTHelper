import AVFoundation
import SwiftUI
import VisionKit

struct AttendanceView: View {
    @Environment(CampusModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceTransparency) private var solid
    let expectedID: String?
    @State private var scanning = false
    @State private var submitting = false
    @State private var status: String?
    @State private var success = false

    var body: some View {
        NavigationStack {
            Group {
                if scanning {
                    QRScanner { payload in
                        guard scanning else { return }
                        scanning = false
                        guard let payload, let code = AttendanceCode(payload),
                              expectedID == nil || code.activityID == expectedID else {
                            status = String(localized: "请扫描对应活动的签到或签退二维码。")
                            return
                        }
                        submitting = true
                        Task { await submit(code) }
                    }
                } else if submitting {
                    ProgressView("正在提交…")
                } else if let status {
                    ContentUnavailableView {
                        Label(success ? "提交成功" : "未能签到或签退", systemImage: success ? "checkmark.circle" : "qrcode.viewfinder")
                    } description: {
                        Text(status)
                    } actions: {
                        if !success {
                            Button("重新扫描") { Task { await start() } }.prominentAction(solid)
                        }
                    }
                } else { ProgressView() }
            }
            .navigationTitle("扫码签到或签退")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { Button("完成") { dismiss() }.disabled(submitting) }
            .task { await start() }
            .interactiveDismissDisabled(submitting)
        }
    }

    private func start() async {
        status = nil
        guard DataScannerViewController.isSupported else {
            status = String(localized: "此设备不支持系统实时扫码。")
            return
        }
        guard await AVCaptureDevice.requestAccess(for: .video), DataScannerViewController.isAvailable else {
            status = String(localized: "请在系统设置中允许相机访问并检查相机是否可用。")
            return
        }
        scanning = true
    }

    private func submit(_ code: AttendanceCode) async {
        defer { submitting = false }
        do {
            try await model.activities.perform { try await ActivityAPI(token: $0.token).attend(code) }
            success = true
            status = String(localized: "签到或签退已提交到第二课堂。")
            model.activityRevision += 1
        } catch { status = error.localizedDescription }
    }
}

private struct QRScanner: UIViewControllerRepresentable {
    let onResult: (String?) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(onResult: onResult) }

    func makeUIViewController(context: Context) -> DataScannerViewController {
        let scanner = DataScannerViewController(recognizedDataTypes: [.barcode(symbologies: [.qr])],
                                                recognizesMultipleItems: false, isHighlightingEnabled: true)
        scanner.delegate = context.coordinator
        let coordinator = context.coordinator
        Task { @MainActor in
            do { try scanner.startScanning() }
            catch { coordinator.finish(scanner, payload: nil) }
        }
        return scanner
    }

    func updateUIViewController(_ controller: DataScannerViewController, context: Context) {}
    static func dismantleUIViewController(_ controller: DataScannerViewController, coordinator: Coordinator) {
        controller.stopScanning()
        controller.delegate = nil
    }

    @MainActor final class Coordinator: NSObject, DataScannerViewControllerDelegate {
        private var onResult: ((String?) -> Void)?
        init(onResult: @escaping (String?) -> Void) { self.onResult = onResult }

        func dataScanner(_ dataScanner: DataScannerViewController, didAdd addedItems: [RecognizedItem],
                         allItems: [RecognizedItem]) {
            for item in addedItems {
                if case .barcode(let code) = item, let payload = code.payloadStringValue {
                    finish(dataScanner, payload: payload)
                    return
                }
            }
        }

        func dataScanner(_ dataScanner: DataScannerViewController,
                         becameUnavailableWithError error: DataScannerViewController.ScanningUnavailable) {
            finish(dataScanner, payload: nil)
        }

        func finish(_ scanner: DataScannerViewController, payload: String?) {
            let callback = onResult
            onResult = nil
            scanner.stopScanning()
            callback?(payload)
        }
    }
}
