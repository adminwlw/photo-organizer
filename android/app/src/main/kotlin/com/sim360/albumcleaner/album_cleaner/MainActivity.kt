package com.sim360.albumcleaner.album_cleaner

import android.content.ContentResolver
import android.os.Build
import android.os.Bundle
import android.os.Environment
import android.provider.MediaStore
import android.view.KeyEvent
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private var volumeEvents: EventChannel.EventSink? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val messenger = flutterEngine.dartExecutor.binaryMessenger
        MethodChannel(
            messenger, "com.sim360.albumcleaner/photo_review",
            io.flutter.plugin.common.StandardMethodCodec.INSTANCE,
            messenger.makeBackgroundTaskQueue(),
        ).setMethodCallHandler { call, result ->
            val id = (call.arguments as? String)?.toLongOrNull()
            when {
                call.method != "lookup" -> result.notImplemented()
                id == null -> result.success("unknown")
                else -> result.success(verifyPresence(id))
            }
        }
        EventChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "com.sim360.albumcleaner/hardware_volume",
        ).setStreamHandler(object : EventChannel.StreamHandler {
            override fun onListen(arguments: Any?, events: EventChannel.EventSink) {
                volumeEvents = events
            }

            override fun onCancel(arguments: Any?) {
                volumeEvents = null
            }
        })
    }

    // Avoid treating an unavailable volume or a failed cursor as an empty result.
    private fun verifyPresence(id: Long): String {
        return try {
            if (Environment.getExternalStorageState() !in setOf(
                    Environment.MEDIA_MOUNTED, Environment.MEDIA_MOUNTED_READ_ONLY
                )
            ) return "unknown"
            val uri = MediaStore.Files.getContentUri("external")
            val columns = mutableListOf(MediaStore.MediaColumns._ID)
            val args = Bundle().apply {
                putString(ContentResolver.QUERY_ARG_SQL_SELECTION, "_id = ?")
                putStringArray(ContentResolver.QUERY_ARG_SQL_SELECTION_ARGS, arrayOf(id.toString()))
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
                    columns.add(MediaStore.MediaColumns.IS_TRASHED)
                    putInt(MediaStore.QUERY_ARG_MATCH_TRASHED, MediaStore.MATCH_INCLUDE)
                }
            }
            contentResolver.query(uri, columns.toTypedArray(), args, null)?.use { cursor ->
                when {
                    !cursor.moveToFirst() -> "absent"
                    cursor.columnCount > 1 && cursor.getInt(1) == 1 -> "trashed"
                    else -> "present"
                }
            } ?: "unknown"
        } catch (_: Exception) {
            "unknown"
        }
    }

    override fun dispatchKeyEvent(event: KeyEvent): Boolean {
        if (event.action == KeyEvent.ACTION_DOWN &&
            (event.keyCode == KeyEvent.KEYCODE_VOLUME_UP ||
                event.keyCode == KeyEvent.KEYCODE_VOLUME_DOWN ||
                event.keyCode == KeyEvent.KEYCODE_VOLUME_MUTE)
        ) {
            volumeEvents?.success(event.keyCode)
        }
        return super.dispatchKeyEvent(event)
    }
}
