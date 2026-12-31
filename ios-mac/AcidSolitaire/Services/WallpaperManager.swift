import Photos
import UIKit
import UniformTypeIdentifiers

struct PhotoAlbum: Identifiable {
    let id: String          // PHAssetCollection.localIdentifier
    let title: String
    let count: Int
    let collection: PHAssetCollection
}

/// Supplies the game background: a built-in texture, one chosen photo, or a random photo from an album.
@MainActor
final class WallpaperManager: ObservableObject {
    static let shared = WallpaperManager()

    /// The photo currently shown when the mode is .photo or .album.
    @Published private(set) var photoImage: UIImage?
    @Published private(set) var isLoading = false

    private let settings = AppSettings.shared
    private var lastAssetID: String?
    private var lastFileName: String?

    private nonisolated static var fileURL: URL {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("wallpaper.jpg")
    }

    private nonisolated static let targetSize = CGSize(width: 1290, height: 2796)

    private init() {
        // Read and decode the saved photo off the main thread so launch isn't held up by a large JPEG.
        Task.detached(priority: .userInitiated) { [weak self] in
            guard let data = try? Data(contentsOf: Self.fileURL),
                  let image = UIImage(data: data)?.preparingForDisplay() else { return }
            await MainActor.run {
                if self?.photoImage == nil { self?.photoImage = image }
            }
        }
    }

    // MARK: - Choosing a source

    func useBuiltin(_ id: String) {
        settings.builtinWallpaper = id
        settings.wallpaperMode = .builtin
    }

    func usePhoto(data: Data) async {
        let image = await Task.detached(priority: .userInitiated) { () -> UIImage? in
            guard let full = UIImage(data: data) else { return nil }
            return full.preparingThumbnail(of: Self.fitting(full.size)) ?? full
        }.value
        guard let image else { return }
        store(image)
        settings.wallpaperMode = .photo
    }

    func useAlbum(_ album: PhotoAlbum) async {
        settings.albumIdentifier = album.id
        settings.albumTitle = album.title
        settings.wallpaperMode = .album
        lastAssetID = nil
        _ = await shuffleFromAlbum()
    }

    /// Uses a folder of pictures (including sub-folders), as chosen in the folder picker. Returns how many
    /// pictures it holds; 0 leaves the current background alone.
    @discardableResult
    func useFolder(_ url: URL) async -> Int {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        let count = await Task.detached(priority: .userInitiated) { Self.pictures(in: url).count }.value
        guard count > 0 else { return 0 }
        #if targetEnvironment(macCatalyst)
        let options: URL.BookmarkCreationOptions = [.withSecurityScope]
        #else
        let options: URL.BookmarkCreationOptions = []
        #endif
        settings.folderBookmark = try? url.bookmarkData(options: options, includingResourceValuesForKeys: nil, relativeTo: nil)
        settings.folderPath = url.path
        settings.folderTitle = url.lastPathComponent
        settings.wallpaperMode = .folder
        lastFileName = nil
        _ = await shuffleFromFolder()
        return count
    }

    /// Called after every win.
    func randomizeForWin() async {
        guard settings.randomWallpaperOnWin else { return }
        await shuffle()
    }

    /// Picks a new random background from the current source.
    func shuffle() async {
        switch settings.wallpaperMode {
        case .album:
            _ = await shuffleFromAlbum()
        case .folder:
            _ = await shuffleFromFolder()
        case .builtin:
            let others = BuiltinWallpaper.all.filter { $0.id != settings.builtinWallpaper }
            if let pick = others.randomElement() { settings.builtinWallpaper = pick.id }
        case .photo:
            break
        }
    }

    // MARK: - Photo library

    static func requestAccess() async -> Bool {
        let status = await PHPhotoLibrary.requestAuthorization(for: .readWrite)
        return status == .authorized || status == .limited
    }

    nonisolated static func imageFetchOptions() -> PHFetchOptions {
        let o = PHFetchOptions()
        o.predicate = NSPredicate(format: "mediaType == %d", PHAssetMediaType.image.rawValue)
        return o
    }

    /// Smart albums (Recents, Favorites…) followed by the user's own albums.
    /// Counting every album's photos is slow on big libraries, so call this off the main thread.
    nonisolated static func loadAlbums() -> [PhotoAlbum] {
        var out: [PhotoAlbum] = []
        let smartTypes: [PHAssetCollectionSubtype] = [
            .smartAlbumUserLibrary, .smartAlbumFavorites, .smartAlbumRecentlyAdded,
            .smartAlbumScreenshots, .smartAlbumSelfPortraits, .smartAlbumPanoramas,
        ]
        for type in smartTypes {
            let r = PHAssetCollection.fetchAssetCollections(with: .smartAlbum, subtype: type, options: nil)
            r.enumerateObjects { c, _, _ in
                let n = PHAsset.fetchAssets(in: c, options: imageFetchOptions()).count
                if n > 0 { out.append(PhotoAlbum(id: c.localIdentifier, title: c.localizedTitle ?? "Album", count: n, collection: c)) }
            }
        }
        let user = PHAssetCollection.fetchAssetCollections(with: .album, subtype: .any, options: nil)
        user.enumerateObjects { c, _, _ in
            let n = PHAsset.fetchAssets(in: c, options: imageFetchOptions()).count
            if n > 0 { out.append(PhotoAlbum(id: c.localIdentifier, title: c.localizedTitle ?? "Album", count: n, collection: c)) }
        }
        return out
    }

