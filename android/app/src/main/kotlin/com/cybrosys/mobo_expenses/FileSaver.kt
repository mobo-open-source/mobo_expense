package com.cybrosys.mobo_expenses

import android.content.ActivityNotFoundException
import android.content.ContentValues
import android.content.Intent
import android.media.MediaScannerConnection
import android.net.Uri
import android.os.Build
import android.os.Environment
import android.provider.MediaStore
import androidx.core.content.FileProvider
import io.flutter.embedding.engine.plugins.FlutterPlugin
import io.flutter.embedding.engine.plugins.activity.ActivityAware
import io.flutter.embedding.engine.plugins.activity.ActivityPluginBinding
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.File

/**
 * Saves a generated document into the device's public Downloads folder and hands
 * it to a viewer app.
 *
 * Reports are exported by writing bytes and then firing ACTION_VIEW. Doing that
 * from Dart went through the app's private storage, which left the file
 * somewhere the user could never reach, and swallowed the "no viewer installed"
 * outcome — on a phone without a spreadsheet app the button simply did nothing.
 * Saving through MediaStore puts the file in Downloads where it survives
 * regardless of whether anything can open it, and the result below tells Dart
 * which of the two happened so the UI can say so.
 */
class FileSaver : FlutterPlugin, MethodChannel.MethodCallHandler, ActivityAware {

    private lateinit var channel: MethodChannel
    private var binding: FlutterPlugin.FlutterPluginBinding? = null
    private var activityBinding: ActivityPluginBinding? = null

    override fun onAttachedToEngine(flutterPluginBinding: FlutterPlugin.FlutterPluginBinding) {
        binding = flutterPluginBinding
        channel = MethodChannel(flutterPluginBinding.binaryMessenger, CHANNEL)
        channel.setMethodCallHandler(this)
    }

    override fun onDetachedFromEngine(flutterPluginBinding: FlutterPlugin.FlutterPluginBinding) {
        channel.setMethodCallHandler(null)
        binding = null
    }

    override fun onAttachedToActivity(b: ActivityPluginBinding) { activityBinding = b }
    override fun onReattachedToActivityForConfigChanges(b: ActivityPluginBinding) { activityBinding = b }
    override fun onDetachedFromActivity() { activityBinding = null }
    override fun onDetachedFromActivityForConfigChanges() { activityBinding = null }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        // Dart asks for this to decide whether a storage permission prompt is
        // warranted at all: from Android 10 the MediaStore path below needs
        // none, and asking there is denied outright.
        if (call.method == "androidSdkInt") {
            result.success(Build.VERSION.SDK_INT)
            return
        }

        if (call.method != "saveAndOpen") {
            result.notImplemented()
            return
        }

        val bytes = call.argument<ByteArray>("bytes")
        val fileName = call.argument<String>("fileName")
        val mimeType = call.argument<String>("mimeType") ?: "application/octet-stream"
        val context = binding?.applicationContext

        if (bytes == null || fileName == null || context == null) {
            result.error("bad_args", "bytes, fileName and a live context are required", null)
            return
        }

        try {
            val saved = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                saveViaMediaStore(bytes, fileName, mimeType)
            } else {
                saveViaLegacyPath(bytes, fileName)
            }
            result.success(
                mapOf(
                    "status" to if (open(saved.uri, mimeType)) "opened" else "saved",
                    "path" to saved.displayPath,
                )
            )
        } catch (e: Exception) {
            result.error("save_failed", e.message ?: e.toString(), null)
        }
    }

    private class Saved(val uri: Uri, val displayPath: String)

    /**
     * Android 10 and up: Downloads is only writable through MediaStore, and doing
     * so needs no runtime permission at all.
     */
    private fun saveViaMediaStore(bytes: ByteArray, fileName: String, mimeType: String): Saved {
        val context = binding!!.applicationContext
        val resolver = context.contentResolver
        val collection = MediaStore.Downloads.getContentUri(MediaStore.VOLUME_EXTERNAL_PRIMARY)

        val values = ContentValues().apply {
            put(MediaStore.Downloads.DISPLAY_NAME, fileName)
            put(MediaStore.Downloads.MIME_TYPE, mimeType)
            put(MediaStore.Downloads.RELATIVE_PATH, Environment.DIRECTORY_DOWNLOADS)
            // Keeps the entry hidden from other apps until the bytes are all
            // there, so a viewer can never be pointed at a half-written file.
            put(MediaStore.Downloads.IS_PENDING, 1)
        }

        val uri = resolver.insert(collection, values)
            ?: throw IllegalStateException("MediaStore refused to create $fileName in Downloads")

        try {
            resolver.openOutputStream(uri)?.use { it.write(bytes) }
                ?: throw IllegalStateException("Could not open $fileName for writing")
        } catch (e: Exception) {
            resolver.delete(uri, null, null)
            throw e
        }

        values.clear()
        values.put(MediaStore.Downloads.IS_PENDING, 0)
        resolver.update(uri, values, null, null)

        return Saved(uri, "Downloads/$fileName")
    }

    /**
     * Android 9 and below: a plain write into the public Downloads directory.
     * Dart asks for WRITE_EXTERNAL_STORAGE before calling on these versions.
     */
    private fun saveViaLegacyPath(bytes: ByteArray, fileName: String): Saved {
        val context = binding!!.applicationContext
        val dir = Environment.getExternalStoragePublicDirectory(Environment.DIRECTORY_DOWNLOADS)
        if (!dir.exists() && !dir.mkdirs()) {
            throw IllegalStateException("Could not create ${dir.absolutePath}")
        }

        val file = File(dir, fileName)
        file.writeBytes(bytes)

        // Without this the file exists but stays invisible to the Files app and
        // to anything else reading the media database.
        MediaScannerConnection.scanFile(context, arrayOf(file.absolutePath), null, null)

        val uri = FileProvider.getUriForFile(context, "${context.packageName}.fileprovider", file)
        return Saved(uri, "Downloads/$fileName")
    }

    /**
     * Returns true when a viewer actually took the file. A device with nothing
     * installed for this MIME type is a normal outcome, not an error — the file
     * is already saved by this point.
     */
    private fun open(uri: Uri, mimeType: String): Boolean {
        val activity = activityBinding?.activity ?: return false
        val intent = Intent(Intent.ACTION_VIEW).apply {
            setDataAndType(uri, mimeType)
            addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
        }
        return try {
            activity.startActivity(intent)
            true
        } catch (e: ActivityNotFoundException) {
            false
        }
    }

    companion object {
        const val CHANNEL = "com.cybrosys.mobo_expenses/file_saver"
    }
}
