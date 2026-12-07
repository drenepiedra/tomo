package com.tomo.reader;

import com.github.junrar.Archive;
import com.github.junrar.BrokenHeader;
import com.github.junrar.Junrar;
import com.github.junrar.RarFormat;
import com.github.junrar.rarfile.BaseBlock;
import com.github.junrar.rarfile.FileHeader;
import com.github.junrar.rarfile.MainHeader;
import com.github.junrar.rarfile.rar5.Rar5MainHeader;

import java.io.File;
import java.io.FileInputStream;
import java.util.ArrayList;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Locale;
import java.util.Map;

/**
 * Pure-Java RAR extraction and diagnostics. Kept out of MainActivity so it can
 * be exercised from a desktop JVM probe as well as from Android.
 */
public final class RarInspector {
    private RarInspector() {}

    public static final class Result {
        public final boolean success;
        public final String message;
        public final Map<String, Object> report;

        private Result(boolean success, String message, Map<String, Object> report) {
            this.success = success;
            this.message = message;
            this.report = report;
        }

        static Result success(Map<String, Object> report) {
            return new Result(true, null, report);
        }

        static Result failure(String message, Map<String, Object> report) {
            return new Result(false, message, report);
        }
    }

    public static Result extract(File source, File target) {
        final Map<String, Object> report = new LinkedHashMap<>();
        try {
            report.put("format", detectContainer(source));
            report.put("errors", new ArrayList<String>());

            if (!source.isFile()) {
                throw new IllegalStateException("El archivo RAR no existe.");
            }
            if (!target.exists() && !target.mkdirs()) {
                throw new IllegalStateException("No se pudo crear el directorio de extracción.");
            }
            report.put("freeSpaceBytes", target.getUsableSpace());

            inspectArchive(source, report);

            if (isTrue(report.get("passwordProtected"))) {
                throw new IllegalStateException("protected");
            }
            if (isTrue(report.get("multivolume"))) {
                throw new IllegalStateException("multivolume");
            }
            final int imageEntries = intValue(report.get("imageEntries"));
            if (imageEntries == 0) {
                throw new IllegalStateException("no_images");
            }

            final long free = longValue(report.get("freeSpaceBytes"));
            final long unpacked = longValue(report.get("unpackedBytes"));
            final long imageBytes = longValue(report.get("imageBytes"));
            final long required = safeAdd(unpacked, imageBytes);
            if (free > 0 && required > 0 && free < required) {
                throw new IllegalStateException("no_space");
            }

            final List<File> extracted = Junrar.extract(source, target);
            int files = 0;
            int images = 0;
            for (final File file : extracted) {
                if (!file.isFile()) continue;
                files++;
                if (isImageName(file.getName())) images++;
            }
            report.put("success", true);
            report.put("extracted", files);
            report.put("extractedImages", images);
            return Result.success(report);
        } catch (Throwable error) {
            report.put("success", false);
            report.put("errorClass", error.getClass().getSimpleName());
            final String message = error.getMessage();
            report.put("error", message == null ? error.toString() : message);
            return Result.failure(friendlyMessage(report, error), report);
        }
    }

