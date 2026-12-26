package com.benny.wispsticker

import android.Manifest
import android.app.Activity
import android.content.pm.PackageManager
import android.content.Intent
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.net.Uri
import android.provider.MediaStore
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
    private var pendingRetryShare: Intent? = null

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
    //
    // Correcao v0.7.3 (a v0.7.1 nao resolveu no aparelho): figurinha
    // compartilhada do WhatsApp pode vir como caminho de arquivo
    // (file://) ou content:// SEM a permissao temporaria de leitura
    // (o grant do Android so cobre data/ClipData, e nem todo app
    // preenche os dois). Ai abrir pelo ContentResolver e negado.
    // Agora a copia e feita na hora, no ato do intent, tentando:
    // 1) ClipData, EXTRA_STREAM e data (todas as URIs, sem repetir);
    // 2) ContentResolver (openInputStream/Asset/FileDescriptor);
    // 3) arquivo direto pelo caminho (file://, caminho reconstruido
    //    do content:// e pastas de figurinhas do WhatsApp);
    // 4) galeria (MediaStore) pelo nome do arquivo.
    // Se ainda falhar e o app nao tiver permissao de fotos, pede a
    // permissao e tenta de novo sozinho ao voltar da tela do Android.
    // O diagnostico (tipo, esquema, erro) vai pro painel do dono.
    private fun handleShareIntent(intent: Intent?, isRetry: Boolean = false) {
        if (intent == null) return
        if (intent.action != Intent.ACTION_SEND &&
            intent.action != Intent.ACTION_SEND_MULTIPLE) return
        val uris = mutableListOf<Uri>()
        fun add(uri: Uri?) {
            if (uri != null && uris.none { it.toString() == uri.toString() }) {
                uris.add(uri)
            }
        }
        val clip = intent.clipData
        if (clip != null) {
            for (i in 0 until clip.itemCount) add(clip.getItemAt(i).uri)
        }
        try {
            if (Build.VERSION.SDK_INT >= 33) {
                add(intent.getParcelableExtra(Intent.EXTRA_STREAM, Uri::class.java))
                intent.getParcelableArrayListExtra(
                    Intent.EXTRA_STREAM, Uri::class.java)?.forEach { add(it) }
            } else {
                @Suppress("DEPRECATION")
                add(intent.getParcelableExtra<Uri>(Intent.EXTRA_STREAM))
                @Suppress("DEPRECATION")
                intent.getParcelableArrayListExtra<Uri>(Intent.EXTRA_STREAM)
                    ?.forEach { add(it) }
            }
        } catch (_: Exception) {
            try {
                when (val raw = intent.extras?.get(Intent.EXTRA_STREAM)) {
                    is Uri -> add(raw)
                    is Iterable<*> -> raw.forEach { if (it is Uri) add(it) }
                    is Array<*> -> raw.forEach { if (it is Uri) add(it) }
                    is String -> add(Uri.parse(raw))
                }
            } catch (_: Exception) {
            }
        }
        add(intent.data)
        if (uris.isEmpty()) return
        val total = uris.size
        val chosen = uris.take(15)
        val id = System.currentTimeMillis() * 1000 + (++shareCounter)
        val errors = mutableListOf<String>()
        val paths = mutableListOf<String>()
        var failed = 0
        val dir = File(cacheDir, "shared-media")
        dir.mkdirs()
        // Copia sincrona, no ato: figurinha e pequena e assim nenhuma
        // permissao temporaria expira no meio do caminho.
        chosen.forEachIndexed { index, uri ->
            try {
                val bytes = readSharedBytes(uri, errors)
                if (bytes == null || bytes.isEmpty()) {
                    failed++
                    return@forEachIndexed
                }
                val type = try {
                    contentResolver.getType(uri) ?: ""
                } catch (_: Exception) {
                    ""
                }
                val ext = sniffExtension(bytes, type, uri)
                if (ext == null) {
                    failed++
                    errors.add("formato nao reconhecido (${bytes.size} bytes)")
                    return@forEachIndexed
                }
                val out = File(dir, "shared-$id-$index.$ext")
                out.writeBytes(bytes)
                if (out.length() > 0) paths.add(out.absolutePath)
                else failed++
            } catch (e: Exception) {
                failed++
                errors.add("${e.javaClass.simpleName}: ${e.message ?: ""}")
            }
        }
        val grant = (intent.flags and
            Intent.FLAG_GRANT_READ_URI_PERMISSION) != 0
        val diag = buildString {
            append("acao=${intent.action?.substringAfterLast('.')} ")
            append("tipo=${intent.type ?: "?"} ")
            append("permissaoNoIntent=${if (grant) "sim" else "nao"} ")
            append("clip=${clip?.itemCount ?: 0} ")
            append("uris=" + uris.joinToString(",") {
                "${it.scheme}://${it.authority ?: ""}"
            })
            if (errors.isNotEmpty()) {
                append(" erros=" + errors.distinct().joinToString(" | ")
                    .take(300))
            }
        }
        // Falhou e falta permissao de fotos: pede e tenta de novo.
        if (failed > 0 && !isRetry && !hasMediaPermission()) {
            pendingRetryShare = intent
            try {
                requestPermissions(arrayOf(mediaPermission()), 202)
                return
            } catch (_: Exception) {
                pendingRetryShare = null
            }
        }
        pendingShared = mapOf<String, Any>(
            "id" to id, "paths" to paths, "total" to total,
            "failed" to failed, "diag" to diag)
        flushPendingShared()
    }

    private fun mediaPermission(): String =
        if (Build.VERSION.SDK_INT >= 33) Manifest.permission.READ_MEDIA_IMAGES
        else Manifest.permission.READ_EXTERNAL_STORAGE

    private fun hasMediaPermission(): Boolean =
        checkSelfPermission(mediaPermission()) ==
            PackageManager.PERMISSION_GRANTED

    override fun onRequestPermissionsResult(
        requestCode: Int, permissions: Array<out String>,
        grantResults: IntArray
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode == 202) {
            val retry = pendingRetryShare
            pendingRetryShare = null
            if (retry != null) handleShareIntent(retry, isRetry = true)
        }
    }

    // Le os bytes da midia compartilhada por todos os caminhos:
    // ContentResolver, arquivo direto e galeria pelo nome.
    private fun readSharedBytes(
        uri: Uri, errors: MutableList<String>
    ): ByteArray? {
        val maxBytes = 30 * 1024 * 1024
        fun readAll(input: java.io.InputStream?): ByteArray? {
            if (input == null) return null
            input.use { stream ->
                val baos = ByteArrayOutputStream()
                val buffer = ByteArray(64 * 1024)
                while (true) {
                    val read = stream.read(buffer)
                    if (read < 0) break
                    if (read == 0) continue
                    baos.write(buffer, 0, read)
                    if (baos.size() > maxBytes) return null
                }
                val bytes = baos.toByteArray()
                return if (bytes.isEmpty()) null else bytes
            }
        }
        fun note(e: Exception) {
            errors.add("${e.javaClass.simpleName}: ${e.message ?: ""}")
        }
        // 1) ContentResolver (cobre content:// com permissao).
        try {
            readAll(contentResolver.openInputStream(uri))?.let { return it }
        } catch (e: Exception) {
            note(e)
        }
        try {
            val afd = contentResolver.openAssetFileDescriptor(uri, "r")
            if (afd != null) {
                afd.use { readAll(it.createInputStream())?.let { b -> return b } }
            }
        } catch (e: Exception) {
            note(e)
        }
        try {
            val pfd = contentResolver.openFileDescriptor(uri, "r")
            if (pfd != null) {
                pfd.use {
                    readAll(java.io.FileInputStream(it.fileDescriptor))
                        ?.let { b -> return b }
                }
            }
        } catch (e: Exception) {
            note(e)
        }
        // 2) Arquivo direto: file://, caminho dentro do content:// e
        // pastas de figurinhas do WhatsApp pelo nome do arquivo.
        val candidates = mutableListOf<String>()
        if (uri.scheme == "file") uri.path?.let { candidates.add(it) }
        val segments = uri.pathSegments ?: emptyList()
        val extIdx = segments.indexOf("external_files")
        if (extIdx >= 0 && extIdx + 1 < segments.size) {
            candidates.add("/storage/emulated/0/" +
                segments.drop(extIdx + 1).joinToString("/"))
        }
        uri.path?.let {
            if (it.startsWith("/storage/")) candidates.add(it)
        }
        val fileName = displayName(uri) ?: uri.lastPathSegment
            ?.substringAfterLast('/')
        if (!fileName.isNullOrEmpty() && fileName.contains('.')) {
            for (base in listOf(
                "/storage/emulated/0/Android/media/com.whatsapp/" +
                    "WhatsApp/Media/WhatsApp Stickers",
                "/storage/emulated/0/Android/media/com.whatsapp.w4b/" +
                    "WhatsApp Business/Media/WhatsApp Stickers",
                "/storage/emulated/0/WhatsApp/Media/WhatsApp Stickers",
                "/storage/emulated/0/Android/media/com.whatsapp/" +
                    "WhatsApp/Media/WhatsApp Images",
                "/storage/emulated/0/Download",
                "/storage/emulated/0/Pictures"
            )) {
                candidates.add("$base/$fileName")
            }
        }
        for (path in candidates.distinct()) {
            try {
                val file = File(path)
                if (file.isFile && file.length() in 1..maxBytes) {
                    val bytes = file.readBytes()
                    if (bytes.isNotEmpty()) return bytes
                }
            } catch (e: Exception) {
                note(e)
            }
        }
        // 3) Galeria (MediaStore) pelo nome do arquivo.
        if (!fileName.isNullOrEmpty()) {
            try {
                val collection = MediaStore.Files.getContentUri("external")
                contentResolver.query(
                    collection, arrayOf(MediaStore.Files.FileColumns._ID),
                    "${MediaStore.Files.FileColumns.DISPLAY_NAME} = ?",
                    arrayOf(fileName), null)?.use { cursor ->
                    if (cursor.moveToFirst()) {
                        val mediaUri = Uri.withAppendedPath(
                            collection, cursor.getLong(0).toString())
                        readAll(contentResolver.openInputStream(mediaUri))
                            ?.let { return it }
                    }
                }
            } catch (e: Exception) {
                note(e)
            }
        }
        return null
    }

    private fun displayName(uri: Uri): String? {
        return try {
            contentResolver.query(
                uri, arrayOf(OpenableColumns.DISPLAY_NAME),
                null, null, null)?.use { cursor ->
                if (cursor.moveToFirst()) cursor.getString(0) else null
            }
        } catch (_: Exception) {
            null
        }
    }

    // Formato real pelo comeco do arquivo (figurinha do WhatsApp e WebP,
    // mesmo quando o tipo informado vem generico). Null = nao e midia.
    private fun sniffExtension(bytes: ByteArray, type: String, uri: Uri): String? {
        fun starts(vararg marks: Int): Boolean {
            if (bytes.size < marks.size) return false
            for (i in marks.indices) {
                if (bytes[i].toInt() and 0xFF != marks[i]) return false
            }
            return true
        }
        fun ascii(from: Int, text: String): Boolean {
            if (bytes.size < from + text.length) return false
            for (i in text.indices) {
                if (bytes[from + i].toInt().toChar() != text[i]) return false
            }
            return true
        }
        return when {
            ascii(0, "RIFF") && ascii(8, "WEBP") -> "webp"
            ascii(0, "GIF8") -> "gif"
            starts(0x89, 0x50, 0x4E, 0x47) -> "png"
            starts(0xFF, 0xD8, 0xFF) -> "jpg"
            ascii(4, "ftyp") -> "mp4"
            type.startsWith("image/") || type.startsWith("video/") -> {
                var ext = MimeTypeMap.getSingleton()
                    .getExtensionFromMimeType(type)
                if (ext.isNullOrEmpty() || ext.length > 5) {
                    ext = uri.lastPathSegment
                        ?.substringAfterLast('.', "")?.lowercase()
                }
                if (ext.isNullOrEmpty() || ext.length > 5) {
                    ext = if (type.startsWith("video/")) "mp4" else "webp"
                }
                ext
            }
            else -> null
        }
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
