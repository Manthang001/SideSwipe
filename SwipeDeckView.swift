import Photos
import SwiftUI

/// Single-photo viewer laid out like the Photos app: back button and date on top,
/// photo in the middle, toolbar at the bottom. Swipe left = mark for deletion, right = keep.
struct SwipeDeckView: View {
    @ObservedObject var vm: CleanerViewModel
    @Environment(\.dismiss) private var dismiss

    @State private var dragX: CGFloat = 0
    @State private var isAnimating = false
    @State private var videoToPlay: PHAsset?

    var body: some View {
        ZStack {
            Color(.systemBackground).ignoresSafeArea()
            if vm.cursor >= vm.assets.count {
                ReviewView(vm: vm) { dismiss() }
            } else {
                viewer
            }
        }
        .sheet(item: Binding(
            get: { videoToPlay.map { IdentifiedAsset(asset: $0) } },
            set: { videoToPlay = $0?.asset }
        )) { item in
            VideoSheet(asset: item.asset)
        }
    }

    private var viewer: some View {
        VStack(spacing: 0) {
            topBar
            photo
            bottomBar
        }
    }

    // MARK: Top bar (back button, date and time)

    private var topBar: some View {
        let asset = vm.deckAsset(at: vm.cursor)
        return ZStack {
            VStack(spacing: 1) {
                Text(asset.creationDate.map { Format.day.string(from: $0) } ?? "Unknown Date")
                    .font(.system(size: 15, weight: .semibold))
                Text(asset.creationDate.map { Format.time.string(from: $0) } ?? "")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
            }
            HStack {
                Button { dismiss() } label: {
                    Image(systemName: "chevron.left")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundColor(.primary)
                        .frame(width: 38, height: 38)
                        .background(.ultraThinMaterial, in: Circle())
                }
                Spacer()
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 6)
    }

    // MARK: Photo area

    private var photo: some View {
        let asset = vm.deckAsset(at: vm.cursor)
        return GeometryReader { geo in
            let scale = UIScreen.main.scale
            let size = CGSize(width: geo.size.width * scale, height: geo.size.height * scale)
            let progress = min(abs(dragX) / (geo.size.width * 0.5), 1)
            ZStack {
                // Revealed behind the photo while you drag: red for delete, green for keep.
                ZStack(alignment: dragX < 0 ? .trailing : .leading) {
                    (dragX < 0 ? Color.red : Color.green).opacity(0.18 * progress)
                    Image(systemName: dragX < 0 ? "trash.fill" : "checkmark")
                        .font(.system(size: 30, weight: .semibold))
                        .foregroundColor(dragX < 0 ? .red : .green)
                        .opacity(progress)
                        .padding(.horizontal, 28)
                }

                AssetImageView(asset: asset, targetSize: size)
                    .frame(width: geo.size.width, height: geo.size.height)
                    .offset(x: dragX)
                    .overlay {
                        if asset.mediaType == .video {
                            Button { videoToPlay = asset } label: {
                                Image(systemName: "play.circle.fill")
                                    .symbolRenderingMode(.palette)
                                    .font(.system(size: 64))
                                    .foregroundStyle(.white, .black.opacity(0.45))
                                    .shadow(radius: 4)
                            }
                            .offset(x: dragX)
                        }
                    }
            }
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 12)
                    .onChanged { value in
                        guard !isAnimating else { return }
                        dragX = value.translation.width
                    }
                    .onEnded { value in
                        guard !isAnimating else { return }
                        let threshold = geo.size.width * 0.28
                        let projected = value.predictedEndTranslation.width
                        if value.translation.width < -threshold || projected < -geo.size.width * 0.7 {
                            commit(delete: true, width: geo.size.width)
                        } else if value.translation.width > threshold || projected > geo.size.width * 0.7 {
                            commit(delete: false, width: geo.size.width)
                        } else {
                            withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) { dragX = 0 }
                        }
                    }
            )
        }
        .id(asset.localIdentifier)
        .clipped()
        .onAppear { preloadNext() }
        .onChange(of: vm.cursor) { _ in preloadNext() }
    }

    private func commit(delete: Bool, width: CGFloat) {
        guard !isAnimating, vm.cursor < vm.assets.count else { return }
        isAnimating = true
        UIImpactFeedbackGenerator(style: delete ? .medium : .light).impactOccurred()
        withAnimation(.easeOut(duration: 0.2)) {
            dragX = delete ? -width : width
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) {
            if delete { vm.markCurrent() } else { vm.keepCurrent() }
            var t = Transaction()
            t.disablesAnimations = true
            withTransaction(t) { dragX = 0 }
            isAnimating = false
        }
    }

    private func preloadNext() {
        let scale = UIScreen.main.scale
        let size = CGSize(width: UIScreen.main.bounds.width * scale, height: UIScreen.main.bounds.height * scale * 0.8)
        for i in 1...3 {
            let idx = vm.cursor + i
            if idx < vm.assets.count {
                ImageLoader.preload(vm.deckAsset(at: idx), size: size)
            }
        }
    }

    // MARK: Bottom toolbar (same spacing as the Photos viewer toolbar)

    private var bottomBar: some View {
        HStack {
            Button {
                guard !isAnimating else { return }
                vm.undo()
            } label: {
                Image(systemName: "arrow.uturn.backward")
                    .frame(width: 44, height: 44)
            }
            .disabled(!vm.canUndo)

            Spacer()

            Button { commit(delete: false, width: UIScreen.main.bounds.width) } label: {
                Image(systemName: "checkmark.circle")
                    .frame(width: 44, height: 44)
            }

            Spacer()

            Button { commit(delete: true, width: UIScreen.main.bounds.width) } label: {
                Image(systemName: "trash")
                    .frame(width: 44, height: 44)
                    .overlay(alignment: .topTrailing) {
                        if !vm.marked.isEmpty {
                            Text("\(vm.marked.count)")
                                .font(.system(size: 10, weight: .bold))
                                .foregroundColor(.white)
                                .padding(.horizontal, 5)
                                .padding(.vertical, 1)
                                .background(Color.red, in: Capsule())
                                .offset(x: 6, y: 2)
                        }
                    }
            }
        }
        .font(.system(size: 22))
        .foregroundColor(.primary)
        .padding(.horizontal, 28)
        .padding(.vertical, 4)
    }
}

struct IdentifiedAsset: Identifiable {
    let asset: PHAsset
    var id: String { asset.localIdentifier }
}
