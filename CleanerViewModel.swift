import Photos
import SwiftUI

extension PHFetchResult where ObjectType == PHAsset {
    var array: [PHAsset] {
        var out: [PHAsset] = []
        out.reserveCapacity(count)
        enumerateObjects { asset, _, _ in out.append(asset) }
        return out
    }
}

/// Holds the photo library plus the swipe decisions.
@MainActor
final class CleanerViewModel: ObservableObject {
    /// Always in gallery order: oldest first, newest last (same as the Photos app grid).
    @Published private(set) var assets: [PHAsset] = []
    @Published private(set) var marked: Set<String> = []
    @Published private(set) var kept: Set<String> = []
    @Published var cursor = 0
    @Published private(set) var isLoading = false
    @Published private(set) var hasLoaded = false

    /// Swipe deck order. true = start from the newest photo and go back in time.
    @Published var newestFirst: Bool {
        didSet { defaults.set(newestFirst, forKey: key("newestFirst")) }
    }

    private struct Step { let id: String; let wasMarked: Bool }
    private var history: [Step] = []
    private let defaults = UserDefaults.standard

    var canUndo: Bool { !history.isEmpty }

    init() {
        let d = UserDefaults.standard
        self.newestFirst = (d.object(forKey: "all.newestFirst") as? Bool) ?? true
        self.marked = Set(d.stringArray(forKey: "all.marked") ?? [])
        self.kept = Set(d.stringArray(forKey: "all.kept") ?? [])
    }

    private func key(_ s: String) -> String { "all.\(s)" }

    private func save() {
        defaults.set(Array(marked), forKey: key("marked"))
        defaults.set(Array(kept), forKey: key("kept"))
    }

    // MARK: - Loading

    func load() async {
        guard !isLoading else { return }
        isLoading = true
        defer {
            isLoading = false
            hasLoaded = true
        }

        let options = PHFetchOptions()
        options.sortDescriptors = [NSSortDescriptor(key: "creationDate", ascending: true)]
        options.predicate = NSPredicate(
            format: "mediaType == %d OR mediaType == %d",
            PHAssetMediaType.image.rawValue,
            PHAssetMediaType.video.rawValue
        )

        let list = PHAsset.fetchAssets(with: options).array

        assets = list
        let ids = Set(list.map { $0.localIdentifier })
        marked.formIntersection(ids)
        kept.formIntersection(ids)
        save()
        history = []
        cursor = firstUnreviewedCursor()
    }

    // MARK: - Deck navigation

    func deckAsset(at index: Int) -> PHAsset {
        newestFirst ? assets[assets.count - 1 - index] : assets[index]
    }

    func galleryToDeckIndex(_ galleryIndex: Int) -> Int {
        newestFirst ? assets.count - 1 - galleryIndex : galleryIndex
    }

    func firstUnreviewedCursor() -> Int {
        for i in 0..<assets.count {
            let id = deckAsset(at: i).localIdentifier
            if !marked.contains(id) && !kept.contains(id) { return i }
        }
        return assets.count
    }

    func startAtFirstUnreviewed() {
        history = []
        cursor = firstUnreviewedCursor()
    }

    func start(atGalleryIndex index: Int) {
        history = []
        cursor = galleryToDeckIndex(index)
    }

    var reviewedCount: Int {
        marked.count + kept.count
    }

    // MARK: - Decisions

    func markCurrent() {
        guard cursor < assets.count else { return }
        let id = deckAsset(at: cursor).localIdentifier
        marked.insert(id)
        kept.remove(id)
        history.append(Step(id: id, wasMarked: true))
        cursor += 1
        save()
    }

    func keepCurrent() {
        guard cursor < assets.count else { return }
        let id = deckAsset(at: cursor).localIdentifier
        kept.insert(id)
        marked.remove(id)
        history.append(Step(id: id, wasMarked: false))
        cursor += 1
        save()
    }

    func undo() {
        guard let step = history.popLast() else { return }
        if step.wasMarked { marked.remove(step.id) } else { kept.remove(step.id) }
        cursor = max(cursor - 1, 0)
        save()
    }

    func mark(ids: Set<String>) {
        marked.formUnion(ids)
        kept.subtract(ids)
        save()
    }

    func unmark(_ id: String) {
        marked.remove(id)
        save()
    }

    func resetDecisions() {
        marked = []
        kept = []
        history = []
        cursor = 0
        save()
    }

    func markedAssets() -> [PHAsset] {
        assets.filter { marked.contains($0.localIdentifier) }
    }

    // MARK: - Deleting

    /// Asks iOS to delete every marked item. iOS shows its own confirmation alert,
    /// and the items go to Recently Deleted.
    func deleteMarked() async throws -> Int {
        let toDelete = markedAssets()
        guard !toDelete.isEmpty else { return 0 }
        let array = toDelete as NSArray
        try await PHPhotoLibrary.shared().performChanges {
            PHAssetChangeRequest.deleteAssets(array)
        }
        let ids = Set(toDelete.map { $0.localIdentifier })
        assets.removeAll { ids.contains($0.localIdentifier) }
        marked.subtract(ids)
        kept.subtract(ids)
        history = []
        save()
        cursor = firstUnreviewedCursor()
        return toDelete.count
    }
}
