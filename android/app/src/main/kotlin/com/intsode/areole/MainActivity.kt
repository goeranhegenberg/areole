package com.intsode.areole

import android.content.ContentResolver
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.provider.DocumentsContract
import android.provider.OpenableColumns
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.util.concurrent.Executors

/**
 * Datei-Anbindung für Android über das Storage Access Framework (SAF).
 *
 * Kanal `areole/android_files` (Gegenstück: lib/features/mobile/android_files.dart):
 * - `pickOpen` / `pickSave`: System-Dateidialog (ACTION_OPEN_DOCUMENT / ACTION_CREATE_DOCUMENT),
 *   die Berechtigung wird dauerhaft übernommen (zurückspeichern in dieselbe URI, „Zuletzt geöffnet").
 * - `read` / `write` / `describe`: Inhalt und Metadaten einer content://-URI.
 * - `takeIncoming`: per „Öffnen mit" (ACTION_VIEW) oder Teilen (ACTION_SEND) übergebene Dateien.
 * - `releaseExcept`: dauerhafte Berechtigungen aufräumen, die nicht mehr gebraucht werden.
 *
 * Lock-Dateien (`~$<name>.~$lock`) gibt es hier nicht: SAF kann keine Geschwisterdateien anlegen.
 */
class MainActivity : FlutterActivity() {
    private var channel: MethodChannel? = null
    private val io = Executors.newSingleThreadExecutor()
    private val main = Handler(Looper.getMainLooper())

