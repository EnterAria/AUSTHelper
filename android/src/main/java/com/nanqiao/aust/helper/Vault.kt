package com.nanqiao.aust.helper

import android.content.Context
import android.security.keystore.KeyGenParameterSpec
import android.security.keystore.KeyProperties
import android.util.AtomicFile
import java.io.File
import java.security.KeyStore
import javax.crypto.Cipher
import javax.crypto.KeyGenerator
import javax.crypto.SecretKey
import javax.crypto.spec.GCMParameterSpec
import kotlinx.serialization.Serializable
import kotlinx.serialization.json.Json

@Serializable
data class AccountData(val session: Session? = null, val loginKey: String = "")

/** Private, device-bound records. A widget reads the agenda only for the current owner. */
class Vault(context: Context) {
    private val directory = context.noBackupFilesDir
    private val json = Json { ignoreUnknownKeys = true }

    private fun file(name: String) = AtomicFile(File(directory, name))

    private fun key(): SecretKey {
        val store = KeyStore.getInstance("AndroidKeyStore").apply { load(null) }
        val alias = "aust.local.v1"
        (store.getKey(alias, null) as? SecretKey)?.let { return it }
        val generator = KeyGenerator.getInstance(KeyProperties.KEY_ALGORITHM_AES, "AndroidKeyStore")
        val spec = KeyGenParameterSpec.Builder(alias, KeyProperties.PURPOSE_ENCRYPT or KeyProperties.PURPOSE_DECRYPT)
            .setBlockModes(KeyProperties.BLOCK_MODE_GCM)
            .setEncryptionPaddings(KeyProperties.ENCRYPTION_PADDING_NONE)
            .build()
        generator.init(spec)
        return generator.generateKey()
    }

    private fun read(name: String): String? = synchronized(lock) {
        val file = file(name)
        if (!file.baseFile.exists()) return@synchronized null
        val bytes = file.readFully()
        val cipher = Cipher.getInstance("AES/GCM/NoPadding")
        cipher.init(Cipher.DECRYPT_MODE, key(), GCMParameterSpec(128, bytes, 0, 12))
        cipher.updateAAD(name.toByteArray())
        cipher.doFinal(bytes, 12, bytes.size - 12).toString(Charsets.UTF_8)
    }

    private fun write(name: String, data: String?) = synchronized(lock) {
        val file = file(name)
        if (data == null) {
            file.delete()
            check(!file.baseFile.exists())
            return@synchronized
        }
        val cipher = Cipher.getInstance("AES/GCM/NoPadding")
        cipher.init(Cipher.ENCRYPT_MODE, key())
        cipher.updateAAD(name.toByteArray())
        val payload = cipher.doFinal(data.toByteArray())
        check(cipher.iv.size == 12)
        val output = file.startWrite()
        try {
            output.write(cipher.iv)
            output.write(payload)
            file.finishWrite(output)
        } catch (failure: Exception) {
            file.failWrite(output)
            throw failure
        }
    }

    fun account(service: Service) = read(service.name)?.let { json.decodeFromString<AccountData>(it) } ?: AccountData()

    fun save(service: Service, value: AccountData) {
        write(service.name, if (value == AccountData()) null else json.encodeToString(value))
    }

    fun agenda(owner: String?): Agenda? {
        if (owner == null) return null
        return read("agenda")?.let { json.decodeFromString<Agenda>(it) }?.takeIf { it.owner == owner }
    }

    fun saveAgenda(value: Agenda?) = write("agenda", value?.let { json.encodeToString(it) })

    companion object {
        private val lock = Any()
    }
}