    static func thumbnail(for album: PhotoAlbum, size: CGSize) async -> UIImage? {
        let assets = PHAsset.fetchAssets(in: album.collection, options: imageFetchOptions())
        guard let asset = assets.lastObject else { return nil }
        return await requestImage(asset, size: size)
    }

    private func shuffleFromAlbum() async -> Bool {
        guard !settings.albumIdentifier.isEmpty, await Self.requestAccess() else { return false }
        let cols = PHAssetCollection.fetchAssetCollections(withLocalIdentifiers: [settings.albumIdentifier], options: nil)
        guard let album = cols.firstObject else { return false }
        let assets = PHAsset.fetchAssets(in: album, options: Self.imageFetchOptions())
        guard assets.count > 0 else { return false }

        var index = Int.random(in: 0..<assets.count)
        if assets.count > 1, assets.object(at: index).localIdentifier == lastAssetID {
            index = (index + 1) % assets.count
        }
        let asset = assets.object(at: index)
        lastAssetID = asset.localIdentifier

        isLoading = true
        defer { isLoading = false }
        guard let image = await Self.requestImage(asset, size: Self.targetSize) else { return false }
        store(image)
        return true
    }

    // MARK: - Folder of pictures

    private nonisolated static let pictureExtensions: Set<String> = ["jpg", "jpeg", "png", "heic", "heif", "gif", "bmp", "tif", "tiff", "webp"]

    /// Every picture in the folder and its sub-folders (hidden files skipped).
    private nonisolated static func pictures(in folder: URL) -> [URL] {
        guard let walker = FileManager.default.enumerator(at: folder, includingPropertiesForKeys: [.isRegularFileKey],
                                                          options: [.skipsHiddenFiles, .skipsPackageDescendants]) else { return [] }
        var out: [URL] = []
        for case let url as URL in walker where pictureExtensions.contains(url.pathExtension.lowercased()) {
            out.append(url)
            if out.count >= 20_000 { break }   // plenty to choose from, without walking a whole disk
        }
        return out
    }

    /// The saved folder, with the sandbox permission from its bookmark (renewed if macOS says it's stale).
    private func resolvedFolder() -> URL? {
        guard let data = settings.folderBookmark else { return nil }
        #if targetEnvironment(macCatalyst)
        let options: URL.BookmarkResolutionOptions = [.withSecurityScope]
        #else
        let options: URL.BookmarkResolutionOptions = []
        #endif
        var stale = false
        guard let url = try? URL(resolvingBookmarkData: data, options: options, relativeTo: nil, bookmarkDataIsStale: &stale) else { return nil }
        if stale {
            let scoped = url.startAccessingSecurityScopedResource()
            #if targetEnvironment(macCatalyst)
            let create: URL.BookmarkCreationOptions = [.withSecurityScope]
            #else
            let create: URL.BookmarkCreationOptions = []
            #endif
            if let fresh = try? url.bookmarkData(options: create, includingResourceValuesForKeys: nil, relativeTo: nil) {
                settings.folderBookmark = fresh
            }
            if scoped { url.stopAccessingSecurityScopedResource() }
        }
        return url
    }

    private func shuffleFromFolder() async -> Bool {
        guard let folder = resolvedFolder() else { return false }
        isLoading = true
        defer { isLoading = false }
        let avoid = lastFileName
        let picked = await Task.detached(priority: .userInitiated) { () -> (String, UIImage)? in
            let scoped = folder.startAccessingSecurityScopedResource()
            defer { if scoped { folder.stopAccessingSecurityScopedResource() } }
            var files = Self.pictures(in: folder)
            if files.count > 1, let avoid { files.removeAll { $0.path == avoid } }
            // A file that won't open (not really a picture, or still in the cloud) is skipped for another.
            for _ in 0..<5 {
                guard let url = files.randomElement() else { return nil }
                if let data = try? Data(contentsOf: url), let full = UIImage(data: data) {
                    let image = full.preparingThumbnail(of: Self.fitting(full.size)) ?? full
                    return (url.path, image)
                }
                files.removeAll { $0 == url }
            }
            return nil
        }.value
        guard let (path, image) = picked else { return false }
        lastFileName = path
        store(image)
        return true
    }

    private static func requestImage(_ asset: PHAsset, size: CGSize) async -> UIImage? {
        await withCheckedContinuation { (cont: CheckedContinuation<UIImage?, Never>) in
            let options = PHImageRequestOptions()
            options.deliveryMode = .highQualityFormat
            options.isNetworkAccessAllowed = true
            options.resizeMode = .fast
            var resumed = false
            PHImageManager.default().requestImage(for: asset, targetSize: size, contentMode: .aspectFill, options: options) { image, info in
                let degraded = (info?[PHImageResultIsDegradedKey] as? Bool) ?? false
                guard !resumed, !degraded || image == nil else { return }
                resumed = true
                cont.resume(returning: image)
            }
        }
    }

    private func store(_ image: UIImage) {
        photoImage = image
        // JPEG encoding and the disk write happen in the background.
        let url = Self.fileURL
        Task.detached(priority: .utility) {
            if let data = image.jpegData(compressionQuality: 0.88) {
                try? data.write(to: url, options: .atomic)
            }
        }
    }

    private nonisolated static func fitting(_ size: CGSize) -> CGSize {
        let scale = min(1, max(targetSize.width / size.width, targetSize.height / size.height))
        return CGSize(width: size.width * scale, height: size.height * scale)
    }
}
