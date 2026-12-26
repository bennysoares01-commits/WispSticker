package com.benny.wispsticker;

import android.content.ContentProvider;
import android.content.ContentValues;
import android.content.UriMatcher;
import android.content.res.AssetFileDescriptor;
import android.database.Cursor;
import android.database.MatrixCursor;
import android.net.Uri;
import android.os.ParcelFileDescriptor;

import org.json.JSONArray;
import org.json.JSONObject;

import java.io.File;
import java.io.FileNotFoundException;
import java.nio.charset.StandardCharsets;
import java.nio.file.Files;

/**
 * Entrega os pacotes de figurinhas pro WhatsApp pela integracao
 * oficial de sticker packs. Le stickers/metadata.json dos arquivos
 * internos do app, escrito pelo Flutter ao adicionar um pacote.
 */
public class StickerContentProvider extends ContentProvider {
    public static final String AUTHORITY = "com.benny.wispsticker.stickercontentprovider";
    private static final int METADATA = 1;
    private static final int METADATA_ID = 2;
    private static final int STICKERS = 3;
    private static final int ASSET = 4;
    private final UriMatcher matcher = new UriMatcher(UriMatcher.NO_MATCH);

    @Override
    public boolean onCreate() {
        matcher.addURI(AUTHORITY, "metadata", METADATA);
        matcher.addURI(AUTHORITY, "metadata/*", METADATA_ID);
        matcher.addURI(AUTHORITY, "stickers/*", STICKERS);
        matcher.addURI(AUTHORITY, "stickers_asset/*/*", ASSET);
        return true;
    }

    private JSONObject metadata() {
        try {
            File f = new File(getContext().getFilesDir(), "stickers/metadata.json");
            String txt = new String(Files.readAllBytes(f.toPath()), StandardCharsets.UTF_8);
            return new JSONObject(txt);
        } catch (Exception e) {
            return new JSONObject();
        }
    }

    private JSONArray packs() {
        JSONArray a = metadata().optJSONArray("packs");
        return a == null ? new JSONArray() : a;
    }

    @Override
    public Cursor query(Uri uri, String[] projection, String selection, String[] args, String sort) {
        int code = matcher.match(uri);
        if (code == METADATA || code == METADATA_ID) {
            MatrixCursor c = new MatrixCursor(new String[]{
                    "sticker_pack_identifier", "sticker_pack_name", "sticker_pack_publisher",
                    "sticker_pack_icon", "android_play_store_link", "ios_app_download_link",
                    "sticker_pack_publisher_email", "sticker_pack_publisher_website",
                    "sticker_pack_privacy_policy_website", "sticker_pack_license_agreement_website",
                    "image_data_version", "whatsapp_will_not_cache_stickers", "animated_sticker_pack"});
            JSONArray packs = packs();
            String want = code == METADATA_ID ? uri.getLastPathSegment() : null;
            for (int i = 0; i < packs.length(); i++) {
                JSONObject p = packs.optJSONObject(i);
                if (p == null) continue;
                if (want != null && !want.equals(p.optString("id"))) continue;
                c.addRow(new Object[]{
                        p.optString("id"), p.optString("name"), p.optString("publisher", "Benny"),
                        p.optString("tray", "tray.png"), "", "", "", "", "", "",
                        p.optString("version", "1"), 0,
                        p.optBoolean("animated", false) ? 1 : 0});
            }
            return c;
        }
        if (code == STICKERS) {
            MatrixCursor c = new MatrixCursor(new String[]{
                    "sticker_file_name", "sticker_emoji", "sticker_sound_file_name"});
            String id = uri.getPathSegments().get(1);
            JSONArray packs = packs();
            for (int i = 0; i < packs.length(); i++) {
                JSONObject p = packs.optJSONObject(i);
                if (p == null || !id.equals(p.optString("id"))) continue;
                JSONArray files = p.optJSONArray("stickers");
                JSONArray sounds = p.optJSONArray("sounds");
                if (files != null) {
                    for (int j = 0; j < files.length(); j++) {
                        String sound = sounds == null ? "" : sounds.optString(j, "");
                        c.addRow(new Object[]{files.optString(j), "",
                                sound == null || sound.isEmpty() ? null : sound});
                    }
                }
            }
            return c;
        }
        return null;
    }

    @Override
    public String getType(Uri uri) {
        int code = matcher.match(uri);
        if (code == METADATA) return "vnd.android.cursor.dir/vnd.com.whatsapp.sticker.metadata";
        if (code == METADATA_ID) return "vnd.android.cursor.item/vnd.com.whatsapp.sticker.metadata";
        if (code == STICKERS) return "vnd.android.cursor.dir/vnd.com.whatsapp.sticker.stickers";
        if (code == ASSET) {
            String name = uri.getLastPathSegment();
            if (name != null && name.endsWith(".png")) return "image/png";
            if (name != null && name.endsWith(".opus")) return "audio/ogg";
            if (name != null && name.endsWith(".m4a")) return "audio/mp4";
            return "image/webp";
        }
        return null;
    }

    @Override
    public AssetFileDescriptor openAssetFile(Uri uri, String mode) throws FileNotFoundException {
        if (matcher.match(uri) != ASSET) throw new FileNotFoundException("uri invalida");
        String packId = uri.getPathSegments().get(1);
        String file = uri.getPathSegments().get(2);
        if (packId.contains("..") || file.contains("..") || file.contains("/")) {
            throw new FileNotFoundException("caminho invalido");
        }
        File f = new File(getContext().getFilesDir(), "stickers/" + packId + "/" + file);
        if (!f.exists()) throw new FileNotFoundException(file);
        ParcelFileDescriptor pfd =
                ParcelFileDescriptor.open(f, ParcelFileDescriptor.MODE_READ_ONLY);
        return new AssetFileDescriptor(pfd, 0, f.length());
    }

    @Override public Uri insert(Uri uri, ContentValues values) { return null; }
    @Override public int delete(Uri uri, String s, String[] a) { return 0; }
    @Override public int update(Uri uri, ContentValues v, String s, String[] a) { return 0; }
}
