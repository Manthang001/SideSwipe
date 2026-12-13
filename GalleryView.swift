import Photos
import SwiftUI

/// Library screen modelled on the iPhone Photos app: edge-to-edge grid with 1pt gaps,
/// oldest at the top and newest at the bottom, a Select mode, and a floating bottom pill.
struct GalleryView: View {
    @ObservedObject var vm: CleanerViewModel
    let title: String

    @State private var showDeck = false
    @State private var showReview = false
    @State private var didInitialScroll = false
    @State private var selecting = false
    @State private var selection: Set<String> = []

    private let columns = Array(repeating: GridItem(.flexible(), spacing: 1), count: 3)

    var body: some View {
        NavigationStack {
            content
                .navigationTitle(navTitle)
                .navigationBarTitleDisplayMode(selecting ? .inline : .large)
                .toolbar {
                    ToolbarItemGroup(placement: .navigationBarTrailing) {
                        if !selecting { menu }
                        Button(selecting ? "Cancel" : "Select") {
                            selecting.toggle()
                            selection = []
                        }
                        .fontWeight(selecting ? .semibold : .regular)
                        .disabled(vm.assets.isEmpty)
                    }
                }
                .safeAreaInset(edge: .bottom) { bottomBar }
                .fullScreenCover(isPresented: $showDeck) { SwipeDeckView(vm: vm) }
                .sheet(isPresented: $showReview) {
                    ReviewView(vm: vm) { showReview = false }
                }
        }
        .task {
            if !vm.hasLoaded { await vm.load() }
        }
    }

    private var navTitle: String {
        guard selecting else { return title }
        switch selection.count {
        case 0: return "Select Items"
        case 1: return "1 Item Selected"
        default: return "\(selection.count) Items Selected"
        }
    }

    // MARK: Grid

    @ViewBuilder
    private var content: some View {
        if vm.isLoading {
            ProgressView()
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if vm.assets.isEmpty {
            VStack(spacing: 8) {
                Image(systemName: "photo.on.rectangle")
                    .font(.system(size: 44))
                    .foregroundStyle(.secondary)
                Text("No Photos or Videos")
                    .font(.title3.bold())
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVGrid(columns: columns, spacing: 1) {
                        ForEach(Array(vm.assets.enumerated()), id: \.element.localIdentifier) { index, asset in
                            let id = asset.localIdentifier
                            ThumbCell(
                                asset: asset,
                                isMarked: vm.marked.contains(id),
                                isSelected: selection.contains(id),
                                selecting: selecting
                            )
                            .id(id)
                            .onTapGesture {
                                if selecting {
                                    if selection.contains(id) { selection.remove(id) } else { selection.insert(id) }
                                } else {
                                    vm.start(atGalleryIndex: index)
                                    showDeck = true
                                }
                            }
                        }
                    }
                }
                .onAppear { scrollToEnd(proxy) }
                .onChange(of: vm.assets.count) { _ in scrollToEnd(proxy) }
            }
        }
    }

    private func scrollToEnd(_ proxy: ScrollViewProxy) {
        guard !didInitialScroll, let last = vm.assets.last else { return }
        didInitialScroll = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
            proxy.scrollTo(last.localIdentifier, anchor: .bottom)
        }
    }

    private var menu: some View {
        Menu {
            Picker("Swipe order", selection: $vm.newestFirst) {
                Text("Newest First").tag(true)
                Text("Oldest First").tag(false)
            }
            Button {
                didInitialScroll = false
                Task { await vm.load() }
            } label: {
                Label("Refresh", systemImage: "arrow.clockwise")
            }
            Button(role: .destructive) { vm.resetDecisions() } label: {
                Label("Reset All Swipes", systemImage: "arrow.counterclockwise")
            }
        } label: {
            Image(systemName: "ellipsis.circle")
        }
    }

    // MARK: Bottom bar

    @ViewBuilder
    private var bottomBar: some View {
        if !vm.assets.isEmpty && !vm.isLoading {
            if selecting {
                // Same layout as the Photos toolbar in Select mode: trash on the right.
                HStack {
                    Spacer()
                    Button {
                        vm.mark(ids: selection)
                        selection = []
                        selecting = false
                        showReview = true
                    } label: {
                        Image(systemName: "trash")
                            .font(.system(size: 20))
                    }
                    .disabled(selection.isEmpty)
                }
                .padding(.horizontal, 20)
                .frame(height: 49)
                .background(.bar)
            } else {
                HStack(spacing: 0) {
                    Button {
                        vm.startAtFirstUnreviewed()
                        showDeck = true
                    } label: {
                        Text(vm.reviewedCount == 0 ? "Swipe" : "Continue")
                            .font(.subheadline.weight(.semibold))
                            .padding(.horizontal, 20)
                            .padding(.vertical, 11)
                    }

                    if !vm.marked.isEmpty {
                        Divider().frame(height: 18)
                        Button { showReview = true } label: {
                            HStack(spacing: 5) {
                                Image(systemName: "trash")
                                Text("\(vm.marked.count)")
                            }
                            .font(.subheadline.weight(.semibold))
                            .foregroundColor(.red)
                            .padding(.horizontal, 18)
                            .padding(.vertical, 11)
                        }
                    }
                }
                .background(.ultraThinMaterial, in: Capsule())
                .shadow(color: .black.opacity(0.18), radius: 10, y: 3)
                .padding(.bottom, 8)
            }
        }
    }
}

struct ThumbCell: View {
    let asset: PHAsset
    let isMarked: Bool
    var isSelected = false
    var selecting = false

    var body: some View {
        Color(.secondarySystemBackground)
            .aspectRatio(1, contentMode: .fit)
            .overlay(AssetImageView(asset: asset, targetSize: CGSize(width: 300, height: 300), fill: true))
            .clipped()
            .overlay(alignment: .bottomTrailing) {
                if asset.mediaType == .video && !selecting {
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
                if isMarked && !selecting {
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
                        .foregroundStyle(isSelected ? Color.white : Color.white, isSelected ? Color.blue : Color.white)
                        .font(.title3)
                        .shadow(color: .black.opacity(0.4), radius: 2)
                        .padding(6)
                }
            }
            .contentShape(Rectangle())
    }
}
