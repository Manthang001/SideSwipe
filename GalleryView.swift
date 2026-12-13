import Photos
import SwiftUI

/// Remembers which grid cells are on screen, so a zoom change can keep your place
/// and the header can show the date range of what you are looking at.
final class VisibleTracker: ObservableObject {
    var visible = Set<Int>()
    var assetDate: ((Int) -> Date?)?
    @Published var rangeText = ""
    private var scheduled = false

    func anchorIndex() -> Int? {
        guard !visible.isEmpty else { return nil }
        let sorted = visible.sorted()
        return sorted[sorted.count / 2]
    }

    /// Cheap to call from every cell: at most one update per 0.1 s.
    func changed() {
        guard !scheduled else { return }
        scheduled = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) { [weak self] in
            guard let self = self else { return }
            self.scheduled = false
            self.recompute()
        }
    }

    private func recompute() {
        guard let lo = visible.min(), let hi = visible.max(),
              let first = assetDate?(lo), let last = assetDate?(hi) else {
            if !rangeText.isEmpty { rangeText = "" }
            return
        }
        let text = Format.range(first, last)
        if text != rangeText { rangeText = text }
    }
}

/// The pinch scale lives here, not in the screen's @State, so a pinch only redraws the
/// small wrapper below instead of rebuilding the whole grid on every frame.
final class ZoomState: ObservableObject {
    @Published var scale: CGFloat = 1
}

struct ZoomScaled<Content: View>: View {
    @ObservedObject var zoom: ZoomState
    let content: Content

    init(zoom: ZoomState, @ViewBuilder content: () -> Content) {
        self.zoom = zoom
        self.content = content()
    }

    var body: some View {
        content.scaleEffect(zoom.scale)
    }
}

/// Library screen modelled on the iPhone Photos app: the grid runs edge to edge under a
/// see-through header, pinch to zoom between big thumbnails and a month-labelled overview,
/// Select mode, a media filter, and a floating pill at the bottom.
struct GalleryView: View {
    @ObservedObject var vm: CleanerViewModel
    let title: String

    @StateObject private var tracker = VisibleTracker()
    @State private var showDeck = false
    @State private var showReview = false
    @State private var didInitialScroll = false
    @State private var selecting = false
    @State private var selection: Set<String> = []
    @State private var zoomIndex = 2
    @StateObject private var zoom = ZoomState()
    @State private var liveLabels = false

    /// Columns per zoom level. Pinch out = more columns, pinch in = fewer.
    private let levels = [1, 2, 3, 4, 6, 9, 13]
    private let headerHeight: CGFloat = 72

    var body: some View {
        NavigationStack {
            GeometryReader { geo in
                let top = geo.safeAreaInsets.top
                let bottom = geo.safeAreaInsets.bottom
                ZStack {
                    content(top: top, bottom: bottom, width: geo.size.width)
                    VStack(spacing: 0) {
                        header(top: top)
                        Spacer()
                        bottomBar
                            .padding(.bottom, bottom + 6)
                    }
                }
                .ignoresSafeArea()
                .background(Color(.systemBackground).ignoresSafeArea())
            }
            .toolbar(.hidden, for: .navigationBar)
            .fullScreenCover(isPresented: $showDeck) { SwipeDeckView(vm: vm) }
            .sheet(isPresented: $showReview) {
                ReviewView(vm: vm) { showReview = false }
            }
        }
        .task {
            tracker.assetDate = { [vm] index in
                index < vm.assets.count ? vm.assets[index].creationDate : nil
            }
            if !vm.hasLoaded { await vm.load() }
            tracker.changed()
        }
    }

    // MARK: Header (blends into the grid)

    private var headerTitle: String {
        guard selecting else { return title }
        switch selection.count {
        case 0: return "Select Items"
        case 1: return "1 Item Selected"
        default: return "\(selection.count) Items Selected"
        }
    }

