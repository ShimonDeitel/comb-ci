import SwiftUI
import PhotosUI

struct ScanView: View {
    @EnvironmentObject var store: Store
    @EnvironmentObject var appModel: AppModel
    var switchToStatements: () -> Void

    @State private var showCamera = false
    @State private var photoItem: PhotosPickerItem?
    @State private var phase: Phase = .idle
    @State private var resultStatement: Statement?
    @State private var showPaywall = false
    @State private var errorMessage: String?

    enum Phase: Equatable { case idle, reading }

    var body: some View {
        NavigationStack {
            ZStack {
                CombBackground()
                content
            }
            .navigationTitle("Comb")
            .navigationDestination(item: $resultStatement) { s in
                ResultsView(statement: s)
            }
            .sheet(isPresented: $showPaywall) { PaywallView() }
            .fullScreenCover(isPresented: $showCamera) {
                DocumentCameraView(
                    onScan: { image in
                        showCamera = false
                        runScan(image)
                    },
                    onCancel: { showCamera = false })
                .ignoresSafeArea()
            }
            .onChange(of: photoItem) { _, item in
                guard let item else { return }
                Task {
                    if let data = try? await item.loadTransferable(type: Data.self),
                       let image = UIImage(data: data) {
                        runScan(image)
                    }
                    photoItem = nil
                }
            }
        }
    }

    @ViewBuilder
    private var content: some View {
        switch phase {
        case .idle: idleState
        case .reading: ReadingView()
        }
    }

    private var idleState: some View {
        ScrollView {
            VStack(spacing: 22) {
                hero
                actions
                reassurance
                if let errorMessage {
                    Text(errorMessage)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 24)
                }
                if !store.isPro {
                    freeMeter
                }
            }
            .padding(20)
        }
    }

    private var hero: some View {
        VStack(spacing: 14) {
            CombMark(size: 76)
                .padding(.top, 24)
            Text("Catch what's bleeding you")
                .font(.title2.weight(.bold))
                .multilineTextAlignment(.center)
            Text("Snap a bank or card statement. Comb reads every line and flags the charges quietly draining your money.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 12)
        }
    }

    private var actions: some View {
        VStack(spacing: 12) {
            Button {
                if appModel.canScan {
                    if DocScanner.isCameraAvailable {
                        showCamera = true
                    } else {
                        errorMessage = "The document camera isn't available here. Pick a statement photo instead."
                    }
                } else {
                    showPaywall = true
                }
            } label: {
                Label("Scan a statement", systemImage: "camera.viewfinder")
            }
            .prominentButton()

            PhotosPicker(selection: $photoItem, matching: .images, photoLibrary: .shared()) {
                Label("Choose from Photos", systemImage: "photo.on.rectangle")
            }
            .softButton()
            .disabled(!appModel.canScan && !store.isPro)
            .opacity(appModel.canScan ? 1 : 0.5)
        }
    }

    private var reassurance: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: "lock.shield.fill")
                .font(.headline)
                .foregroundStyle(Color.combAccent)
            Text("We never store your statement or log into your bank. Your photo is read on device, then only digit-redacted text is analyzed.")
                .font(.footnote)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .padding(14)
        .background(Color.combAccent.opacity(0.10),
                    in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    private var freeMeter: some View {
        VStack(spacing: 6) {
            if appModel.canScan {
                Text("Free scan available")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(Color.combAccent)
            } else {
                Button { showPaywall = true } label: {
                    Text("Out of free scans — unlock unlimited with Pro")
                        .font(.footnote.weight(.semibold))
                }
                .tint(.combAccent)
            }
        }
        .padding(.top, 4)
    }

    private func runScan(_ image: UIImage) {
        errorMessage = nil
        phase = .reading
        Task {
            let statement = await appModel.scan(image: image)
            phase = .idle
            if let statement {
                Haptics.success()
                resultStatement = statement
            } else {
                errorMessage = appModel.lastScanError
                if appModel.scanBlockReason != nil { showPaywall = true }
            }
        }
    }
}

/// The animated "combing" state shown while OCR + AI run.
private struct ReadingView: View {
    @State private var sweep = false

    var body: some View {
        VStack(spacing: 24) {
            ZStack {
                CombMark(size: 90)
                // A blue sweep bar passing over the comb teeth.
                Rectangle()
                    .fill(Color.combAccent.opacity(0.25))
                    .frame(width: 4)
                    .frame(height: 120)
                    .offset(x: sweep ? 60 : -60)
                    .blur(radius: 2)
            }
            .frame(height: 140)

            Text("Combing your statement…")
                .font(.headline)
            Text("Reading every line on device and flagging hidden charges.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 32)
            ProgressView()
                .tint(.combAccent)
        }
        .onAppear {
            withAnimation(.easeInOut(duration: 0.9).repeatForever(autoreverses: true)) {
                sweep = true
            }
        }
    }
}
