package com.benny.wispsticker

import android.content.Intent
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.os.Build
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.io.FileOutputStream

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "wispsticker/whatsapp")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "filesDir" -> result.success(filesDir.absolutePath)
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
    }

    // WhatsApp exige figurinha em WebP 512x512 e icone do pacote em PNG 96x96.
    private fun convertPack(packId: String) {
        val dir = File(filesDir, "stickers/$packId")
        val pngs = dir.listFiles { f -> f.name.endsWith(".png") && f.name != "tray.png" } ?: return
        for (png in pngs) {
            val bmp = BitmapFactory.decodeFile(png.absolutePath) ?: continue
            val scaled = Bitmap.createScaledBitmap(bmp, 512, 512, true)
            val out = File(dir, png.nameWithoutExtension + ".webp")
            FileOutputStream(out).use { fos ->
                if (Build.VERSION.SDK_INT >= 30) {
                    scaled.compress(Bitmap.CompressFormat.WEBP_LOSSY, 80, fos)
                } else {
                    @Suppress("DEPRECATION")
                    scaled.compress(Bitmap.CompressFormat.WEBP, 80, fos)
                }
            }
        }
        val first = pngs.firstOrNull()
        if (first != null) {
            val bmp = BitmapFactory.decodeFile(first.absolutePath)
            if (bmp != null) {
                val tray = Bitmap.createScaledBitmap(bmp, 96, 96, true)
                FileOutputStream(File(dir, "tray.png")).use { fos ->
                    tray.compress(Bitmap.CompressFormat.PNG, 100, fos)
                }
            }
        }
    }
}
