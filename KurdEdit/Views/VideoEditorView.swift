import SwiftUI
import AVKit
import Photos
import PhotosUI

enum EditorToolTab: String, CaseIterable, Identifiable {
    case trim = "Trim"
    case speed = "Speed"
    case filter = "Filter"
    case adjust = "Adjust"
    case canvas = "Canvas"
    case text = "Text"
    case sticker = "Sticker"
    case audio = "Audio"
    case captions = "AI Captions"

    var id: String { rawValue }

    var icon: String {
        switch self {
        case .trim: return "scissors"
        case .speed: return "speedometer"
        case .filter: return "camera.filters"
        case .adjust: return "slider.horizontal.3"
        case .canvas: return "aspectratio"
        case .text: return "textformat"
        case .sticker: return "face.smiling"
        case .audio: return "waveform"
        case .captions: return "captions.bubble"
        }
    }
}

struct VideoEditorView: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject var draftStore: DraftStore

    @State var project: VideoProject
    @State private var selectedClipIndex: Int = 0
    @State private var activeTab: EditorToolTab = .trim

    @State private var player: AVPlayer = AVPlayer()
    @State private var isPlaying: Bool = false
    @State private var currentTime: Double = 0

    @State private var showAddClipPicker = false
    @State private var addClipItems: [PhotosPickerItem] = []

    @State private var showExportSheet = false
    @State private var exportResolution: ExportResolution = .fhd1080
    @State private var isExporting = false
    @State private var exportProgress: Double = 0
    @State private var exportMessage: String?

    @State private var newTextInput: String = ""
    @State private var isGeneratingCaptions = false
    @StateObject private var audioEngine = AudioEngine.shared

    private let accentLime = Color(red: 0.906, green: 0.957, blue: 0.420)
    private let bgObsidian = Color(red: 0.051, green: 0.059, blue: 0.071)
    private let panelSurface = Color(red: 0.102, green: 0.114, blue: 0.137)

    var selectedClip: VideoClipItem? {
        guard project.clips.indices.contains(selectedClipIndex) else { return nil }
        return project.clips[selectedClipIndex]
    }

    var body: some View {
        ZStack {
            bgObsidian.ignoresSafeArea()

            VStack(spacing: 0) {
                topBar

                // Video Preview
                VideoPlayer(player: player)
                    .frame(maxWidth: .infinity)
                    .frame(height: 340)
                    .background(Color.black)
                    .overlay(alignment: .bottomLeading) {
                        Text(String(format: "%.1fs / %.1fs", currentTime, project.totalDuration))
                            .font(.caption2.monospacedDigit())
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(.black.opacity(0.65), in: Capsule())
                            .padding(10)
                    }

                // Playback & Clip Strip
                timelineStrip

                // Tool Inspector Area
                ScrollView {
                    toolInspector
                        .padding()
                }
                .frame(maxHeight: 220)
                .background(panelSurface)

                // Bottom Tool Bar
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 18) {
                        ForEach(EditorToolTab.allCases) { tab in
                            Button {
                                activeTab = tab
                            } label: {
                                VStack(spacing: 4) {
                                    Image(systemName: tab.icon)
                                        .font(.system(size: 18))
                                    Text(tab.rawValue)
                                        .font(.caption2)
                                }
                                .foregroundStyle(activeTab == tab ? accentLime : .secondary)
                            }
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 10)
                }
                .background(Color.black)
            }
        }
        .task { await rebuildPreview() }
        .onChange(of: project) { updated in
            draftStore.save(updated)
        }
        .photosPicker(isPresented: $showAddClipPicker, selection: $addClipItems, maxSelectionCount: 5, matching: .videos)
        .onChange(of: addClipItems) { items in
            guard !items.isEmpty else { return }
            Task { await appendClips(items) }
        }
        .sheet(isPresented: $showExportSheet) {
            exportSheetView
        }
        .alert("Export", isPresented: .constant(exportMessage != nil)) {
            Button("OK") { exportMessage = nil }
        } message: {
            Text(exportMessage ?? "")
        }
    }

    private var topBar: some View {
        HStack {
            Button {
                draftStore.save(project)
                dismiss()
            } label: {
                Image(systemName: "chevron.left")
                    .font(.headline)
                    .foregroundStyle(.white)
            }

            TextField("Project Name", text: $project.name)
                .font(.subheadline.bold())
                .foregroundStyle(.white)
                .multilineTextAlignment(.center)

            Button {
                showExportSheet = true
            } label: {
                Text("Export")
                    .font(.subheadline.bold())
                    .foregroundStyle(.black)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 6)
                    .background(accentLime, in: Capsule())
            }
        }
        .padding(.horizontal)
        .padding(.vertical, 10)
    }

    private var timelineStrip: some View {
        VStack(spacing: 8) {
            HStack {
                Button {
                    if isPlaying {
                        player.pause()
                    } else {
                        player.play()
                    }
                    isPlaying.toggle()
                } label: {
                    Image(systemName: isPlaying ? "pause.fill" : "play.fill")
                        .font(.title3)
                        .foregroundStyle(accentLime)
                }

                Spacer()

                Button {
                    showAddClipPicker = true
                } label: {
                    Label("Add Clip", systemImage: "plus.square.on.square")
                        .font(.caption.bold())
                        .foregroundStyle(.white)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(panelSurface, in: Capsule())
                }
            }
            .padding(.horizontal)

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(Array(project.clips.enumerated()), id: \.element.id) { idx, clip in
                        Button {
                            selectedClipIndex = idx
                        } label: {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Clip \(idx + 1)")
                                    .font(.caption2.bold())
                                Text(String(format: "%.1fs", clip.trimmedDuration))
                                    .font(.caption2.monospacedDigit())
                            }
                            .foregroundStyle(selectedClipIndex == idx ? .black : .white)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 8)
                            .background(selectedClipIndex == idx ? accentLime : panelSurface, in: RoundedRectangle(cornerRadius: 10))
                        }
                    }
                }
                .padding(.horizontal)
            }
        }
        .padding(.vertical, 8)
    }

    @ViewBuilder
    private var toolInspector: some View {
        switch activeTab {
        case .trim:
            if project.clips.indices.contains(selectedClipIndex) {
                VStack(alignment: .leading, spacing: 10) {
                    Text("Trim Clip \(selectedClipIndex + 1)")
                        .font(.caption.bold())
                    HStack {
                        Text("Start: \(String(format: "%.1fs", project.clips[selectedClipIndex].trimStart))")
                            .font(.caption2)
                        Slider(
                            value: $project.clips[selectedClipIndex].trimStart,
                            in: 0...max(0.1, project.clips[selectedClipIndex].trimEnd - 0.2)
                        )
                    }
                    HStack {
                        Text("End: \(String(format: "%.1fs", project.clips[selectedClipIndex].trimEnd))")
                            .font(.caption2)
                        Slider(
                            value: $project.clips[selectedClipIndex].trimEnd,
                            in: min(project.clips[selectedClipIndex].trimStart + 0.2, project.clips[selectedClipIndex].sourceDuration)...project.clips[selectedClipIndex].sourceDuration
                        )
                    }
                    HStack {
                        Button("Apply & Preview") {
                            Task { await rebuildPreview() }
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(accentLime)
                        .foregroundStyle(.black)

                        if project.clips.count > 1 {
                            Button("Delete Clip", role: .destructive) {
                                project.clips.remove(at: selectedClipIndex)
                                selectedClipIndex = max(0, selectedClipIndex - 1)
                                Task { await rebuildPreview() }
                            }
                            .buttonStyle(.bordered)
                        }
                    }
                }
            }
        case .speed:
            if project.clips.indices.contains(selectedClipIndex) {
                VStack(alignment: .leading, spacing: 10) {
                    Text("Playback Speed: \(String(format: "%.2fx", project.clips[selectedClipIndex].speed))")
                        .font(.caption.bold())
                    Slider(value: $project.clips[selectedClipIndex].speed, in: 0.25...4.0, step: 0.25)
                    Button("Apply Speed") { Task { await rebuildPreview() } }
                        .buttonStyle(.borderedProminent).tint(accentLime).foregroundStyle(.black)
                }
            }
        case .filter:
            if project.clips.indices.contains(selectedClipIndex) {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 10) {
                        ForEach(FilterPreset.allCases) { preset in
                            Button {
                                project.clips[selectedClipIndex].filter = preset
                                Task { await rebuildPreview() }
                            } label: {
                                Text(preset.rawValue)
                                    .font(.caption.bold())
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 8)
                                    .background(project.clips[selectedClipIndex].filter == preset ? accentLime : Color.black, in: Capsule())
                                    .foregroundStyle(project.clips[selectedClipIndex].filter == preset ? .black : .white)
                            }
                        }
                    }
                }
            }
        case .adjust:
            if project.clips.indices.contains(selectedClipIndex) {
                VStack(spacing: 8) {
                    adjustRow("Brightness", value: $project.clips[selectedClipIndex].adjustments.brightness, range: -0.5...0.5)
                    adjustRow("Contrast", value: $project.clips[selectedClipIndex].adjustments.contrast, range: 0.5...1.5)
                    adjustRow("Saturation", value: $project.clips[selectedClipIndex].adjustments.saturation, range: 0.0...2.0)
                    adjustRow("Warmth", value: $project.clips[selectedClipIndex].adjustments.warmth, range: -1.0...1.0)
                    Button("Apply Adjustments") { Task { await rebuildPreview() } }
                        .buttonStyle(.borderedProminent).tint(accentLime).foregroundStyle(.black)
                }
            }
        case .canvas:
            VStack(alignment: .leading, spacing: 12) {
                Text("Aspect Ratio").font(.caption.bold())
                HStack {
                    ForEach(AspectRatioPreset.allCases) { ratio in
                        Button(ratio.rawValue) {
                            project.aspectRatio = ratio
                            Task { await rebuildPreview() }
                        }
                        .font(.caption2.bold())
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(project.aspectRatio == ratio ? accentLime : Color.black, in: Capsule())
                        .foregroundStyle(project.aspectRatio == ratio ? .black : .white)
                    }
                }
                Text("Background").font(.caption.bold())
                HStack {
                    ForEach(CanvasBackground.allCases) { bg in
                        Button(bg.rawValue) {
                            project.canvasBackground = bg
                            Task { await rebuildPreview() }
                        }
                        .font(.caption2.bold())
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(project.canvasBackground == bg ? accentLime : Color.black, in: Capsule())
                        .foregroundStyle(project.canvasBackground == bg ? .black : .white)
                    }
                }
            }
        case .text:
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    TextField("Enter overlay text...", text: $newTextInput)
                        .textFieldStyle(.roundedBorder)
                    Button("Add") {
                        guard !newTextInput.trimmingCharacters(in: .whitespaces).isEmpty else { return }
                        let item = TextOverlayItem(text: newTextInput, startTime: currentTime, endTime: min(project.totalDuration, currentTime + 3.0))
                        project.textOverlays.append(item)
                        newTextInput = ""
                        Task { await rebuildPreview() }
                    }
                    .buttonStyle(.borderedProminent).tint(accentLime).foregroundStyle(.black)
                }
                ForEach(project.textOverlays) { overlay in
                    HStack {
                        Text(overlay.text).font(.caption)
                        Spacer()
                        Button(role: .destructive) {
                            project.textOverlays.removeAll { $0.id == overlay.id }
                            Task { await rebuildPreview() }
                        } label: { Image(systemName: "trash") }
                    }
                }
            }
        case .sticker:
            VStack(alignment: .leading, spacing: 10) {
                Text("Tap to add sticker").font(.caption.bold())
                HStack(spacing: 14) {
                    ForEach(["🔥", "✨", "🎬", "💛", "🚀", "⭐️"], id: \.self) { emoji in
                        Button(emoji) {
                            let s = StickerOverlayItem(symbol: emoji, startTime: currentTime, endTime: min(project.totalDuration, currentTime + 3.0))
                            project.stickers.append(s)
                            Task { await rebuildPreview() }
                        }
                        .font(.title2)
                    }
                }
            }
        case .audio:
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Button {
                        if audioEngine.isRecording {
                            if let rec = audioEngine.stopVoiceoverRecording() {
                                let track = AudioTrackItem(title: "Voiceover", fileName: rec.url.lastPathComponent, startTime: currentTime, duration: rec.duration, isVoiceover: true)
                                project.audioTracks.append(track)
                                Task { await rebuildPreview() }
                            }
                        } else {
                            _ = try? audioEngine.startVoiceoverRecording()
                        }
                    } label: {
                        Label(
                            audioEngine.isRecording ? "Stop (\(String(format: "%.1fs", audioEngine.elapsedSeconds)))" : "Record Voiceover",
                            systemImage: audioEngine.isRecording ? "stop.circle.fill" : "mic.circle.fill"
                        )
                        .font(.caption.bold())
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(audioEngine.isRecording ? .red : accentLime)
                    .foregroundStyle(audioEngine.isRecording ? .white : .black)
                }
                if project.clips.indices.contains(selectedClipIndex) {
                    Toggle("Mute Clip Audio", isOn: $project.clips[selectedClipIndex].isMuted)
                        .font(.caption)
                        .onChange(of: project.clips[selectedClipIndex].isMuted) { _ in
                            Task { await rebuildPreview() }
                        }
                }
            }
        case .captions:
            VStack(alignment: .leading, spacing: 10) {
                Text("Generate on-device speech captions from the selected clip.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Button {
                    Task { await runAutoCaptions() }
                } label: {
                    if isGeneratingCaptions {
                        ProgressView()
                    } else {
                        Label("Generate Auto-Captions", systemImage: "captions.bubble.fill")
                    }
                }
                .buttonStyle(.borderedProminent).tint(accentLime).foregroundStyle(.black)
                .disabled(isGeneratingCaptions || selectedClip == nil)
            }
        }
    }

    private func adjustRow(_ title: String, value: Binding<Double>, range: ClosedRange<Double>) -> some View {
        HStack {
            Text(title).font(.caption2).frame(width: 75, alignment: .leading)
            Slider(value: value, in: range)
        }
    }

    private var exportSheetView: some View {
        NavigationStack {
            Form {
                Picker("Resolution", selection: $exportResolution) {
                    ForEach(ExportResolution.allCases) { res in
                        Text(res.rawValue).tag(res)
                    }
                }
                if isExporting {
                    ProgressView(value: exportProgress) {
                        Text("Rendering MP4... \(Int(exportProgress * 100))%")
                    }
                }
            }
            .navigationTitle("Export Video")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") { showExportSheet = false }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save to Photos") {
                        Task { await runExport() }
                    }
                    .disabled(isExporting)
                }
            }
        }
        .presentationDetents([.medium])
    }

    private func rebuildPreview() async {
        guard !project.clips.isEmpty else { return }
        do {
            let (comp, videoComp, audioMix) = try await VideoCompositionEngine.shared.buildComposition(for: project, resolution: .hd720)
            let item = AVPlayerItem(asset: comp)
            item.videoComposition = videoComp
            item.audioMix = audioMix
            player.replaceCurrentItem(with: item)
        } catch {
            // Keep previous player state
        }
    }

    private func appendClips(_ items: [PhotosPickerItem]) async {
        defer { addClipItems = [] }
        for item in items {
            if let movie = try? await item.loadTransferable(type: PickedVideoFile.self),
               let fileName = try? DraftStore.shared.importMedia(from: movie.url, preferredExtension: movie.url.pathExtension) {
                let asset = AVURLAsset(url: DraftStore.shared.url(for: fileName))
                let duration = (try? await asset.load(.duration).seconds) ?? 1.0
                let safeDur = max(0.2, duration)
                project.clips.append(VideoClipItem(fileName: fileName, sourceDuration: safeDur, trimEnd: safeDur))
            }
        }
        await rebuildPreview()
    }

    private func runAutoCaptions() async {
        guard let clip = selectedClip else { return }
        isGeneratingCaptions = true
        defer { isGeneratingCaptions = false }
        do {
            let url = DraftStore.shared.url(for: clip.fileName)
            let captions = try await VisionAIService.shared.generateAutoCaptions(from: url)
            project.textOverlays.append(contentsOf: captions)
            await rebuildPreview()
        } catch {
            exportMessage = error.localizedDescription
        }
    }

    private func runExport() async {
        isExporting = true
        exportProgress = 0
        defer { isExporting = false }
        do {
            let url = try await VideoCompositionEngine.shared.exportVideo(project: project, resolution: exportResolution) { p in
                exportProgress = p
            }
            try await PHPhotoLibrary.shared().performChanges {
                PHAssetChangeRequest.creationRequestForAssetFromVideo(atFileURL: url)
            }
            showExportSheet = false
            exportMessage = "Saved to Photos!"
        } catch {
            exportMessage = error.localizedDescription
        }
    }
}
