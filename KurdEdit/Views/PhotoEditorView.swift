import SwiftUI
import PhotosUI
import CoreImage
import CoreImage.CIFilterBuiltins

struct PhotoEditorView: View {
    @Environment(\.dismiss) private var dismiss

    @State private var selectedItem: PhotosPickerItem?
    @State private var originalImage: UIImage?
    @State private var processedImage: UIImage?

    @State private var selectedFilter: FilterPreset = .none
    @State private var brightness: Double = 0
    @State private var contrast: Double = 1
    @State private var saturation: Double = 1
    @State private var isRemovingBG = false
    @State private var alertMessage: String?

    private let ciContext = CIContext()
    private let accentLime = Color(red: 0.906, green: 0.957, blue: 0.420)

    var body: some View {
        NavigationStack {
            VStack(spacing: 16) {
                ZStack {
                    Color.black
                    if let img = processedImage ?? originalImage {
                        Image(uiImage: img)
                            .resizable()
                            .scaledToFit()
                            .padding()
                    } else {
                        PhotosPicker(selection: $selectedItem, matching: .images) {
                            Label("Select a Photo", systemImage: "photo.badge.plus")
                                .font(.headline)
                                .foregroundStyle(accentLime)
                        }
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: 380)

                if originalImage != nil {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 10) {
                            ForEach(FilterPreset.allCases) { preset in
                                Button(preset.rawValue) {
                                    selectedFilter = preset
                                    applyEdits()
                                }
                                .font(.caption.bold())
                                .padding(.horizontal, 12)
                                .padding(.vertical, 8)
                                .background(selectedFilter == preset ? accentLime : Color(.secondarySystemBackground), in: Capsule())
                                .foregroundStyle(selectedFilter == preset ? .black : .white)
                            }
                        }
                        .padding(.horizontal)
                    }

                    VStack(spacing: 8) {
                        HStack {
                            Text("Brightness").font(.caption).frame(width: 80, alignment: .leading)
                            Slider(value: $brightness, in: -0.5...0.5).onChange(of: brightness) { _ in applyEdits() }
                        }
                        HStack {
                            Text("Contrast").font(.caption).frame(width: 80, alignment: .leading)
                            Slider(value: $contrast, in: 0.5...1.5).onChange(of: contrast) { _ in applyEdits() }
                        }
                        HStack {
                            Text("Saturation").font(.caption).frame(width: 80, alignment: .leading)
                            Slider(value: $saturation, in: 0...2).onChange(of: saturation) { _ in applyEdits() }
                        }

                        Button {
                            Task { await runAICutout() }
                        } label: {
                            if isRemovingBG {
                                ProgressView()
                            } else {
                                Label("AI Remove Background", systemImage: "person.crop.rectangle")
                            }
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(accentLime)
                        .foregroundStyle(.black)
                    }
                    .padding(.horizontal)
                }

                Spacer()
            }
            .navigationTitle("Photo Editor")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    if let finalImg = processedImage ?? originalImage {
                        Button("Save") {
                            UIImageWriteToSavedPhotosAlbum(finalImg, nil, nil, nil)
                            alertMessage = "Saved photo to library!"
                        }
                    }
                }
            }
            .onChange(of: selectedItem) { item in
                Task {
                    if let data = try? await item?.loadTransferable(type: Data.self),
                       let img = UIImage(data: data) {
                        originalImage = img
                        processedImage = img
                    }
                }
            }
            .alert("Photo Editor", isPresented: .constant(alertMessage != nil)) {
                Button("OK") { alertMessage = nil }
            } message: {
                Text(alertMessage ?? "")
            }
        }
    }

    private func applyEdits() {
        guard let img = originalImage, let ci = CIImage(image: img) else { return }
        let dummyClip = VideoClipItem(
            fileName: "",
            sourceDuration: 1,
            trimEnd: 1,
            filter: selectedFilter,
            adjustments: ColorAdjustments(brightness: brightness, contrast: contrast, saturation: saturation)
        )
        let outCI = VideoCompositionEngine.applyFilterAndAdjustments(to: ci, clip: dummyClip)
        if let cg = ciContext.createCGImage(outCI, from: outCI.extent) {
            processedImage = UIImage(cgImage: cg, scale: img.scale, orientation: img.imageOrientation)
        }
    }

    private func runAICutout() async {
        guard let img = processedImage ?? originalImage else { return }
        isRemovingBG = true
        defer { isRemovingBG = false }
        do {
            let cutout = try await VisionAIService.shared.removeBackground(from: img)
            originalImage = cutout
            processedImage = cutout
        } catch {
            alertMessage = error.localizedDescription
        }
    }
}
