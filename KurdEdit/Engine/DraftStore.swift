import Foundation

final class DraftStore: ObservableObject {
    @Published private(set) var projects: [VideoProject] = []

    static let shared = DraftStore()

    private let fileManager = FileManager.default

    var projectsDirectory: URL {
        let docs = fileManager.urls(for: .documentDirectory, in: .userDomainMask)[0]
        let dir = docs.appendingPathComponent("KurdEditProjects", isDirectory: true)
        if !fileManager.fileExists(atPath: dir.path) {
            try? fileManager.createDirectory(at: dir, withIntermediateDirectories: true)
        }
        return dir
    }

    var mediaDirectory: URL {
        let dir = projectsDirectory.appendingPathComponent("Media", isDirectory: true)
        if !fileManager.fileExists(atPath: dir.path) {
            try? fileManager.createDirectory(at: dir, withIntermediateDirectories: true)
        }
        return dir
    }

    private var indexURL: URL {
        projectsDirectory.appendingPathComponent("drafts.json")
    }

    init() {
        load()
    }

    func url(for fileName: String) -> URL {
        mediaDirectory.appendingPathComponent(fileName)
    }

    func importMedia(from sourceURL: URL, preferredExtension: String? = nil) throws -> String {
        let ext = preferredExtension ?? (sourceURL.pathExtension.isEmpty ? "mov" : sourceURL.pathExtension)
        let fileName = "\(UUID().uuidString).\(ext)"
        let destination = mediaDirectory.appendingPathComponent(fileName)
        let accessed = sourceURL.startAccessingSecurityScopedResource()
        defer {
            if accessed { sourceURL.stopAccessingSecurityScopedResource() }
        }
        if fileManager.fileExists(atPath: destination.path) {
            try fileManager.removeItem(at: destination)
        }
        try fileManager.copyItem(at: sourceURL, to: destination)
        return fileName
    }

    func save(_ project: VideoProject) {
        var updated = project
        updated.updatedAt = Date()
        if let idx = projects.firstIndex(where: { $0.id == updated.id }) {
            projects[idx] = updated
        } else {
            projects.insert(updated, at: 0)
        }
        persist()
    }

    func delete(_ project: VideoProject) {
        projects.removeAll { $0.id == project.id }
        persist()
    }

    private func load() {
        guard let data = try? Data(contentsOf: indexURL),
              let decoded = try? JSONDecoder().decode([VideoProject].self, from: data) else {
            projects = []
            return
        }
        projects = decoded.sorted { $0.updatedAt > $1.updatedAt }
    }

    private func persist() {
        guard let data = try? JSONEncoder().encode(projects) else { return }
        try? data.write(to: indexURL, options: .atomic)
    }
}