    private static void inspectArchive(File source, Map<String, Object> report) throws Exception {
        try (Archive archive = new Archive(source)) {
            final RarFormat format = archive.getFormat();
            if (format == RarFormat.RAR50) {
                report.put("format", "RAR5");
            } else if (format == RarFormat.RAR14) {
                report.put("format", "RAR1.4");
            } else if (format == RarFormat.RAR15) {
                report.put("format", "RAR4");
            }

            boolean encrypted = false;
            boolean passwordProtected = false;
            try {
                encrypted = archive.isEncrypted();
            } catch (Throwable ignored) {
                // Encrypted headers may make the main header unreadable. The
                // container format is still useful for the diagnostics.
            }
            try {
                passwordProtected = archive.isPasswordProtected();
            } catch (Throwable ignored) {
            }
            report.put("encrypted", encrypted);
            report.put("passwordProtected", passwordProtected || encrypted);

            int entries = 0;
            int images = 0;
            int broken = 0;
            long unpacked = 0L;
            long imageBytes = 0L;
            boolean solid = false;
            boolean multivolume = isMultivolumeName(source.getName());

            for (final FileHeader header : archive.getFileHeaders()) {
                if (header.isDirectory()) continue;
                entries++;
                final String name = header.getFileName();
                final long size = header.getFullUnpackSize();
                if (size > 0) {
                    unpacked = safeAdd(unpacked, size);
                }
                if (isImageName(name)) {
                    images++;
                    if (size > 0) imageBytes = safeAdd(imageBytes, size);
                }
                if (header.isSolid()) solid = true;
                if (header.isSplitBefore() || header.isSplitAfter()) multivolume = true;
                if (header.isBrokenHeader()) broken++;
            }

            for (final BaseBlock block : archive.getHeaders()) {
                if (block instanceof MainHeader) {
                    final MainHeader main = (MainHeader) block;
                    solid = solid || main.isSolid();
                    multivolume = multivolume || main.isMultiVolume();
                } else if (block instanceof Rar5MainHeader) {
                    final Rar5MainHeader main = (Rar5MainHeader) block;
                    solid = solid || main.isSolid();
                    multivolume = multivolume || main.isVolume();
                }
            }

            final int headerFailures = archive.getHeaderFailures().size();
            report.put("entries", entries);
            report.put("files", entries);
            report.put("imageEntries", images);
            report.put("solid", solid);
            report.put("multivolume", multivolume);
            report.put("unpackedBytes", unpacked);
            report.put("imageBytes", imageBytes);
            report.put("brokenHeaders", broken + headerFailures);

            final List<String> headerErrors = new ArrayList<>();
            for (final BrokenHeader failure : archive.getHeaderFailures()) {
                if (headerErrors.size() >= 5) break;
                final String text = failure == null ? "" : failure.toString().trim();
                if (!text.isEmpty()) headerErrors.add(text);
            }
            report.put("headerErrors", headerErrors);
        }
    }

    static String friendlyMessage(Map<String, Object> report, Throwable error) {
        if (isTrue(report.get("passwordProtected"))) {
            return "El RAR está protegido con contraseña. Tomo todavía no puede abrir CBR con contraseña.";
        }
        if (isTrue(report.get("encrypted"))) {
            return "El RAR tiene las cabeceras cifradas. Quita la contraseña con WinRAR/7-Zip y vuelve a importarlo.";
        }
        if (isTrue(report.get("multivolume"))) {
            return "El CBR es multivolumen (part1/part2). Tomo todavía no une las partes: combínalas en un solo RAR con WinRAR (Herramientas > Convertir) o extrae las imágenes a un CBZ.";
        }
        final int entries = intValue(report.get("entries"));
        final int images = intValue(report.get("imageEntries"));
        if (intValue(report.get("brokenHeaders")) > 0 && entries == 0) {
            return "El RAR tiene las cabeceras dañadas y no se pudo leer su contenido. Prueba a repararlo con WinRAR/7-Zip.";
        }
        if (entries > 0 && images == 0) {
            return "El RAR no contiene imágenes compatibles (JPG, PNG, WEBP, GIF o BMP).";
        }
        final long free = longValue(report.get("freeSpaceBytes"));
        final long required = safeAdd(
                longValue(report.get("unpackedBytes")),
                longValue(report.get("imageBytes")));
        if (free > 0 && required > 0 && free < required) {
            return "Espacio insuficiente para extraer el CBR. Necesitas unos "
                    + humanBytes(required) + " y quedan " + humanBytes(free) + ".";
        }

        final String type = error.getClass().getSimpleName();
        if ("WrongPasswordException".equals(type)) {
            return "La contraseña del RAR no es válida. Tomo todavía no puede abrir CBR con contraseña.";
        }
        if ("MissingPreviousVolumeException".equals(type)) {
            return "El RAR es multivolumen y falta alguna parte. Combínalo en un solo RAR o conviértelo a CBZ.";
        }
        if ("UnsupportedRarVersionException".equals(type)) {
            return "Esta versión de RAR no está soportada (por ejemplo RAR 7). Prueba a convertirlo a RAR4/RAR5 o a CBZ.";
        }
        if ("UnsupportedRarEncryptedException".equals(type)) {
            return "El RAR usa cifrado no soportado. Quita la contraseña con WinRAR/7-Zip y vuelve a importarlo.";
        }
        if ("CorruptHeaderException".equals(type) || "CrcErrorException".equals(type)) {
            return "El RAR parece dañado o incompleto. Revisa que la descarga haya terminado y prueba a repararlo con WinRAR/7-Zip.";
        }
        if ("BadRarArchiveException".equals(type) || "NotRarArchiveException".equals(type)) {
            return "El archivo no es un RAR válido o está dañado.";
        }
        final String detail = error.getMessage();
        return detail == null || detail.trim().isEmpty()
                ? "No se pudo extraer el RAR."
                : "No se pudo extraer el RAR: " + detail.trim();
    }

