import SwiftUI
import PhotosUI

struct BackgroundSettingsView: View {
    @EnvironmentObject private var settings: AppSettings
    @EnvironmentObject private var wallpaper: WallpaperManager

    @State private var photoItem: PhotosPickerItem?

    init() {}

    var body: some View {
        Form {
            Section {
                ZStack {
                    WallpaperBackground()
                        .frame(height: 180)
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                    if wallpaper.isLoading { ProgressView().tint(.white) }
                }
                .listRowInsets(EdgeInsets())
                .listRowBackground(Color.clear)
            }

            Section("Built-in") {
                ForEach(BuiltinWallpaper.all) { w in
                    Button {
                        wallpaper.useBuiltin(w.id)
                    } label: {
                        HStack {
                            Image(w.id)
                                .resizable()
                                .scaledToFill()
                                .frame(width: 44, height: 44)
                                .clipShape(RoundedRectangle(cornerRadius: 6))
                                .accessibilityHidden(true)
                            Text(w.title).foregroundStyle(.primary)
                            Spacer()
                            if settings.wallpaperMode == .builtin && settings.builtinWallpaper == w.id {
                                Image(systemName: "checkmark").foregroundStyle(.tint).accessibilityHidden(true)
                            }
                        }
                    }
                    .accessibilityAddTraits(settings.wallpaperMode == .builtin && settings.builtinWallpaper == w.id ? .isSelected : [])
                }
            }

            Section {
                PhotosPicker(selection: $photoItem, matching: .images) {
                    HStack {
                        Label("Choose a Photo…", systemImage: "photo")
                        Spacer()
                        if settings.wallpaperMode == .photo {
                            Image(systemName: "checkmark").foregroundStyle(.tint)
                        }
                    }
                }
                NavigationLink {
                    AlbumPickerView()
                } label: {
                    HStack {
                        Label("Choose an Album…", systemImage: "rectangle.stack")
                        Spacer()
                        if settings.wallpaperMode == .album {
                            Text(settings.albumTitle).foregroundStyle(.secondary)
                            Image(systemName: "checkmark").foregroundStyle(.tint)
                        }
                    }
                }
            } header: {
                Text("Your Photos")
            } footer: {
                Text("Pick a whole album and the background is chosen at random from its photos.")
            }

            Section {
                Toggle("New Random Background on Win", isOn: $settings.randomWallpaperOnWin)
                Button("Shuffle Now") {
                    Task { await wallpaper.shuffle() }
                }
                .disabled(settings.wallpaperMode == .photo)
            } footer: {
                Text(settings.wallpaperMode == .album
                     ? "Each time you win, a different photo from \"\(settings.albumTitle)\" becomes the background."
                     : "Each time you win, the background changes to a different one. Choose an album to shuffle through your own photos.")
            }
        }
        .navigationTitle("Background")
        .onChange(of: photoItem) { _, item in
            guard let item else { return }
            Task {
                if let data = try? await item.loadTransferable(type: Data.self) {
                    await wallpaper.usePhoto(data: data)
                }
                photoItem = nil
            }
        }
    }
}

struct AlbumPickerView: View {
    @EnvironmentObject private var settings: AppSettings
    @EnvironmentObject private var wallpaper: WallpaperManager
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL

    @State private var albums: [PhotoAlbum] = []
    @State private var denied = false
    @State private var loading = true

    init() {}

    var body: some View {
        Group {
            if denied {
                ContentUnavailableView {
                    Label("Photos Access Needed", systemImage: "photo.on.rectangle.angled")
                } description: {
                    Text("Allow access to your photos to use an album as the background.")
                } actions: {
                    Button("Open Settings") {
                        #if targetEnvironment(macCatalyst)
                        let link = "x-apple.systempreferences:com.apple.preference.security?Privacy_Photos"
                        #else
                        let link = UIApplication.openSettingsURLString
                        #endif
                        if let url = URL(string: link) { openURL(url) }
                    }
                }
            } else if loading {
                ProgressView()
            } else if albums.isEmpty {
                ContentUnavailableView("No Albums", systemImage: "rectangle.stack",
                                       description: Text("No albums with photos were found."))
            } else {
                List(albums) { album in
                    Button {
                        Task {
                            await wallpaper.useAlbum(album)
                            dismiss()
                        }
                    } label: {
                        HStack(spacing: 12) {
                            AlbumThumbnail(album: album)
                            VStack(alignment: .leading) {
                                Text(album.title).foregroundStyle(.primary)
                                Text("\(album.count) photos").font(.caption).foregroundStyle(.secondary)
                            }
                            Spacer()
                            if settings.wallpaperMode == .album && settings.albumIdentifier == album.id {
                                Image(systemName: "checkmark").foregroundStyle(.tint)
                            }
                        }
                    }
                }
            }
        }
        .navigationTitle("Choose Album")
        .task {
            if await WallpaperManager.requestAccess() {
                albums = await Task.detached(priority: .userInitiated) { WallpaperManager.loadAlbums() }.value
            } else {
                denied = true
            }
            loading = false
        }
    }
}

private struct AlbumThumbnail: View {
    let album: PhotoAlbum
    @State private var image: UIImage?

    init(album: PhotoAlbum) {
        self.album = album
    }

    var body: some View {
        ZStack {
            Color.gray.opacity(0.25)
            if let image {
                Image(uiImage: image).resizable().scaledToFill()
            }
        }
        .frame(width: 56, height: 56)
        .clipShape(RoundedRectangle(cornerRadius: 6))
        .task {
            image = await WallpaperManager.thumbnail(for: album, size: CGSize(width: 168, height: 168))
        }
    }
}
