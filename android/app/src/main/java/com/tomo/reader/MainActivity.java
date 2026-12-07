package com.tomo.reader;

import android.net.Uri;
import android.view.WindowManager;

import androidx.annotation.NonNull;

import java.io.File;
import java.util.Map;
import java.util.concurrent.ExecutorService;
import java.util.concurrent.Executors;

import io.flutter.embedding.android.FlutterActivity;
import io.flutter.embedding.engine.FlutterEngine;
import io.flutter.plugin.common.MethodChannel;

public class MainActivity extends FlutterActivity {
    private static final String CHANNEL = "tomo/native";

    private final ExecutorService executor = Executors.newSingleThreadExecutor();

    @Override
    public void configureFlutterEngine(@NonNull FlutterEngine flutterEngine) {
        super.configureFlutterEngine(flutterEngine);
        new MethodChannel(flutterEngine.getDartExecutor().getBinaryMessenger(), CHANNEL)
                .setMethodCallHandler((call, result) -> {
                    if ("extractRar".equals(call.method)) {
                        final String path = call.argument("path");
                        final String destination = call.argument("destination");
                        if (path == null || destination == null) {
                            result.error("invalid_args", "Faltan argumentos", null);
                            return;
                        }
                        executor.execute(() -> {
                            final RarInspector.Result outcome =
                                    RarInspector.extract(new File(path), new File(destination));
                            runOnUiThread(() -> {
                                if (outcome.success) {
                                    result.success(outcome.report);
                                } else {
                                    result.error("rar_error", outcome.message, outcome.report);
                                }
                            });
                        });
                    } else if ("listFolder".equals(call.method)) {
                        final String uri = call.argument("uri");
                        if (uri == null) {
                            result.error("invalid_args", "Falta la carpeta", null);
                            return;
                        }
                        executor.execute(() -> {
                            try {
                                final Map<String, Object> listing =
                                        FolderInspector.list(getApplicationContext(), uri);
                                runOnUiThread(() -> result.success(listing));
                            } catch (Throwable error) {
                                final String message = error.getMessage() == null
                                        ? error.toString()
                                        : error.getMessage();
                                runOnUiThread(() -> result.error("folder_error", message, null));
                            }
                        });
                    } else if ("copyDocument".equals(call.method)) {
                        final String uri = call.argument("uri");
                        final String destination = call.argument("destination");
                        if (uri == null || destination == null) {
                            result.error("invalid_args", "Faltan argumentos", null);
                            return;
                        }
                        executor.execute(() -> {
                            try {
                                FolderInspector.copy(
                                        getApplicationContext(),
                                        uri,
                                        new File(destination));
                                runOnUiThread(() -> result.success(true));
                            } catch (Throwable error) {
                                final String message = error.getMessage() == null
                                        ? error.toString()
                                        : error.getMessage();
                                runOnUiThread(() -> result.error("copy_error", message, null));
                            }
                        });
                    } else if ("setKeepScreenOn".equals(call.method)) {
                        final Boolean on = call.argument("on");
                        runOnUiThread(() -> {
                            if (on != null && on) {
                                getWindow().addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON);
                            } else {
                                getWindow().clearFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON);
                            }
                            result.success(true);
                        });
                    } else if ("getStorageDir".equals(call.method)) {
                        result.success(getFilesDir().getAbsolutePath());
                    } else {
                        result.notImplemented();
                    }
                });
    }

    @Override
    protected void onDestroy() {
        executor.shutdownNow();
        super.onDestroy();
    }
}
