import SwiftUI
import PhotosUI
import AVFoundation

struct HomeView: View {
    @EnvironmentObject var draftStore: DraftStore

    @State private var activeProject: VideoProject?
    @State private var showVideoPicker = false
    @State private var selectedVideoItems: [PhotosPickerItem] = []

    @State private var showPhotoEditor = false
    @State private var showCollageEditor = false
    @State private var isImporting = false
    @State private var importError: String?

    private let accentLime = Color(red: 0.906, green: 0.957, blue: 0.420)
    private let bgObsidian = Color(red: 0.051, green: 0.059, blue: 0.071)
    private let cardSurface = Color(red: 0.102, green: 0.114, blue: 0.137)

    var body: some View {
        NavigationStack {
            ZStack {
                bgObsidian.ignoresSafeArea()

                ScrollView {
                    VStack(alignment: .leading, spacing: 24) {
                        headerSection

                        // Primary Create Cards
                        VStack(spacing: 14) {
                            Button {
                                showVideoPicker = true
                            } label: {
                                HStack(spacing: 16) {
                                    ZStack {
                                        RoundedRectangle(cornerRadius: 16)
                                            .fill(accentLime)
                                            .frame(width: 56, height: 56)
                                        Image(systemName: "film.stack")
                                            .font(.title2.bold())
                                            .foregroundStyle(.black)
                                    }
                                    VStack(alignment: .leading, spacing: 4) {
                                        Text("New Video Project")
                                            .font(.headline.bold())
                                            .foregroundStyle(.white)
                                        Text("Multi-track timeline, filters, AI cutout & captions")
                                            .font(.caption)
                                            .foregroundStyle(.secondary)
                                    }
                                    Spacer()
                                    Image(systemName: "plus.circle.fill")
                                        .font(.title2)
                                        .foregroundStyle(accentLime)
                                }
                                .padding(18)
                                .background(cardSurface, in: RoundedRectangle(cornerRadius: 22))
                            }

                            HStack(spacing: 14) {
                                Button {
                                    showPhotoEditor = true
                                } label: {
                                    VStack(alignment: .leading, spacing: 10) {
                                        Image(systemName: "wand.and.stars")
                                            .font(.title2)
                                            .foregroundStyle(accentLime)
                                        Text("Photo Editor")
                                            .font(.subheadline.bold())
                                            .foregroundStyle(.white)
                                        Text("Filters, HSL & AI Cutout")
                                            .font(.caption2)
                                            .foregroundStyle(.secondary)
                                    }
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .padding(16)
                                    .background(cardSurface, in: RoundedRectangle(cornerRadius: 20))
                                }

                                Button {
                                    showCollageEditor = true
                                } label: {
                                    VStack(alignment: .leading, spacing: 10) {
                                        Image(systemName: "rectangle.grid.2x2.fill")
                                            .font(.title2)
                                            .foregroundStyle(Color(red: 0.96, green: 0.78, blue: 0.28))
                                        Text("Collage")
                                            .font(.subheadline.bold())
                                            .foregroundStyle(.white)
                                        Text("Grid layouts & export")
                                            .font(.caption2)
                                            .foregroundStyle(.secondary)
                                    }
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .padding(16)
                                    .background(cardSurface, in: RoundedRectangle(cornerRadius: 20))
                                }
                            }
                        }

                        // Drafts Section
                        VStack(alignment: .leading, spacing: 12) {
                            HStack {
                                Text("Recent Drafts")
                                    .font(.headline)
                                    .foregroundStyle(.white)
                                Spacer()
                                Text("\(draftStore.projects.count)")
                                    .font(.caption.monospacedDigit())
                                    .foregroundStyle(.secondary)
                            }

                            if draftStore.projects.isEmpty {
                                VStack(spacing: 8) {
                                    Image(systemName: "tray")
                                        .font(.title2)
                                        .foregroundStyle(.secondary)
                                    Text("No drafts yet. Tap New Video Project to begin.")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                                .frame(maxWidth: .infinity)
                                .padding(28)
                                .background(cardSurface.opacity(0.6), in: RoundedRectangle(cornerRadius: 18))
                            } else {
                                ForEach(draftStore.projects) { project in
                                    Button {
                                        activeProject = project
                                    } label: {
                                        HStack {
                                            VStack(alignment: .leading, spacing: 4) {
                                                Text(project.name)
                                                    .font(.subheadline.bold())
                                                    .foregroundStyle(.white)
                                                Text("\(project.clips.count) clips • \(String(format: "%.1fs", project.totalDuration)) • \(project.aspectRatio.rawValue)")
                                                    .font(.caption)
                                                    .foregroundStyle(.secondary)
                                            }
                                            Spacer()
                                            Image(systemName: "chevron.right")
                                                .foregroundStyle(.secondary)
                                        }
                                        .padding(14)
                                        .background(cardSurface, in: RoundedRectangle(cornerRadius: 16))
                                    }
                                    .contextMenu {
                                        Button(role: .destructive) {
                                            draftStore.delete(project)
                                        } label: {
                                            Label("Delete Draft", systemImage: "trash")
                                        }
                                    }
                                }
                            }
                        }
                    }
                    .padding()
                }

                if isImporting {
                    Color.black.opacity(0.6).ignoresSafeArea()
                    ProgressView("Importing media...")
                        .padding(24)
                        .background(cardSurface, in: RoundedRectangle(cornerRadius: 16))
                }
            }
            .navigationBarHidden(true)
            .photosPicker(
                isPresented: $showVideoPicker,
                selection: $selectedVideoItems,
                maxSelectionCount: 10,
                matching: .videos
            )
            .onChange(of: selectedVideoItems) { newItems in
                guard !newItems.isEmpty else { return }
                Task { await importSelectedVideos(newItems) }
            }
            .fullScreenCover(item: $activeProject) { project in
                VideoEditorView(project: project)
            }
            .fullScreenCover(isPresented: $showPhotoEditor) {
                PhotoEditorView()
            }
            .fullScreenCover(isPresented: $showCollageEditor) {
                CollageEditorView()
            }
            .alert("Import Error", isPresented: .constant(importError != nil)) {
                Button("OK") { importError = nil }
            } message: {
                Text(importError ?? "")
            }
        }
    }

    private var headerSection: some View {
        HStack {
            VStack(alignment: .leading, spacing: 4) {
                Text("KURD EDIT")
                    .font(.system(size: 28, weight: .black, design: .rounded))
                    .foregroundStyle(accentLime)
                Text("Pro Video, Photo & AI Studio")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
        }
        .padding(.top, 8)
    }

    private func importSelectedVideos(_ items: [PhotosPickerItem]) async {
        isImporting = true
        defer {
            isImporting = false
            selectedVideoItems = []
        }

        var importedClips: [VideoClipItem] = []
        for item in items {
            do {
                if let movie = try await item.loadTransferable(type: PickedVideoFile.self) {
                    let fileName = try DraftStore.shared.importMedia(from: movie.url, preferredExtension: movie.url.pathExtension)
                    let asset = AVURLAsset(url: DraftStore.shared.url(for: fileName))
                    let duration = try await asset.load(.duration).seconds
                    let safeDur = max(0.2, duration)
                    importedClips.append(VideoClipItem(fileName: fileName, sourceDuration: safeDur, trimEnd: safeDur))
                }
            } catch {
                importError = error.localizedDescription
            }
        }

        if !importedClips.isEmpty {
            let newProject = VideoProject(
                name: "Edit \(DateFormatter.localizedString(from: Date(), dateStyle: .none, timeStyle: .short))",
                clips: importedClips
            )
            draftStore.save(newProject)
            activeProject = newProject
        }
    }
}

struct PickedVideoFile: Transferable {
    let url: URL

    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(contentType: .movie) { movie in
            SentTransferredFile(movie.url)
        } importing: { received in
            let copy = FileManager.default.temporaryDirectory
                .appendingPathComponent("\(UUID().uuidString).\(received.file.pathExtension.isEmpty ? "mov" : received.file.pathExtension)")
            try FileManager.default.copyItem(at: received.file, to: copy)
            return Self(url: copy)
        }
    }
}
