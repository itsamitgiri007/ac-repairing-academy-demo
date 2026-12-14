package com.bairasi.acacademy

import android.content.Intent
import android.graphics.Bitmap
import android.net.Uri
import android.os.Build
import android.provider.Settings
import androidx.core.content.FileProvider
import android.graphics.Color
import android.graphics.pdf.PdfRenderer
import android.os.Bundle
import android.os.ParcelFileDescriptor
import android.view.WindowManager
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.ByteArrayOutputStream
import java.io.File
import java.util.concurrent.Executors

class MainActivity : FlutterActivity() {
    private val pdfExecutor = Executors.newSingleThreadExecutor()
    private val pdfFiles = mutableMapOf<Int, File>()
    private var nextPdfId = 0

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)

        window.setFlags(
            WindowManager.LayoutParams.FLAG_SECURE,
            WindowManager.LayoutParams.FLAG_SECURE
        )
        cacheDir.listFiles { file -> file.name.startsWith("academy-note-") }
            ?.forEach { it.delete() }
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        // In-app updates (APK distributed from R2). See lib/academy/update.dart.
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "ac_repairing_academy/update")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "versionCode" -> {
                        val info = packageManager.getPackageInfo(packageName, 0)
                        @Suppress("DEPRECATION")
                        val code = if (Build.VERSION.SDK_INT >= 28) info.longVersionCode else info.versionCode.toLong()
                        result.success(code.toInt())
                    }
                    "cacheDir" -> result.success(cacheDir.absolutePath)
                    "install" -> {
                        if (Build.VERSION.SDK_INT >= 26 && !packageManager.canRequestPackageInstalls()) {
                            startActivity(Intent(Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES,
                                Uri.parse("package:$packageName")))
                            result.error("permission", "Allow installs from this app", null)
                            return@setMethodCallHandler
                        }
                        val file = File(requireNotNull(call.arguments<String>()))
                        val uri = FileProvider.getUriForFile(this, "$packageName.updates", file)
                        startActivity(Intent(Intent.ACTION_VIEW)
                            .setDataAndType(uri, "application/vnd.android.package-archive")
                            .addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_ACTIVITY_NEW_TASK))
                        result.success(null)
                    }
                    "openUrl" -> {
                        val url = requireNotNull(call.arguments<String>())
                        if (!url.startsWith("https://")) {
                            result.error("bad_url", "Only https links", null)
                        } else {
                            startActivity(Intent(Intent.ACTION_VIEW, Uri.parse(url)))
                            result.success(null)
                        }
                    }
                    else -> result.notImplemented()
                }
            }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "ac_repairing_academy/pdf")
            .setMethodCallHandler { call, result ->
                if (call.method !in setOf("open", "page", "close")) {
                    result.notImplemented()
                    return@setMethodCallHandler
                }
                pdfExecutor.execute {
                    try {
                        val value = when (call.method) {
                            "open" -> openPdf(requireNotNull(call.arguments<ByteArray>()))
                            "page" -> pdfPage(
                                requireNotNull(call.argument<Int>("id")),
                                requireNotNull(call.argument<Int>("page"))
                            )
                            else -> {
                                pdfFiles.remove(call.arguments<Int>())?.delete()
                                null
                            }
                        }
                        runOnUiThread { result.success(value) }
                    } catch (_: Exception) {
                        runOnUiThread { result.error("pdf_error", "Could not open this PDF page.", null) }
                    }
                }
            }
    }

    private fun openPdf(bytes: ByteArray): Map<String, Int> {
        require(bytes.isNotEmpty() && bytes.size <= 25 * 1024 * 1024)
        val file = File.createTempFile("academy-note-", ".pdf", cacheDir)
        try {
            file.writeBytes(bytes)
            val pages = withPdf(file) { it.pageCount }
            require(pages > 0)
            val id = ++nextPdfId
            pdfFiles[id] = file
            return mapOf("id" to id, "pages" to pages)
        } catch (error: Exception) {
            file.delete()
            throw error
        }
    }

    private fun pdfPage(id: Int, index: Int): ByteArray =
        withPdf(requireNotNull(pdfFiles[id])) { renderer ->
            renderer.openPage(index).use { page ->
                val scale = 1440f / maxOf(page.width, page.height)
                val bitmap = Bitmap.createBitmap(
                    maxOf(1, (page.width * scale).toInt()),
                    maxOf(1, (page.height * scale).toInt()),
                    Bitmap.Config.ARGB_8888
                )
                try {
                    bitmap.eraseColor(Color.WHITE)
                    page.render(bitmap, null, null, PdfRenderer.Page.RENDER_MODE_FOR_DISPLAY)
                    ByteArrayOutputStream().use { stream ->
                        bitmap.compress(Bitmap.CompressFormat.PNG, 100, stream)
                        stream.toByteArray()
                    }
                } finally {
                    bitmap.recycle()
                }
            }
        }

    private fun <T> withPdf(file: File, block: (PdfRenderer) -> T): T {
        val descriptor = ParcelFileDescriptor.open(file, ParcelFileDescriptor.MODE_READ_ONLY)
        val renderer = try {
            PdfRenderer(descriptor)
        } catch (error: Exception) {
            descriptor.close()
            throw error
        }
        return renderer.use(block)
    }

    override fun onDestroy() {
        pdfExecutor.execute {
            pdfFiles.values.forEach { it.delete() }
            pdfFiles.clear()
        }
        pdfExecutor.shutdown()
        super.onDestroy()
    }
}
