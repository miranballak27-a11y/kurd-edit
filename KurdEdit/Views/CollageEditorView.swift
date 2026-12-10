import SwiftUI
import PhotosUI

struct CollageEditorView: View {
    @Environment(\.dismiss) private var dismiss

    @State private var selectedItems: [PhotosPickerItem] = []
    @State private var images: [UIImage] = []
    @State private var spacing: CGFloat = 6
    @State private var cornerRadius: CGFloat = 12
    @State private var alertMessage: String?

    private let accentLime = Color(red: 0.906, green: 0.957, blue: 0.420)

    var body: some View {
        NavigationStack {
            VStack(spacing: 16) {
                collageCanvas
                    .frame(width: 320, height: 320)
                    .background(Color.black)
                    .clipShape(RoundedRectangle(cornerRadius: 16))

                PhotosPicker(selection: $selectedItems, maxSelectionCount: 4, matching: .images) {
                    Label("Pick up to 4 Photos", systemImage: "photo.on.rectangle.angled")
                        .font(.subheadline.bold())
                }
                .buttonStyle(.borderedProminent)
                .tint(accentLime)
                .foregroundStyle(.black)

                VStack(spacing: 8) {
                    HStack {
                        Text("Spacing").font(.caption).frame(width: 80, alignment: .leading)
                        Slider(value: $spacing, in: 0...20)
                    }
                    HStack {
                        Text("Corners").font(.caption).frame(width: 80, alignment: .leading)
                        Slider(value: $cornerRadius, in: 0...32)
                    }
                }
                .padding(.horizontal)

                Spacer()
            }
            .padding(.top)
            .navigationTitle("Collage")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { saveCollage() }
                        .disabled(images.isEmpty)
                }
            }
            .onChange(of: selectedItems) { items in
                Task {
                    var loaded: [UIImage] = []
                    for item in items {
                        if let data = try? await item.loadTransferable(type: Data.self),
                           let img = UIImage(data: data) {
                            loaded.append(img)
                        }
                    }
                    images = loaded
                }
            }
            .alert("Collage", isPresented: .constant(alertMessage != nil)) {
                Button("OK") { alertMessage = nil }
            } message: {
                Text(alertMessage ?? "")
            }
        }
    }

    @ViewBuilder
    private var collageCanvas: some View {
        let cols = images.count <= 1 ? [GridItem(.flexible())] : [GridItem(.flexible(), spacing: spacing), GridItem(.flexible(), spacing: spacing)]
        LazyVGrid(columns: cols, spacing: spacing) {
            ForEach(Array(images.enumerated()), id: \.offset) { _, img in
                Image(uiImage: img)
                    .resizable()
                    .scaledToFill()
                    .frame(height: images.count <= 2 ? 300 : 148)
                    .clipShape(RoundedRectangle(cornerRadius: cornerRadius))
            }
        }
        .padding(spacing)
    }

    @MainActor
    private func saveCollage() {
        let renderer = ImageRenderer(content: collageCanvas.frame(width: 1080, height: 1080).background(Color.black))
        if let uiImage = renderer.uiImage {
            UIImageWriteToSavedPhotosAlbum(uiImage, nil, nil, nil)
            alertMessage = "Saved collage to Photos!"
        }
    }
}
