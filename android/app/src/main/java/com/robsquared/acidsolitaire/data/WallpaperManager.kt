package com.robsquared.acidsolitaire.data

import android.Manifest
import android.content.ContentUris
import android.content.Context
import android.content.pm.PackageManager
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.ImageDecoder
import android.net.Uri
import android.os.Build
import android.provider.MediaStore
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.ui.graphics.ImageBitmap
import androidx.compose.ui.graphics.asImageBitmap
import androidx.core.content.ContextCompat
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import java.io.File

data class PhotoAlbum(val id: String, val title: String, val count: Int, val coverUri: Uri?)

private class AlbumAcc(val title: String, var count: Int, val cover: Long)

/** Supplies the game background: a built-in texture, one chosen photo, or a random photo from an album. */
class WallpaperManager(private val context: Context, private val settings: AppSettings) {

    /** The photo shown when the mode is PHOTO or ALBUM. */
    var photo by mutableStateOf<ImageBitmap?>(null)
        private set

    var isLoading by mutableStateOf(false)
        private set

    private var lastPhotoId: Long? = null
    private val file = File(context.filesDir, "wallpaper.jpg")
    private val maxSide = 2400

    init {
        if (file.exists()) {
            runCatching { BitmapFactory.decodeFile(file.path)?.asImageBitmap() }.getOrNull()?.let { photo = it }
        }
    }

    // ---------------------------------------------------------------- sources

    fun useBuiltin(id: String) {
        settings.builtinWallpaper = id
        settings.wallpaperMode = WallpaperMode.BUILTIN
    }

    suspend fun usePhoto(uri: Uri) {
        val bmp = decode(uri) ?: return
        store(bmp)
        settings.wallpaperMode = WallpaperMode.PHOTO
    }

    suspend fun useAlbum(album: PhotoAlbum) {
        settings.albumIdentifier = album.id
        settings.albumTitle = album.title
        settings.wallpaperMode = WallpaperMode.ALBUM
        lastPhotoId = null
        shuffleFromAlbum()
    }

    /** Called after every win. */
    suspend fun randomizeForWin() {
        if (settings.randomWallpaperOnWin) shuffle()
    }

    suspend fun shuffle() {
        when (settings.wallpaperMode) {
            WallpaperMode.ALBUM -> shuffleFromAlbum()
            WallpaperMode.BUILTIN -> BuiltinWallpaper.all
                .filter { it.id != settings.builtinWallpaper }
                .randomOrNull()?.let { settings.builtinWallpaper = it.id }
            WallpaperMode.PHOTO -> Unit
        }
    }

    // ---------------------------------------------------------------- photo library

    fun readPermissions(): Array<String> = when {
        Build.VERSION.SDK_INT >= 34 -> arrayOf(Manifest.permission.READ_MEDIA_IMAGES, Manifest.permission.READ_MEDIA_VISUAL_USER_SELECTED)
        Build.VERSION.SDK_INT >= 33 -> arrayOf(Manifest.permission.READ_MEDIA_IMAGES)
        else -> arrayOf(Manifest.permission.READ_EXTERNAL_STORAGE)
    }

    fun hasPhotoAccess(): Boolean = readPermissions().any {
        ContextCompat.checkSelfPermission(context, it) == PackageManager.PERMISSION_GRANTED
    }

    /** Albums ("buckets") that hold photos, largest first. */
    suspend fun loadAlbums(): List<PhotoAlbum> = withContext(Dispatchers.IO) {
        val acc = LinkedHashMap<String, AlbumAcc>()
        val projection = arrayOf(
            MediaStore.Images.Media._ID,
            MediaStore.Images.Media.BUCKET_ID,
            MediaStore.Images.Media.BUCKET_DISPLAY_NAME,
        )
        context.contentResolver.query(
            MediaStore.Images.Media.EXTERNAL_CONTENT_URI, projection, null, null,
            "${MediaStore.Images.Media.DATE_ADDED} DESC"
        )?.use { c ->
            val idCol = c.getColumnIndexOrThrow(MediaStore.Images.Media._ID)
            val bucketCol = c.getColumnIndexOrThrow(MediaStore.Images.Media.BUCKET_ID)
            val nameCol = c.getColumnIndexOrThrow(MediaStore.Images.Media.BUCKET_DISPLAY_NAME)
            while (c.moveToNext()) {
                val bucket = c.getString(bucketCol) ?: continue
                val a = acc.getOrPut(bucket) { AlbumAcc(c.getString(nameCol) ?: "Album", 0, c.getLong(idCol)) }
                a.count++
            }
        }
        acc.map { (id, a) ->
            PhotoAlbum(id, a.title, a.count, ContentUris.withAppendedId(MediaStore.Images.Media.EXTERNAL_CONTENT_URI, a.cover))
        }.sortedByDescending { it.count }
    }

    suspend fun thumbnail(album: PhotoAlbum): ImageBitmap? = withContext(Dispatchers.IO) {
        val uri = album.coverUri ?: return@withContext null
        runCatching {
            context.contentResolver.loadThumbnail(uri, android.util.Size(168, 168), null).asImageBitmap()
        }.getOrNull()
    }

    private suspend fun shuffleFromAlbum() {
        if (settings.albumIdentifier.isEmpty() || !hasPhotoAccess()) return
        isLoading = true
        try {
            val ids = withContext(Dispatchers.IO) {
                val out = mutableListOf<Long>()
                context.contentResolver.query(
                    MediaStore.Images.Media.EXTERNAL_CONTENT_URI,
                    arrayOf(MediaStore.Images.Media._ID),
                    "${MediaStore.Images.Media.BUCKET_ID} = ?",
                    arrayOf(settings.albumIdentifier), null
                )?.use { c ->
                    val col = c.getColumnIndexOrThrow(MediaStore.Images.Media._ID)
                    while (c.moveToNext()) out.add(c.getLong(col))
                }
                out
            }
            if (ids.isEmpty()) return
            val choices = if (ids.size > 1) ids.filter { it != lastPhotoId } else ids
            val pick = choices.random()
            lastPhotoId = pick
            val uri = ContentUris.withAppendedId(MediaStore.Images.Media.EXTERNAL_CONTENT_URI, pick)
            decode(uri)?.let { store(it) }
        } finally {
            isLoading = false
        }
    }

    /** Decodes with EXIF rotation applied, scaled down to roughly screen size. */
    private suspend fun decode(uri: Uri): Bitmap? = withContext(Dispatchers.IO) {
        runCatching {
            val source = ImageDecoder.createSource(context.contentResolver, uri)
            ImageDecoder.decodeBitmap(source) { decoder, info, _ ->
                val w = info.size.width
                val h = info.size.height
                val scale = minOf(1f, maxSide.toFloat() / maxOf(w, h))
                decoder.setTargetSize((w * scale).toInt().coerceAtLeast(1), (h * scale).toInt().coerceAtLeast(1))
                decoder.allocator = ImageDecoder.ALLOCATOR_SOFTWARE
            }
        }.getOrNull()
    }

    private suspend fun store(bmp: Bitmap) {
        photo = bmp.asImageBitmap()
        withContext(Dispatchers.IO) {
            runCatching { file.outputStream().use { bmp.compress(Bitmap.CompressFormat.JPEG, 88, it) } }
        }
    }
}
