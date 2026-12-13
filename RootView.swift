import Photos
import SwiftUI

@MainActor
final class PhotoAuth: ObservableObject {
    @Published var status = PHPhotoLibrary.authorizationStatus(for: .readWrite)

    var isAuthorized: Bool { status == .authorized || status == .limited }

    func request() {
        PHPhotoLibrary.requestAuthorization(for: .readWrite) { s in
            DispatchQueue.main.async { self.status = s }
        }
    }
}

struct RootView: View {
    @StateObject private var auth = PhotoAuth()
    @StateObject private var library = CleanerViewModel()

    var body: some View {
        Group {
            if auth.isAuthorized {
                GalleryView(vm: library, title: "Library")
            } else {
                PermissionView(auth: auth)
            }
        }
        .onAppear {
            if auth.status == .notDetermined { auth.request() }
        }
    }
}

struct PermissionView: View {
    @ObservedObject var auth: PhotoAuth

    var body: some View {
        VStack(spacing: 18) {
            Image(systemName: "photo.stack")
                .font(.system(size: 64))
                .foregroundStyle(.blue)
            Text("Access to Your Photos")
                .font(.title2.bold())
            Text("SideSwipe needs access to your photo library so you can swipe through photos and videos and delete the ones you don't want.")
                .multilineTextAlignment(.center)
                .foregroundStyle(.secondary)
            if auth.status == .notDetermined {
                Button("Allow Access") { auth.request() }
                    .buttonStyle(.borderedProminent)
            } else {
                Text("Access is turned off. Turn on Photos access (Full Access) in Settings.")
                    .multilineTextAlignment(.center)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                Button("Open Settings") {
                    if let url = URL(string: UIApplication.openSettingsURLString) {
                        UIApplication.shared.open(url)
                    }
                }
                .buttonStyle(.borderedProminent)
            }
        }
        .padding(32)
    }
}