    private var pendingPick: MethodChannel.Result? = null
    private val incoming = mutableListOf<Map<String, Any?>>()

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        channel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL).also {
            it.setMethodCallHandler(::onCall)
        }
        collect(intent)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        if (collect(intent)) channel?.invokeMethod("incoming", null)
    }

    // ------------------------------------------------------------ Kanal

    private fun onCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "pickOpen" -> pickOpen(call.argument<String>("initialUri"), result)
            "pickSave" -> pickSave(call.argument<String>("name") ?: "Map.mmap", result)
            "read" -> background(result) { read(Uri.parse(call.argument<String>("uri"))) }
            "write" -> background(result) {
                write(Uri.parse(call.argument<String>("uri")), call.argument<ByteArray>("bytes")!!)
                null
            }
            "describe" -> background(result) { describe(Uri.parse(call.argument<String>("uri"))) }
            "takeIncoming" -> {
                val list = incoming.toList()
                incoming.clear()
                result.success(list)
            }
            "releaseExcept" -> background(result) {
                releaseExcept(call.argument<List<String>>("keep") ?: emptyList())
                null
            }
            else -> result.notImplemented()
        }
    }

    /** Führt [block] im Hintergrund aus und meldet das Ergebnis im UI-Thread. */
    private fun background(result: MethodChannel.Result, block: () -> Any?) {
        io.execute {
            try {
                val value = block()
                main.post { result.success(value) }
            } catch (e: SecurityException) {
                main.post { result.error("permission", e.message ?: "Kein Zugriff", null) }
            } catch (e: Exception) {
                main.post { result.error("io", e.message ?: e.toString(), null) }
            }
        }
    }

    // ------------------------------------------------------------ Dialoge

    private fun pickOpen(initialUri: String?, result: MethodChannel.Result) {
        if (!startPick(result)) return
        val i = Intent(Intent.ACTION_OPEN_DOCUMENT).apply {
            addCategory(Intent.CATEGORY_OPENABLE)
            // .mmap hat keinen registrierten MIME-Typ – Anbieter melden meist
            // application/octet-stream. Deshalb alle Dateien zeigen, Endung prüft Dart.
            type = "*/*"
            addFlags(
                Intent.FLAG_GRANT_READ_URI_PERMISSION or
                    Intent.FLAG_GRANT_WRITE_URI_PERMISSION or
                    Intent.FLAG_GRANT_PERSISTABLE_URI_PERMISSION,
            )
            if (initialUri != null && Build.VERSION.SDK_INT >= 26) {
                putExtra(DocumentsContract.EXTRA_INITIAL_URI, Uri.parse(initialUri))
            }
        }
        startActivityForResult(i, REQ_OPEN)
    }

    private fun pickSave(name: String, result: MethodChannel.Result) {
        if (!startPick(result)) return
        val i = Intent(Intent.ACTION_CREATE_DOCUMENT).apply {
            addCategory(Intent.CATEGORY_OPENABLE)
            // octet-stream: der Anbieter hängt keine eigene Endung an „x.mmap".
            type = "application/octet-stream"
            putExtra(Intent.EXTRA_TITLE, name)
            addFlags(
                Intent.FLAG_GRANT_READ_URI_PERMISSION or
                    Intent.FLAG_GRANT_WRITE_URI_PERMISSION or
                    Intent.FLAG_GRANT_PERSISTABLE_URI_PERMISSION,
            )
        }
        startActivityForResult(i, REQ_SAVE)
    }

    private fun startPick(result: MethodChannel.Result): Boolean {
        if (pendingPick != null) {
            result.error("busy", "Es ist bereits ein Dateidialog offen.", null)
            return false
        }
        pendingPick = result
        return true
    }

    @Deprecated("Activity-Result-API ist für FlutterActivity nicht verfügbar")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        if (requestCode != REQ_OPEN && requestCode != REQ_SAVE) {
            @Suppress("DEPRECATION")
            super.onActivityResult(requestCode, resultCode, data)
            return
        }
        val result = pendingPick ?: return
        pendingPick = null
        val uri = data?.data
        if (resultCode != RESULT_OK || uri == null) {
            result.success(null)
            return
        }
        persist(uri, data.flags)
        background(result) { describe(uri) }
    }

    // ------------------------------------------------------------ Eingang

    /** Merkt sich Dateien aus „Öffnen mit"/Teilen. Liefert true, wenn neue dabei sind. */
    private fun collect(intent: Intent?): Boolean {
        if (intent == null || intent.getBooleanExtra(HANDLED, false)) return false
        val uris = mutableListOf<Uri>()
        when (intent.action) {
            Intent.ACTION_VIEW -> intent.data?.let(uris::add)
            Intent.ACTION_SEND -> streamExtra(intent)?.let(uris::add)
            Intent.ACTION_SEND_MULTIPLE -> uris.addAll(streamListExtra(intent))
        }
        intent.putExtra(HANDLED, true)
        for (uri in uris) {
            persist(uri, intent.flags)
            incoming.add(
                try {
                    describe(uri)
                } catch (e: Exception) {
                    mapOf("uri" to uri.toString(), "error" to (e.message ?: e.toString()))
                },
            )
        }
        return uris.isNotEmpty()
    }

    private fun streamExtra(intent: Intent): Uri? =
        if (Build.VERSION.SDK_INT >= 33) {
            intent.getParcelableExtra(Intent.EXTRA_STREAM, Uri::class.java)
        } else {
            @Suppress("DEPRECATION")
            intent.getParcelableExtra(Intent.EXTRA_STREAM)
        }

    private fun streamListExtra(intent: Intent): List<Uri> =
        if (Build.VERSION.SDK_INT >= 33) {
            intent.getParcelableArrayListExtra(Intent.EXTRA_STREAM, Uri::class.java) ?: emptyList()
        } else {
            @Suppress("DEPRECATION")
            intent.getParcelableArrayListExtra<Uri>(Intent.EXTRA_STREAM) ?: emptyList()
        }

    // ------------------------------------------------------------ Berechtigungen

    /** Übernimmt die Berechtigung dauerhaft, falls der Absender das erlaubt. */
    private fun persist(uri: Uri, flags: Int) {
        if (uri.scheme != ContentResolver.SCHEME_CONTENT) return
        if ((flags and Intent.FLAG_GRANT_PERSISTABLE_URI_PERMISSION) == 0) return
        val mode = flags and (Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_GRANT_WRITE_URI_PERMISSION)
        try {
            contentResolver.takePersistableUriPermission(uri, mode)
        } catch (_: SecurityException) {
            // Nur vorübergehender Zugriff – reicht für diese Sitzung.
        }
    }

    private fun releaseExcept(keep: List<String>) {
        val keepSet = keep.toSet()
        for (p in contentResolver.persistedUriPermissions) {
            if (p.uri.toString() in keepSet) continue
            val mode = (if (p.isReadPermission) Intent.FLAG_GRANT_READ_URI_PERMISSION else 0) or
                (if (p.isWritePermission) Intent.FLAG_GRANT_WRITE_URI_PERMISSION else 0)
            try {
                contentResolver.releasePersistableUriPermission(p.uri, mode)
            } catch (_: SecurityException) {
            }
        }
    }

    private fun canWrite(uri: Uri, docFlags: Int?): Boolean {
        if (uri.scheme == ContentResolver.SCHEME_FILE) return uri.path?.let { File(it).canWrite() } ?: false
        val granted = checkUriPermission(
            uri,
            android.os.Process.myPid(),
            android.os.Process.myUid(),
            Intent.FLAG_GRANT_WRITE_URI_PERMISSION,
        ) == PackageManager.PERMISSION_GRANTED
        if (!granted) return false
        // Dokument-Anbieter melden, ob die Datei überschrieben werden darf.
        return docFlags == null || (docFlags and DocumentsContract.Document.FLAG_SUPPORTS_WRITE) != 0
    }

    // ------------------------------------------------------------ Inhalt

    private fun read(uri: Uri): ByteArray =
        contentResolver.openInputStream(uri)?.use { it.readBytes() }
            ?: throw IllegalStateException("Datei lässt sich nicht lesen: $uri")

    private fun write(uri: Uri, bytes: ByteArray) {
        // "wt" kürzt die Datei; manche Anbieter (z. B. Cloud) kennen nur "w".
        val out = try {
            contentResolver.openOutputStream(uri, "wt")
        } catch (_: IllegalArgumentException) {
            contentResolver.openOutputStream(uri, "w")
        } catch (_: UnsupportedOperationException) {
            contentResolver.openOutputStream(uri, "w")
        } ?: throw IllegalStateException("Datei lässt sich nicht schreiben: $uri")
        out.use {
            it.write(bytes)
            it.flush()
        }
    }

    private fun describe(uri: Uri): Map<String, Any?> {
        var name: String? = null
        var size: Long? = null
        var modified: Long? = null
        var docFlags: Int? = null
        if (uri.scheme == ContentResolver.SCHEME_FILE) {
            val f = File(uri.path ?: "")
            name = f.name
            size = f.length()
            modified = f.lastModified()
        } else {
            try {
                contentResolver.query(uri, null, null, null, null)?.use { c ->
                    if (c.moveToFirst()) {
                        fun col(n: String) = c.getColumnIndex(n).takeIf { it >= 0 }
                        col(OpenableColumns.DISPLAY_NAME)?.let { if (!c.isNull(it)) name = c.getString(it) }
                        col(OpenableColumns.SIZE)?.let { if (!c.isNull(it)) size = c.getLong(it) }
                        col(DocumentsContract.Document.COLUMN_LAST_MODIFIED)?.let {
                            if (!c.isNull(it)) modified = c.getLong(it)
                        }
                        col(DocumentsContract.Document.COLUMN_FLAGS)?.let {
                            if (!c.isNull(it)) docFlags = c.getInt(it)
                        }
                    }
                }
            } catch (_: Exception) {
                // Manche Anbieter erlauben keine Abfrage – Name bleibt unbekannt.
            }
        }
        return mapOf(
            "uri" to uri.toString(),
            "name" to name,
            "size" to size,
            "modified" to modified,
            "writable" to canWrite(uri, docFlags),
            "document" to (uri.scheme == ContentResolver.SCHEME_CONTENT && DocumentsContract.isDocumentUri(this, uri)),
        )
    }

    companion object {
        private const val CHANNEL = "areole/android_files"
        private const val REQ_OPEN = 4711
        private const val REQ_SAVE = 4712
        private const val HANDLED = "com.intsode.areole.HANDLED"
    }
}
