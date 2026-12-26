package com.benny.wispsticker

import android.app.Activity
import android.content.Intent
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.net.Uri
import android.provider.OpenableColumns
import android.os.Build
import android.webkit.MimeTypeMap
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.ByteArrayOutputStream
import java.io.File
import java.io.FileOutputStream

class MainActivity : FlutterActivity() {
    private var audioResult: MethodChannel.Result? = null
    private var channel: MethodChannel? = null
    private var pendingShared: Map<String, Any>? = null
    private var shareCounter = 0
    private var dartReady = false

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        channel = MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger, "wispsticker/whatsapp")
        channel?.setMethodCallHandler { call, result ->
                when (call.method) {
                    "filesDir" -> result.success(filesDir.absolutePath)
                    "sharedReady" -> {
                        dartReady = true
                        result.success(null)
                        flushPendingShared()
                    }
                    "getSharedMedia" -> {
                        dartReady = true
                        val pending = pendingShared
                        pendingShared = null
                        result.success(pending)
                    }
                    "pickAudio" -> {
                        audioResult = result
                        val intent = Intent(Intent.ACTION_OPEN_DOCUMENT)
                        intent.addCategory(Intent.CATEGORY_OPENABLE)
                        intent.type = "audio/*"
                        startActivityForResult(intent, 201)
                    }
                    "encodeWebp" -> {
                        // Um quadro PNG 512 vira WebP pelo proprio Android;
                        // o Flutter monta os quadros no WebP animado.
                        try {
                            val png = call.argument<ByteArray>("png")
                            val quality = call.argument<Int>("quality") ?: 60
                            val bmp = if (png == null) null else
                                BitmapFactory.decodeByteArray(png, 0, png.size)
                            if (bmp == null) {
                                result.success(null)
                            } else {
                                val baos = ByteArrayOutputStream()
                                if (Build.VERSION.SDK_INT >= 30) {
                                    bmp.compress(
                                        Bitmap.CompressFormat.WEBP_LOSSY,
                                        quality, baos)
                                } else {
                                    @Suppress("DEPRECATION")
                                    bmp.compress(
                                        Bitmap.CompressFormat.WEBP,
                                        quality, baos)
                                }
                                result.success(baos.toByteArray())
                            }
                        } catch (e: Exception) {
                            result.success(null)
                        }
                    }
                    "addPack" -> {
                        try {
                            val packId = call.argument<String>("packId") ?: ""
                            val packName = call.argument<String>("packName") ?: "WispSticker"
                            convertPack(packId)
                            val intent = Intent()
                            intent.action = "com.whatsapp.intent.action.ENABLE_STICKER_PACK"
                            intent.putExtra("sticker_pack_id", packId)
                            intent.putExtra("sticker_pack_authority", StickerContentProvider.AUTHORITY)
                            intent.putExtra("sticker_pack_name", packName)
                            startActivityForResult(intent, 200)
                            result.success(true)
                        } catch (e: Exception) {
                            result.error("WHATSAPP", e.message ?: "Nao deu pra abrir o WhatsApp.", null)
                        }
                    }
                    else -> result.notImplemented()
                }
            }
        handleShareIntent(intent)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        handleShareIntent(intent)
    }

    // Compartilhar do WhatsApp/outro app: segurar nas figurinhas,
    // compartilhar e escolher o WispSticker. Copia as midias (ate 15)
    // pra pasta do app e entrega pro Flutter abrir a criacao do pacote.
    private fun handleShareIntent(intent: Intent?) {
        if (intent == null) return
        val uris = mutableListOf<Uri>()
        when (intent.action) {
            Intent.ACTION_SEND -> {
                @Suppress("DEPRECATION")
                (intent.getParcelableExtra<Uri>(Intent.EXTRA_STREAM))
                    ?.let { uris.add(it) }
            }
            Intent.ACTION_SEND_MULTIPLE -> {
                @Suppress("DEPRECATION")
                intent.getParcelableArrayListExtra<Uri>(Intent.EXTRA_STREAM)
                    ?.let { uris.addAll(it) }
            }
            else -> return
        }
        if (uris.isEmpty()) {
            val clip = intent.clipData
            if (clip != null) {
                for (i in 0 until clip.itemCount) {
                    clip.getItemAt(i).uri?.let { uris.add(it) }
                }
            }
        }
        if (uris.isEmpty()) return
        val total = uris.size
        val chosen = uris.take(15)
        val id = System.currentTimeMillis() * 1000 + (++shareCounter)
        Thread {
            val paths = mutableListOf<String>()
            val dir = File(cacheDir, "shared-media")
            dir.mkdirs()
            chosen.forEachIndexed { index, uri ->
                try {
                    val type = contentResolver.getType(uri) ?: ""
                    if (type.isNotEmpty() &&
                        !type.startsWith("image/") &&
                        !type.startsWith("video/")) {
                        return@forEachIndexed
                    }
                    var ext = MimeTypeMap.getSingleton()
                        .getExtensionFromMimeType(type)
                    if (ext.isNullOrEmpty()) {
                        ext = uri.lastPathSegment
                            ?.substringAfterLast('.', "")
                            ?.lowercase()
                    }
                    if (ext.isNullOrEmpty() || ext.length > 5) {
                        ext = if (type.startsWith("video/")) "mp4" else "webp"
                    }
                    val out = File(dir, "shared-$id-$index.$ext")
                    val input = contentResolver.openInputStream(uri)
                        ?: return@forEachIndexed
                    input.use { stream ->
                        FileOutputStream(out).use { fos -> stream.copyTo(fos) }
                    }
                    if (out.length() > 0) paths.add(out.absolutePath)
                } catch (_: Exception) {
                    // Midia ilegivel e pulada; o app avisa se nada vier.
                }
            }
            val payload = mapOf<String, Any>(
                "id" to id, "paths" to paths, "total" to total)
            runOnUiThread {
                pendingShared = payload
                flushPendingShared()
            }
        }.start()
    }

    // So entrega quando o Flutter ja registrou o ouvinte (sharedReady),
    // senao a abertura a frio pelo compartilhar perderia as midias.
    private fun flushPendingShared() {
        val payload = pendingShared ?: return
        val ch = channel ?: return
        if (!dartReady) return
        ch.invokeMethod("sharedMedia", payload,
            object : MethodChannel.Result {
                override fun success(result: Any?) {
                    if (pendingShared === payload) pendingShared = null
                }
                override fun error(
                    code: String, message: String?, details: Any?) {
                    // Fica pendente pro getSharedMedia.
                }
                override fun notImplemented() {
                    // Fica pendente pro getSharedMedia.
                }
            })
    }

    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode == 201) {
            val result = audioResult
            audioResult = null
            val uri: Uri? = if (resultCode == Activity.RESULT_OK) data?.data else null
            if (uri == null) {
                result?.success(null)
                return
            }
            try {
                // Mantem a extensao de verdade (.opus, .mp3...): o app
                // so aceita audio .opus pronto pra figurinha com som.
                var ext = ""
                try {
                    contentResolver.query(
                        uri, arrayOf(OpenableColumns.DISPLAY_NAME),
                        null, null, null)?.use { cursor ->
                        if (cursor.moveToFirst()) {
                            val name = cursor.getString(0) ?: ""
                            ext = name.substringAfterLast('.', "").lowercase()
                        }
                    }
                } catch (_: Exception) {
                }
                if (ext.isEmpty() || ext.length > 5) {
                    val type = contentResolver.getType(uri) ?: ""
                    ext = MimeTypeMap.getSingleton()
                        .getExtensionFromMimeType(type) ?: "bin"
                    if (type.startsWith("audio/ogg")) ext = "opus"
                }
                val out = File(
                    cacheDir, "audio-${System.currentTimeMillis()}.$ext")
                contentResolver.openInputStream(uri)?.use { input ->
                    FileOutputStream(out).use { fos -> input.copyTo(fos) }
                }
                result?.success(out.absolutePath)
            } catch (e: Exception) {
                result?.error("AUDIO", e.message ?: "Nao deu pra ler o audio.", null)
            }
        }
    }

    // WhatsApp: figurinha parada em WebP 512x512 ate 100KB, animada ja
    // vem em WebP animado do app, icone do pacote em PNG 96x96.
    private fun convertPack(packId: String) {
        val dir = File(filesDir, "stickers/$packId")
        val pngs = dir.listFiles { f -> f.name.endsWith(".png") && f.name != "tray.png" }
            ?.sortedBy { it.name } ?: emptyList()
        for (png in pngs) {
            val bmp = BitmapFactory.decodeFile(png.absolutePath) ?: continue
            val scaled = Bitmap.createScaledBitmap(bmp, 512, 512, true)
            val out = File(dir, png.nameWithoutExtension + ".webp")
            var quality = 90
            var bytes: ByteArray
            do {
                val baos = ByteArrayOutputStream()
                if (Build.VERSION.SDK_INT >= 30) {
                    scaled.compress(Bitmap.CompressFormat.WEBP_LOSSY, quality, baos)
                } else {
                    @Suppress("DEPRECATION")
                    scaled.compress(Bitmap.CompressFormat.WEBP, quality, baos)
                }
                bytes = baos.toByteArray()
                quality -= 15
            } while (bytes.size > 100 * 1024 && quality >= 10)
            out.writeBytes(bytes)
        }
        // Icone do pacote: primeira figurinha (parada ou quadro da animada)
        val firstFile = pngs.firstOrNull()
            ?: dir.listFiles { f -> f.name.endsWith(".webp") }?.sortedBy { it.name }?.firstOrNull()
        if (firstFile != null) {
            val bmp = BitmapFactory.decodeFile(firstFile.absolutePath)
            if (bmp != null) {
                val tray = Bitmap.createScaledBitmap(bmp, 96, 96, true)
                FileOutputStream(File(dir, "tray.png")).use { fos ->
                    tray.compress(Bitmap.CompressFormat.PNG, 100, fos)
                }
            }
        }
    }
}
