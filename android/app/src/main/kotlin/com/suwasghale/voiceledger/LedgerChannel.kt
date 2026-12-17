package com.suwasghale.voiceledger

import android.app.Activity
import android.content.Intent
import android.security.keystore.KeyGenParameterSpec
import android.security.keystore.KeyProperties
import android.util.Base64
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.security.KeyStore
import java.util.zip.ZipEntry
import java.util.zip.ZipOutputStream
import javax.crypto.Cipher
import javax.crypto.KeyGenerator
import javax.crypto.SecretKey
import javax.crypto.spec.GCMParameterSpec

/** User-selected documents and a non-exportable device key for login tokens. */
class LedgerChannel(private val activity: Activity) {
    private val requestCode = 4832
    private var pending: Pair<MethodCall, MethodChannel.Result>? = null

    fun register(messenger: BinaryMessenger) {
        MethodChannel(messenger, "voiceledger/ledger").setMethodCallHandler { call, result ->
            try {
                when (call.method) {
                    "seal", "open" -> result.success(crypt(call.method, call.arguments as String))
                    "save", "restore" -> {
                        if (pending != null) {
                            result.error("busy", "Another document is open.", null)
                            return@setMethodCallHandler
                        }
                        val intent = if (call.method == "restore") {
                            Intent(Intent.ACTION_OPEN_DOCUMENT).setType("*/*")
                        } else {
                            Intent(Intent.ACTION_CREATE_DOCUMENT)
                                .setType(call.argument<String>("type")!!)
                                .putExtra(Intent.EXTRA_TITLE, call.argument<String>("name"))
                        }
                        intent.addCategory(Intent.CATEGORY_OPENABLE)
                        activity.startActivityForResult(intent, requestCode)
                        pending = call to result
                    }
                    else -> result.notImplemented()
                }
            } catch (e: Exception) {
                result.error("unavailable", "Device service unavailable.", null)
            }
        }
    }

    fun handle(code: Int, status: Int, data: Intent?): Boolean {
        if (code != requestCode) return false
        val (call, reply) = pending ?: return true
        pending = null
        val uri = data?.data
        if (status != Activity.RESULT_OK || uri == null) {
            reply.success(null)
            return true
        }
        Thread {
            try {
                val resolver = activity.contentResolver
                val response: Any = if (call.method == "restore") {
                    resolver.openInputStream(uri)!!.bufferedReader().use { reader ->
                        val text = StringBuilder()
                        val chunk = CharArray(8192)
                        while (true) {
                            val count = reader.read(chunk)
                            if (count < 0) break
                            require(text.length + count <= 16 * 1024 * 1024)
                            text.append(chunk, 0, count)
                        }
                        text.toString()
                    }
                } else {
                    val bytes = call.argument<String>("text")!!.toByteArray()
                    val photos = call.argument<Map<String, String>>("photos")
                    resolver.openOutputStream(uri, "wt")!!.buffered().use { output ->
                        if (photos == null) output.write(bytes)
                        else ZipOutputStream(output).use { zip ->
                            zip.putNextEntry(ZipEntry("statement.csv"))
                            zip.write(bytes)
                            zip.closeEntry()
                            val root = File(activity.applicationInfo.dataDir, "app_flutter/receipts").canonicalFile
                            for ((name, path) in photos) {
                                val file = File(path).canonicalFile
                                require(file.parentFile == root && name.matches(Regex("receipt-[0-9]+[.][a-zA-Z0-9]+")))
                                zip.putNextEntry(ZipEntry(name))
                                file.inputStream().use { it.copyTo(zip) }
                                zip.closeEntry()
                            }
                        }
                    }
                    true
                }
                activity.runOnUiThread { reply.success(response) }
            } catch (e: Exception) {
                activity.runOnUiThread { reply.error("document", "Check the file and receipts.", null) }
            }
        }.start()
        return true
    }

    private fun crypt(method: String, input: String): String {
        val alias = "voiceledger.session.v1"
        val store = KeyStore.getInstance("AndroidKeyStore").apply { load(null) }
        val key = store.getKey(alias, null) as? SecretKey ?: KeyGenerator
            .getInstance("AES", "AndroidKeyStore").apply {
                init(KeyGenParameterSpec.Builder(alias, KeyProperties.PURPOSE_ENCRYPT or KeyProperties.PURPOSE_DECRYPT)
                    .setBlockModes(KeyProperties.BLOCK_MODE_GCM)
                    .setEncryptionPaddings(KeyProperties.ENCRYPTION_PADDING_NONE).build())
            }.generateKey()
        val cipher = Cipher.getInstance("AES/GCM/NoPadding")
        if (method == "seal") {
            cipher.init(Cipher.ENCRYPT_MODE, key)
            return Base64.encodeToString(cipher.iv + cipher.doFinal(input.toByteArray()), Base64.NO_WRAP)
        }
        val bytes = Base64.decode(input, Base64.NO_WRAP)
        cipher.init(Cipher.DECRYPT_MODE, key, GCMParameterSpec(128, bytes, 0, 12))
        return String(cipher.doFinal(bytes, 12, bytes.size - 12), Charsets.UTF_8)
    }
}
