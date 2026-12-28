package local.alpha.tv

import android.security.keystore.KeyGenParameterSpec
import android.security.keystore.KeyProperties
import java.io.File
import java.security.GeneralSecurityException
import java.security.KeyStore
import java.security.SecureRandom
import javax.crypto.Cipher
import javax.crypto.KeyGenerator
import javax.crypto.SecretKey
import javax.crypto.spec.GCMParameterSpec

/**
 * The key that seals the passwords of the sources. It is written encrypted by
 * a key that never leaves the Android Keystore: copied files open nowhere else.
 */
class DataKey(folder: File) {
    private val file = folder.resolve("cle.bin")

    fun read(): ByteArray = stored() ?: create()

    private fun stored(): ByteArray? {
        if (!file.exists()) return null
        return try {
            val bytes = file.readBytes()
            val cipher = Cipher.getInstance(MODE)
            cipher.init(Cipher.DECRYPT_MODE, master(), GCMParameterSpec(128, bytes, 0, IV))
            cipher.doFinal(bytes, IV, bytes.size - IV)
        } catch (_: GeneralSecurityException) {
            // The Keystore was emptied: what was sealed is lost, the account gives it back.
            null
        }
    }

    private fun create(): ByteArray {
        val key = ByteArray(32).also(SecureRandom()::nextBytes)
        val cipher = Cipher.getInstance(MODE)
        cipher.init(Cipher.ENCRYPT_MODE, master())
        file.writeBytes(cipher.iv + cipher.doFinal(key))
        return key
    }

    private fun master(): SecretKey {
        val store = KeyStore.getInstance("AndroidKeyStore").apply { load(null) }
        (store.getKey(ALIAS, null) as? SecretKey)?.let { return it }
        val purposes = KeyProperties.PURPOSE_ENCRYPT or KeyProperties.PURPOSE_DECRYPT
        return KeyGenerator.getInstance(KeyProperties.KEY_ALGORITHM_AES, "AndroidKeyStore").run {
            init(
                KeyGenParameterSpec.Builder(ALIAS, purposes)
                    .setBlockModes(KeyProperties.BLOCK_MODE_GCM)
                    .setEncryptionPaddings(KeyProperties.ENCRYPTION_PADDING_NONE)
                    .setKeySize(256)
                    .build(),
            )
            generateKey()
        }
    }

    private companion object {
        const val ALIAS = "alpha"
        const val MODE = "AES/GCM/NoPadding"
        const val IV = 12
    }
}