    private func header(top: CGFloat) -> some View {
        ZStack(alignment: .bottom) {
            // Fades from the background colour to clear, so the photos show through underneath.
            LinearGradient(
                stops: [
                    .init(color: Color(.systemBackground).opacity(0.9), location: 0),
                    .init(color: Color(.systemBackground).opacity(0.7), location: 0.55),
                    .init(color: Color(.systemBackground).opacity(0), location: 1)
                ],
                startPoint: .top,
                endPoint: .bottom
            )
            .allowsHitTesting(false)

            HStack(alignment: .top, spacing: 10) {
                VStack(alignment: .leading, spacing: 0) {
                    Text(headerTitle)
                        .font(.system(size: selecting ? 22 : 34, weight: .bold))
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                    if !selecting && !tracker.rangeText.isEmpty {
                        Text(tracker.rangeText)
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                }
                Spacer(minLength: 8)
                if !selecting { filterButton }
                Button {
                    selecting.toggle()
                    selection = []
                } label: {
                    Text(selecting ? "Cancel" : "Select")
                        .font(.system(size: 17, weight: selecting ? .semibold : .regular))
                        .foregroundColor(.primary)
                        .padding(.horizontal, 18)
                        .frame(height: 44)
                        .background(.ultraThinMaterial, in: Capsule())
                }
                .disabled(vm.assets.isEmpty)
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 6)
        }
        .frame(height: top + headerHeight)
    }

    private var filterButton: some View {
        Menu {
            Picker("Show", selection: Binding(
                get: { vm.filter },
                set: { newValue in
                    vm.filter = newValue
                    didInitialScroll = false
                    tracker.visible.removeAll()
                    Task { await vm.load() }
                }
            )) {
                ForEach(MediaFilter.allCases) { f in
                    Label(f.title, systemImage: f.icon).tag(f)
                }
            }
            Divider()
            Picker("Swipe order", selection: $vm.newestFirst) {
                Text("Newest First").tag(true)
                Text("Oldest First").tag(false)
            }
            Button(role: .destructive) { vm.resetDecisions() } label: {
                Label("Reset All Swipes", systemImage: "arrow.counterclockwise")
            }
        } label: {
            Image(systemName: "line.3.horizontal.decrease")
                .font(.system(size: 17, weight: .medium))
                .foregroundColor(vm.filter == .all ? .primary : .blue)
                .frame(width: 44, height: 44)
                .background(.ultraThinMaterial, in: Circle())
        }
    }

    // MARK: Grid

    @ViewBuilder
    private func content(top: CGFloat, bottom: CGFloat, width: CGFloat) -> some View {
        if vm.isLoading {
            ProgressView()
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if vm.assets.isEmpty {
            VStack(spacing: 8) {
                Image(systemName: vm.filter.icon)
                    .font(.system(size: 44))
                    .foregroundStyle(.secondary)
                Text(vm.filter == .all ? "No Photos or Videos" : "No \(vm.filter.title)")
                    .font(.title3.bold())
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            let cols = levels[zoomIndex]
            let columns = Array(repeating: GridItem(.flexible(), spacing: 1), count: cols)
            let side = (width - CGFloat(cols - 1)) / CGFloat(cols)
            // Month labels show from the first zoom-out step, and appear live while pinching out.
            let showLabels = cols >= 4 || liveLabels
            ZoomScaled(zoom: zoom) {
              ScrollViewReader { proxy in
                ScrollView {
                    Color.clear.frame(height: top + headerHeight)
                    LazyVGrid(columns: columns, spacing: 1) {
                        ForEach(0..<vm.assets.count, id: \.self) { index in
                            cell(index: index, cols: cols, side: side, showLabels: showLabels)
                        }
                    }
                    Color.clear.frame(height: bottom + 90).id("bottom")
                }
                .simultaneousGesture(pinch(proxy))
                .onAppear { scrollToEnd(proxy) }
                .onChange(of: vm.assets.count) { _ in scrollToEnd(proxy) }
              }
            }
        }
    }

    @ViewBuilder
    private func cell(index: Int, cols: Int, side: CGFloat, showLabels: Bool) -> some View {
        if index < vm.assets.count {
            gridCell(asset: vm.assets[index], index: index, cols: cols, side: side, showLabels: showLabels)
        }
    }

    private func gridCell(asset: PHAsset, index: Int, cols: Int, side: CGFloat, showLabels: Bool) -> some View {
        let id = asset.localIdentifier
        let label = showLabels ? vm.monthLabels[id] : nil
        return ThumbCell(
            asset: asset,
            side: side,
            isMarked: vm.marked.contains(id),
            isSelected: selection.contains(id),
            selecting: selecting,
            compact: cols >= 8
        )
        .id(id)
        .overlay(alignment: .topLeading) {
            if let label = label {
                monthChip(label)
            }
        }
        .zIndex(label == nil ? 0 : 1)
        .onAppear {
            tracker.visible.insert(index)
            tracker.changed()
        }
        .onDisappear {
            tracker.visible.remove(index)
            tracker.changed()
        }
        .onTapGesture {
            if selecting {
                if selection.contains(id) { selection.remove(id) } else { selection.insert(id) }
            } else {
                vm.start(atGalleryIndex: index)
                showDeck = true
            }
        }
    }

    private func monthChip(_ text: String) -> some View {
        let parts = text.split(separator: " ")
        return HStack(spacing: 4) {
            Text(String(parts.first ?? ""))
                .foregroundColor(.white)
            if parts.count > 1 {
                Text(String(parts[1]))
                    .foregroundColor(.white.opacity(0.6))
            }
        }
        .font(.system(size: 14, weight: .bold))
        .fixedSize()
        .padding(.horizontal, 9)
        .padding(.vertical, 4)
        .background(Color.black.opacity(0.7), in: Capsule())
        .padding(5)
        .allowsHitTesting(false)
    }

    /// The grid follows your fingers while you pinch. On release it settles on the nearest
    /// zoom level and the leftover scale eases back to 1, so there is no jump.
    private func pinch(_ proxy: ScrollViewProxy) -> some Gesture {
        let current = CGFloat(levels[zoomIndex])
        let lowest = current / CGFloat(levels.last ?? 1)    // furthest zoom out
        let highest = current / CGFloat(levels.first ?? 1)  // furthest zoom in
        return MagnificationGesture()
            .onChanged { value in
                let clamped = min(max(value, lowest), highest)
                zoom.scale = clamped
                let live = clamped < 0.9
                if live != liveLabels { liveLabels = live }
            }
            .onEnded { _ in
                finishPinch(proxy)
            }
    }

    private func finishPinch(_ proxy: ScrollViewProxy) {
        let old = levels[zoomIndex]
        let scale = zoom.scale
        let target = Double(old) / Double(scale)
        let next = levels.indices.min { lhs, rhs in
            abs(log(Double(levels[lhs])) - log(target)) < abs(log(Double(levels[rhs])) - log(target))
        } ?? zoomIndex

        if next == zoomIndex {
            withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) { zoom.scale = 1 }
            if liveLabels { liveLabels = false }
            return
        }

        let ratio = CGFloat(old) / CGFloat(levels[next])
        let anchor = tracker.anchorIndex()
        var t = Transaction()
        t.disablesAnimations = true
        withTransaction(t) {
            zoomIndex = next
            zoom.scale = scale / ratio
        }
        DispatchQueue.main.async {
            if let a = anchor, a < vm.assets.count {
                proxy.scrollTo(vm.assets[a].localIdentifier, anchor: .center)
            }
            withAnimation(.easeOut(duration: 0.22)) { zoom.scale = 1 }
            liveLabels = false
        }
    }

    private func scrollToEnd(_ proxy: ScrollViewProxy) {
        guard !didInitialScroll, !vm.assets.isEmpty else { return }
        didInitialScroll = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
            proxy.scrollTo("bottom", anchor: .bottom)
        }
    }

    // MARK: Bottom bar

    @ViewBuilder
    private var bottomBar: some View {
        if !vm.assets.isEmpty && !vm.isLoading {
            if selecting {
                Button {
                    vm.mark(ids: selection)
                    selection = []
                    selecting = false
                    showReview = true
                } label: {
                    Image(systemName: "trash")
                        .font(.system(size: 20))
                        .foregroundColor(selection.isEmpty ? .secondary : .red)
                        .padding(.horizontal, 28)
                        .padding(.vertical, 12)
                        .background(.ultraThinMaterial, in: Capsule())
                }
                .disabled(selection.isEmpty)
                .shadow(color: .black.opacity(0.2), radius: 10, y: 3)
            } else {
                HStack(spacing: 0) {
                    Button {
                        vm.startAtFirstUnreviewed()
                        showDeck = true
                    } label: {
                        Text(vm.reviewedCount == 0 ? "Swipe" : "Continue")
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundColor(.primary)
                            .padding(.horizontal, 24)
                            .padding(.vertical, 13)
                    }

                    if !vm.marked.isEmpty {
                        Divider().frame(height: 20)
                        Button { showReview = true } label: {
                            HStack(spacing: 5) {
                                Image(systemName: "trash")
                                Text("\(vm.marked.count)")
                            }
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundColor(.red)
                            .padding(.horizontal, 20)
                            .padding(.vertical, 13)
                        }
                    }
                }
                .background(.ultraThinMaterial, in: Capsule())
                .shadow(color: .black.opacity(0.2), radius: 10, y: 3)
            }
        }
    }
}

struct ThumbCell: View {
    let asset: PHAsset
    var side: CGFloat = 100
    let isMarked: Bool
    var isSelected = false
    var selecting = false
    var compact = false