    static boolean isImageName(String name) {
        if (name == null) return false;
        final String lower = name.toLowerCase(Locale.ROOT);
        return lower.endsWith(".jpg")
                || lower.endsWith(".jpeg")
                || lower.endsWith(".png")
                || lower.endsWith(".webp")
                || lower.endsWith(".gif")
                || lower.endsWith(".bmp");
    }

    static String detectContainer(File file) {
        try (FileInputStream input = new FileInputStream(file)) {
            final byte[] header = new byte[8];
            final int read = input.read(header);
            if (read >= 2 && (header[0] & 0xff) == 0x50 && (header[1] & 0xff) == 0x4b) {
                return "ZIP";
            }
            if (read >= 7
                    && (header[0] & 0xff) == 0x52
                    && (header[1] & 0xff) == 0x61
                    && (header[2] & 0xff) == 0x72
                    && (header[3] & 0xff) == 0x21
                    && (header[4] & 0xff) == 0x1a
                    && (header[5] & 0xff) == 0x07) {
                return read >= 8 && (header[6] & 0xff) == 0x01 ? "RAR5" : "RAR4";
            }
            if (read >= 4
                    && (header[0] & 0xff) == 0x52
                    && (header[1] & 0xff) == 0x45
                    && (header[2] & 0xff) == 0x7e
                    && (header[3] & 0xff) == 0x5e) {
                return "RAR1.4";
            }
        } catch (Throwable ignored) {
        }
        return "DESCONOCIDO";
    }

    private static boolean isMultivolumeName(String name) {
        if (name == null) return false;
        final String lower = name.toLowerCase(Locale.ROOT);
        return lower.matches(".*\\.part\\d+\\.rar")
                || lower.matches(".*\\.r\\d{2,3}")
                || lower.matches(".*\\.rar\\.\\d+");
    }

    private static long safeAdd(long left, long right) {
        if (right > 0 && left > Long.MAX_VALUE - right) return Long.MAX_VALUE;
        return left + right;
    }

    private static boolean isTrue(Object value) {
        return Boolean.TRUE.equals(value) || "true".equals(String.valueOf(value));
    }

    private static int intValue(Object value) {
        if (value instanceof Number) return ((Number) value).intValue();
        try {
            return Integer.parseInt(String.valueOf(value));
        } catch (Throwable ignored) {
            return 0;
        }
    }

    private static long longValue(Object value) {
        if (value instanceof Number) return ((Number) value).longValue();
        try {
            return Long.parseLong(String.valueOf(value));
        } catch (Throwable ignored) {
            return 0L;
        }
    }

    private static String humanBytes(long bytes) {
        if (bytes <= 0) return "0 B";
        final String[] units = {"B", "KB", "MB", "GB", "TB"};
        double value = bytes;
        int unit = 0;
        while (value >= 1024 && unit < units.length - 1) {
            value /= 1024;
            unit++;
        }
        return (value >= 100 || unit == 0
                ? String.format(Locale.US, "%.0f", value)
                : String.format(Locale.US, "%.1f", value)) + " " + units[unit];
    }
}
