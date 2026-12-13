import AVKit
import Photos
import SwiftUI

enum ImageLoader {
    static let manager = PHCachingImageManager()

    static func preload(_ asset: PHAsset, size: CGSize) {
        let o = PHImageRequestOptions()
        o.deliveryMode = .opportunistic
        o.resizeMode = .fast
        o.isNetworkAccessAllowed = true
        manager.requestImage(for: asset, targetSize: size, contentMode: .aspectFit, options: o) { _, _ in }
    }
}

final class AssetImageModel: ObservableObject {
    @Published var image: UIImage?
    private var requestID: PHImageRequestID?
    private var loadedWidth: CGFloat = 0

    /// Only fetch again when the cell became clearly bigger than the image we already have.
    func reloadIfNeeded(_ asset: PHAsset, size: CGSize, fill: Bool) {
        if size.width > loadedWidth * 1.25 { load(asset, size: size, fill: fill) }
    }

    func load(_ asset: PHAsset, size: CGSize, fill: Bool) {
        cancel()
        loadedWidth = size.width
        let o = PHImageRequestOptions()
        o.deliveryMode = .opportunistic
        o.resizeMode = .fast
        o.isNetworkAccessAllowed = true
        requestID = ImageLoader.manager.requestImage(
            for: asset,
            targetSize: size,
            contentMode: fill ? .aspectFill : .aspectFit,
            options: o
        ) { [weak self] img, _ in
            guard let img = img else { return }
            DispatchQueue.main.async { self?.image = img }
        }
    }

    func cancel() {
        if let id = requestID { ImageLoader.manager.cancelImageRequest(id) }
        requestID = nil
    }

    deinit { cancel() }
}

struct AssetImageView: View {
    let asset: PHAsset
    let targetSize: CGSize
    var fill = false
    @StateObject private var model = AssetImageModel()

    var body: some View {
        ZStack {
            if let img = model.image {
                if fill {
                    Image(uiImage: img).resizable().scaledToFill()
                } else {
                    Image(uiImage: img).resizable().scaledToFit()
                }
            }
        }
        .onAppear { model.load(asset, size: targetSize, fill: fill) }
        .onChange(of: targetSize) { newSize in model.reloadIfNeeded(asset, size: newSize, fill: fill) }
        .onDisappear { model.cancel() }
    }
}

enum Format {
    static func duration(_ seconds: TimeInterval) -> String {
        let s = Int(seconds.rounded())
        return String(format: "%d:%02d", s / 60, s % 60)
    }

    static let day: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "d MMM yyyy"
        return f
    }()

    static let dayMonth: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "d MMM"
        return f
    }()

    /// "13 Dec 2026", "12 Oct – 13 Dec 2026" or "5 Dec 2025 – 13 Dec 2026"
    static func range(_ a: Date, _ b: Date) -> String {
        let (start, end) = a <= b ? (a, b) : (b, a)
        let cal = Calendar.current
        if cal.isDate(start, inSameDayAs: end) { return day.string(from: end) }
        if cal.component(.year, from: start) == cal.component(.year, from: end) {
            return "\(dayMonth.string(from: start)) – \(day.string(from: end))"
        }
        return "\(day.string(from: start)) – \(day.string(from: end))"
    }

    static let month: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "MMM yyyy"
        return f
    }()

    static let time: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "h:mm a"
        return f
    }()
}
