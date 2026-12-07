package com.tomo.reader;

import android.content.Context;
import android.database.Cursor;
import android.net.Uri;
import android.provider.DocumentsContract;

import java.io.File;
import java.io.FileOutputStream;
import java.io.InputStream;
import java.io.OutputStream;
import java.util.ArrayList;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Locale;
import java.util.Map;

/** Recorre un árbol SAF y copia documentos concretos bajo demanda. */
public final class FolderInspector {
    private static final int MAX_ENTRIES = 20000;
    private static final int MAX_DEPTH = 32;

    private FolderInspector() {}

    public static Map<String, Object> list(Context context, String uriString) throws Exception {
        final Uri tree = Uri.parse(uriString);
        final String rootId = DocumentsContract.getTreeDocumentId(tree);
        final Uri rootDocument = DocumentsContract.buildDocumentUriUsingTree(tree, rootId);
        String rootName = queryDisplayName(context, rootDocument);
        if (rootName.isEmpty()) {
            rootName = fallbackRootName(rootId);
        }

        final List<Map<String, Object>> entries = new ArrayList<>();
        walk(context, tree, rootId, "", rootName, entries, 0);

        final Map<String, Object> result = new LinkedHashMap<>();
        result.put("name", rootName);
        result.put("entries", entries);
        result.put("truncated", entries.size() >= MAX_ENTRIES);
        return result;
    }

    public static void copy(Context context, String uriString, File destination) throws Exception {
        final Uri uri = Uri.parse(uriString);
        final File parent = destination.getParentFile();
        if (parent != null && !parent.exists() && !parent.mkdirs()) {
            throw new IllegalStateException("No se pudo crear la carpeta temporal.");
        }
        try (InputStream input = context.getContentResolver().openInputStream(uri);
             OutputStream output = new FileOutputStream(destination)) {
            if (input == null) {
                throw new IllegalStateException("El proveedor no devolvió el archivo.");
            }
            final byte[] buffer = new byte[128 * 1024];
            int read;
            while ((read = input.read(buffer)) > 0) {
                output.write(buffer, 0, read);
            }
            output.flush();
        }
    }

    private static void walk(
            Context context,
            Uri tree,
            String parentId,
            String parentPath,
            String rootName,
            List<Map<String, Object>> entries,
            int depth) throws Exception {
        if (depth > MAX_DEPTH || entries.size() >= MAX_ENTRIES) return;

        final Uri children = DocumentsContract.buildChildDocumentsUriUsingTree(tree, parentId);
        final String[] projection = {
            DocumentsContract.Document.COLUMN_DOCUMENT_ID,
            DocumentsContract.Document.COLUMN_DISPLAY_NAME,
            DocumentsContract.Document.COLUMN_MIME_TYPE,
            DocumentsContract.Document.COLUMN_SIZE
        };
        final String[] fallbackProjection = {
            DocumentsContract.Document.COLUMN_DOCUMENT_ID,
            DocumentsContract.Document.COLUMN_DISPLAY_NAME,
            DocumentsContract.Document.COLUMN_MIME_TYPE
        };

        Cursor query;
        try {
            query = context.getContentResolver().query(
                    children, projection, null, null, null);
        } catch (IllegalArgumentException ignored) {
            query = context.getContentResolver().query(
                    children, fallbackProjection, null, null, null);
        }

        try (Cursor cursor = query) {
            if (cursor == null) return;
            final int sizeColumn = cursor.getColumnIndex(
                    DocumentsContract.Document.COLUMN_SIZE);
            while (cursor.moveToNext() && entries.size() < MAX_ENTRIES) {
                final String documentId = cursor.getString(0);
                final String name = cursor.getString(1) == null ? "" : cursor.getString(1);
                final String mime = cursor.getString(2);
                final long size = sizeColumn < 0 || cursor.isNull(sizeColumn)
                        ? 0L
                        : cursor.getLong(sizeColumn);
                if (name.isEmpty()) continue;

                if (DocumentsContract.Document.MIME_TYPE_DIR.equals(mime)) {
                    walk(
                            context,
                            tree,
                            documentId,
                            parentPath + name + "/",
                            rootName,
                            entries,
                            depth + 1);
                    continue;
                }

                if (!isSupportedName(name)) continue;

                final String relativePath = parentPath + name;
                final String series = parentPath.isEmpty()
                        ? rootName
                        : lastFolder(parentPath);
                final Map<String, Object> entry = new LinkedHashMap<>();
                entry.put("name", name);
                entry.put(
                        "uri",
                        DocumentsContract.buildDocumentUriUsingTree(tree, documentId).toString());
                entry.put("relativePath", relativePath);
                entry.put("size", size);
                entry.put("series", series);
                entries.add(entry);
            }
        }
    }

    private static String queryDisplayName(Context context, Uri documentUri) {
        final String[] projection = {DocumentsContract.Document.COLUMN_DISPLAY_NAME};
        try (Cursor cursor = context.getContentResolver().query(
                documentUri, projection, null, null, null)) {
            if (cursor != null && cursor.moveToFirst() && !cursor.isNull(0)) {
                final String value = cursor.getString(0);
                return value == null ? "" : value.trim();
            }
        } catch (Throwable ignored) {
        }
        return "";
    }

    private static String fallbackRootName(String rootId) {
        final int colon = rootId.indexOf(':');
        if (colon >= 0 && colon + 1 < rootId.length()) {
            return rootId.substring(colon + 1);
        }
        return rootId.isEmpty() ? "Carpeta" : rootId;
    }

    private static String lastFolder(String path) {
        String value = path;
        while (value.endsWith("/")) {
            value = value.substring(0, value.length() - 1);
        }
        final int slash = value.lastIndexOf('/');
        return slash >= 0 ? value.substring(slash + 1) : value;
    }

    private static boolean isSupportedName(String name) {
        final String lower = name.toLowerCase(Locale.ROOT);
        return lower.endsWith(".cbz")
                || lower.endsWith(".cbr")
                || lower.endsWith(".pdf")
                || lower.endsWith(".epub")
                || lower.endsWith(".docx");
    }
}