    var body: some View {
        let px = min(side * UIScreen.main.scale, 900)
        Color(.secondarySystemBackground)
            .aspectRatio(1, contentMode: .fit)
            .overlay(AssetImageView(asset: asset, targetSize: CGSize(width: px, height: px), fill: true))
            .clipped()
            .overlay(alignment: .bottomTrailing) {
                if asset.mediaType == .video && !selecting && !compact {
                    Text(Format.duration(asset.duration))
                        .font(.caption2.bold())
                        .foregroundColor(.white)
                        .shadow(color: .black.opacity(0.6), radius: 2)
                        .padding(5)
                }
            }
            .overlay {
                if isMarked { Color(.systemBackground).opacity(0.6) }
                if isSelected { Color(.systemBackground).opacity(0.25) }
            }
            .overlay(alignment: .topTrailing) {
                if isMarked && !selecting && !compact {
                    Image(systemName: "trash.circle.fill")
                        .symbolRenderingMode(.palette)
                        .foregroundStyle(.white, .red)
                        .font(.title3)
                        .padding(5)
                }
            }
            .overlay(alignment: .bottomTrailing) {
                if selecting {
                    Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                        .symbolRenderingMode(isSelected ? .palette : .monochrome)
                        .foregroundStyle(Color.white, Color.blue)
                        .font(compact ? .caption : .title3)
                        .shadow(color: .black.opacity(0.4), radius: 2)
                        .padding(compact ? 2 : 6)
                }
            }
            .contentShape(Rectangle())
    }
}
