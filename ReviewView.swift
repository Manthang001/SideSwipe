import Photos
import SwiftUI

/// Shows everything swiped left and offers to delete it from the phone.
struct ReviewView: View {
    @ObservedObject var vm: CleanerViewModel
    let onClose: () -> Void

    @State private var confirm = false
    @State private var deleting = false
    @State private var deletedCount: Int?
    @State private var errorText: String?

    private let columns = Array(repeating: GridItem(.flexible(), spacing: 1), count: 4)

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Button("Done", action: onClose).fontWeight(.semibold)
                Spacer()
            }
            .padding(.horizontal)
            .padding(.vertical, 10)

            if let count = deletedCount, vm.marked.isEmpty {
                doneState(count: count)
            } else if vm.marked.isEmpty {
                emptyState
            } else {
                list
            }
        }
        .confirmationDialog(
            "Delete \(vm.marked.count) item\(vm.marked.count == 1 ? "" : "s")?",
            isPresented: $confirm,
            titleVisibility: .visible
        ) {
            Button("Delete \(vm.marked.count) Item\(vm.marked.count == 1 ? "" : "s")", role: .destructive) {
                Task { await runDelete() }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("They move to Recently Deleted on this iPhone. iOS will ask you to confirm once more.")
        }
    }

    private var list: some View {
        VStack(spacing: 0) {
            VStack(spacing: 4) {
                Text("\(vm.marked.count) marked for deletion")
                    .font(.title3.bold())
                Text("Tap a photo to take it off the list.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            .padding(.bottom, 10)

            ScrollView {
                LazyVGrid(columns: columns, spacing: 1) {
                    ForEach(vm.markedAssets(), id: \.localIdentifier) { asset in
                        ThumbCell(asset: asset, isMarked: false)
                            .onTapGesture { vm.unmark(asset.localIdentifier) }
                    }
                }
            }

            VStack(spacing: 8) {
                if let errorText = errorText {
                    Text(errorText).font(.footnote).foregroundStyle(.red)
                }
                Button {
                    confirm = true
                } label: {
                    Group {
                        if deleting {
                            ProgressView().tint(.white)
                        } else {
                            Label("Delete from Storage", systemImage: "trash")
                        }
                    }
                    .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .tint(.red)
                .controlSize(.large)
                .disabled(deleting)
            }
            .padding()
            .background(.ultraThinMaterial)
        }
    }

    private var emptyState: some View {
        VStack(spacing: 10) {
            Spacer()
            Image(systemName: "checkmark.circle")
                .font(.system(size: 54))
                .foregroundStyle(.green)
            Text("Nothing marked for deletion").font(.title3.bold())
            Text("Swipe left on a photo to add it here.")
                .font(.footnote)
                .foregroundStyle(.secondary)
            Spacer()
        }
    }

    private func doneState(count: Int) -> some View {
        VStack(spacing: 12) {
            Spacer()
            Image(systemName: "checkmark.circle.fill")
                .font(.system(size: 60))
                .foregroundStyle(.green)
            Text("\(count) item\(count == 1 ? "" : "s") deleted").font(.title3.bold())
            Text("They are now in Recently Deleted and are removed for good after 30 days. To free the space right away, open Photos, go to Albums, then Recently Deleted, and tap Select, Delete All.")
                .font(.footnote)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 32)
            Button("Open Photos") {
                if let url = URL(string: "photos-redirect://") {
                    UIApplication.shared.open(url)
                }
            }
            .buttonStyle(.bordered)
            Spacer()
        }
    }

    private func runDelete() async {
        deleting = true
        errorText = nil
        defer { deleting = false }
        do {
            let n = try await vm.deleteMarked()
            deletedCount = n
        } catch {
            if let e = error as? PHPhotosError, e.code == .userCancelled {
                return
            }
            errorText = error.localizedDescription
        }
    }
}
