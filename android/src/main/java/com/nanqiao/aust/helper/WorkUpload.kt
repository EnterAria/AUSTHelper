package com.nanqiao.aust.helper

import android.content.ContentResolver
import android.net.Uri
import android.provider.OpenableColumns
import java.io.ByteArrayOutputStream
import java.net.URL
import java.security.MessageDigest
import java.time.Instant
import java.time.ZoneOffset
import java.time.format.DateTimeFormatter
import java.util.Locale
import java.util.UUID
import javax.crypto.Mac
import javax.crypto.spec.SecretKeySpec
import javax.net.ssl.HttpsURLConnection
import org.json.JSONObject

private const val MAX_FILE_BYTES = 5 * 1024 * 1024

class WorkUpload private constructor(
    val name: String,
    private val data: ByteArray,
    private val extension: String
) {
    private val type = when (extension) {
        "png", "gif", "jpg", "jpeg", "heic", "webp" -> 1
        "doc", "docx" -> 3
        "xls", "xlsx" -> 4
        "pdf" -> 5
        else -> 6
    }
    private val contentType = when (type) {
        1 -> "image/" + if (extension == "jpg") "jpeg" else extension
        5 -> "application/pdf"
        else -> "application/octet-stream"
    }
    private val path = "activity/${System.currentTimeMillis()}/${UUID.randomUUID()}" +
        if (extension.isEmpty()) "" else ".$extension"

    fun upload(credentials: JSONObject): JSONObject {
        val endpoint = URL("https://gytx-2ketang.oss-cn-hangzhou.aliyuncs.com/$path")
        val connection = endpoint.openConnection() as HttpsURLConnection
        try {
            connection.requestMethod = "PUT"
            connection.doOutput = true
            connection.connectTimeout = 15_000
            connection.readTimeout = 45_000
            connection.instanceFollowRedirects = false
            connection.useCaches = false
            connection.setFixedLengthStreamingMode(data.size)
            val time = DateTimeFormatter.ofPattern("yyyyMMdd'T'HHmmss'Z'", Locale.ROOT)
                .withZone(ZoneOffset.UTC).format(Instant.now())
            headers(path, contentType, time, credentials).forEach { (key, value) ->
                connection.setRequestProperty(key, value)
            }
            connection.outputStream.use { it.write(data) }
            if (connection.responseCode != 200) throw CampusError(R.string.work_upload_error)
        } finally {
            connection.disconnect()
        }
        return JSONObject().put("id", 0).put("name", name).put("url", endpoint.toString())
            .put("size", data.size).put("type", type)
    }

    companion object {
        fun read(resolver: ContentResolver, uri: Uri): WorkUpload {
            require(uri.scheme == ContentResolver.SCHEME_CONTENT)
            val name = resolver.query(uri, arrayOf(OpenableColumns.DISPLAY_NAME), null, null, null)?.use {
                if (it.moveToFirst()) it.getString(0) else null
            } ?: throw CampusError(R.string.work_file_error)
            val suffix = name.substringAfterLast('.', "").lowercase()
            require(suffix.matches(Regex("[a-z0-9]{0,12}")) &&
                suffix !in setOf("php", "html", "py", "js", "ts", "apk"))
            val bytes = ByteArrayOutputStream()
            resolver.openInputStream(uri)?.use { stream ->
                val buffer = ByteArray(8192)
                while (true) {
                    val count = stream.read(buffer)
                    if (count < 0) break
                    require(bytes.size() + count <= MAX_FILE_BYTES)
                    bytes.write(buffer, 0, count)
                }
            }
            require(bytes.size() > 0)
            return WorkUpload(name, bytes.toByteArray(), suffix)
        }

        // OSS V4 uses the bucket in the canonical path even on a virtual-hosted endpoint.
        internal fun headers(path: String, contentType: String, time: String, credentials: JSONObject): Map<String, String> {
            val access = credentials.text("accessKeyId")
            val secret = credentials.text("accessKeySecret")
            val ticket = credentials.text("accessSecurityToken")
            if (access.isEmpty() || secret.isEmpty() || ticket.isEmpty()) throw CampusError(R.string.work_upload_error)
            val day = time.take(8)
            val scope = "$day/cn-hangzhou/oss/aliyun_v4_request"
            val headers = sortedMapOf("content-type" to contentType, "x-oss-content-sha256" to "UNSIGNED-PAYLOAD",
                "x-oss-date" to time, "x-oss-security-token" to ticket)
            val lines = headers.entries.joinToString("") { "${it.key}:${it.value}\n" }
            val canonical = "PUT\n/gytx-2ketang/$path\n\n$lines\n\nUNSIGNED-PAYLOAD"
            fun ByteArray.hex() = joinToString("") { "%02x".format(it) }
            val digest = MessageDigest.getInstance("SHA-256").digest(canonical.toByteArray()).hex()
            val message = "OSS4-HMAC-SHA256\n$time\n$scope\n$digest"
            var key = ("aliyun_v4" + secret).toByteArray()
            for (value in listOf(day, "cn-hangzhou", "oss", "aliyun_v4_request", message)) {
                val mac = Mac.getInstance("HmacSHA256")
                mac.init(SecretKeySpec(key, "HmacSHA256"))
                key = mac.doFinal(value.toByteArray())
            }
            headers["Authorization"] = "OSS4-HMAC-SHA256 Credential=$access/$scope,Signature=${key.hex()}"
            return headers
        }
    }
}
