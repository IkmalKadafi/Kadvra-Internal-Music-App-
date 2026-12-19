package com.kadvra.kadvra

import android.Manifest
import android.content.ContentValues
import android.content.pm.PackageManager
import android.media.MediaScannerConnection
import android.os.Build
import android.os.Environment
import android.provider.MediaStore
import androidx.core.app.ActivityCompat
import androidx.core.content.ContextCompat
import com.ryanheise.audioservice.AudioServiceActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.io.FileInputStream
import java.io.FileOutputStream
import java.util.concurrent.Executors

class MainActivity : AudioServiceActivity() {
    companion object {
        private const val MEDIA_STORE_CHANNEL = "com.kadvra.kadvra/media_store"
        private const val PERMISSION_REQUEST_CODE = 4401
    }

    private val ioExecutor = Executors.newSingleThreadExecutor()

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            MEDIA_STORE_CHANNEL,
        ).setMethodCallHandler { call, result ->
            when (call.method) {
                "saveToPublicMusic" -> {
                    val fileName = call.argument<String>("fileName")
                    val mimeType = call.argument<String>("mimeType") ?: "audio/mp4"
                    val filePath = call.argument<String>("filePath")
                    val bytes = call.argument<ByteArray>("bytes")
                    if (fileName.isNullOrBlank() || (filePath.isNullOrBlank() && bytes == null)) {
                        result.error("INVALID_ARGS", "fileName and filePath/bytes are required", null)
                        return@setMethodCallHandler
                    }
                    ioExecutor.execute {
                        try {
                            val savedLocation = saveAudioToMusicKadvra(
                                fileName = fileName,
                                mimeType = mimeType,
                                filePath = filePath,
                                bytes = bytes,
                            )
                            runOnUiThread { result.success(savedLocation) }
                        } catch (e: Exception) {
                            runOnUiThread { result.error("SAVE_FAILED", e.message, null) }
                        }
                    }
                }
                "requestAppPermissions" -> {
                    requestRuntimePermissions()
                    result.success(true)
                }
                else -> result.notImplemented()
            }
        }
    }

    override fun onDestroy() {
        ioExecutor.shutdown()
        super.onDestroy()
    }

    private fun requestRuntimePermissions() {
        val needed = mutableListOf<String>()
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            if (ContextCompat.checkSelfPermission(this, Manifest.permission.POST_NOTIFICATIONS)
                != PackageManager.PERMISSION_GRANTED
            ) {
                needed.add(Manifest.permission.POST_NOTIFICATIONS)
            }
        }
        if (Build.VERSION.SDK_INT <= Build.VERSION_CODES.P) {
            if (ContextCompat.checkSelfPermission(this, Manifest.permission.WRITE_EXTERNAL_STORAGE)
                != PackageManager.PERMISSION_GRANTED
            ) {
                needed.add(Manifest.permission.WRITE_EXTERNAL_STORAGE)
            }
        }
        if (needed.isNotEmpty()) {
            ActivityCompat.requestPermissions(this, needed.toTypedArray(), PERMISSION_REQUEST_CODE)
        }
    }

    private fun copyPayloadToStream(
        output: java.io.OutputStream,
        filePath: String?,
        bytes: ByteArray?,
    ) {
        if (!filePath.isNullOrBlank()) {
            FileInputStream(File(filePath)).use { input ->
                input.copyTo(output, bufferSize = 64 * 1024)
            }
        } else if (bytes != null) {
            output.write(bytes)
        }
        output.flush()
    }

    private fun saveAudioToMusicKadvra(
        fileName: String,
        mimeType: String,
        filePath: String?,
        bytes: ByteArray?,
    ): String {
        val safeName = fileName.replace(Regex("[^a-zA-Z0-9._\\- ]"), "_")

        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            val relativePath = "${Environment.DIRECTORY_MUSIC}/Kadvra"
            val values = ContentValues().apply {
                put(MediaStore.Audio.Media.DISPLAY_NAME, safeName)
                put(MediaStore.Audio.Media.MIME_TYPE, mimeType)
                put(MediaStore.Audio.Media.RELATIVE_PATH, relativePath)
                put(MediaStore.Audio.Media.IS_MUSIC, 1)
                put(MediaStore.Audio.Media.IS_PENDING, 1)
            }
            val resolver = applicationContext.contentResolver
            val uri = resolver.insert(MediaStore.Audio.Media.EXTERNAL_CONTENT_URI, values)
                ?: throw IllegalStateException("Failed to create MediaStore entry for $safeName")

            try {
                resolver.openOutputStream(uri)?.use { stream ->
                    copyPayloadToStream(stream, filePath, bytes)
                } ?: throw IllegalStateException("Failed to open output stream for $uri")

                val doneValues = ContentValues().apply {
                    put(MediaStore.Audio.Media.IS_PENDING, 0)
                }
                resolver.update(uri, doneValues, null, null)
                return uri.toString()
            } catch (e: Exception) {
                resolver.delete(uri, null, null)
                throw e
            }
        }

        @Suppress("DEPRECATION")
        val musicDir = Environment.getExternalStoragePublicDirectory(Environment.DIRECTORY_MUSIC)
        val kadvraDir = File(musicDir, "Kadvra")
        if (!kadvraDir.exists() && !kadvraDir.mkdirs()) {
            throw IllegalStateException("Could not create ${kadvraDir.absolutePath}")
        }
        val targetFile = File(kadvraDir, safeName)
        FileOutputStream(targetFile).use { fos ->
            copyPayloadToStream(fos, filePath, bytes)
        }
        MediaScannerConnection.scanFile(
            applicationContext,
            arrayOf(targetFile.absolutePath),
            arrayOf(mimeType),
            null,
        )
        return targetFile.absolutePath
    }
}
