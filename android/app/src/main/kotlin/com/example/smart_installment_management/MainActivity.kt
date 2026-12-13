
package com.example.smart_installment_management

import android.content.Intent
import android.database.Cursor
import android.net.Uri
import android.provider.OpenableColumns
import androidx.documentfile.provider.DocumentFile
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
//import java.io.Exception

class MainActivity : FlutterFragmentActivity() {

    companion object {
        private const val CHANNEL =
            "com.example.smart_installment_management/local_backup"

        private const val REQUEST_DIRECTORY = 7441
        private const val REQUEST_BACKUP_FILE = 7442

        private const val PREFS_NAME = "local_backup_preferences"
        private const val DIRECTORY_URI_KEY = "backup_directory_uri"

        private const val BACKUP_FILE_NAME = "install_pay_backup.json"
    }

    private var pendingDirectoryResult: MethodChannel.Result? = null
    private var pendingBackupFileResult: MethodChannel.Result? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            CHANNEL
        ).setMethodCallHandler { call, result ->

            when (call.method) {
                "selectDirectory" -> selectDirectory(result)

                "writeBackup" -> {
                    val json = call.argument<String>("json")

                    if (json == null) {
                        result.error(
                            "INVALID_DATA",
                            "Backup data is missing.",
                            null
                        )
                    } else {
                        writeBackup(json, result)
                    }
                }

                "readBackup" -> readBackup(result)

                "pickBackupFile" -> pickBackupFile(result)

                "getBackupInfo" -> getBackupInfo(result)

                "clearBackupLocation" -> {
                    clearBackupLocation()
                    result.success(true)
                }

                else -> result.notImplemented()
            }
        }
    }

    private fun selectDirectory(result: MethodChannel.Result) {
        if (pendingDirectoryResult != null) {
            result.error(
                "REQUEST_IN_PROGRESS",
                "A directory selection is already in progress.",
                null
            )
            return
        }

        pendingDirectoryResult = result

        try {
            val intent = Intent(Intent.ACTION_OPEN_DOCUMENT_TREE).apply {
                addFlags(
                    Intent.FLAG_GRANT_READ_URI_PERMISSION or
                            Intent.FLAG_GRANT_WRITE_URI_PERMISSION or
                            Intent.FLAG_GRANT_PERSISTABLE_URI_PERMISSION or
                            Intent.FLAG_GRANT_PREFIX_URI_PERMISSION
                )
            }

            startActivityForResult(intent, REQUEST_DIRECTORY)
        } catch (e: Exception) {
            pendingDirectoryResult = null

            result.error(
                "DIRECTORY_PICKER_ERROR",
                e.message,
                null
            )
        }
    }

    private fun pickBackupFile(result: MethodChannel.Result) {
        if (pendingBackupFileResult != null) {
            result.error(
                "REQUEST_IN_PROGRESS",
                "A backup file selection is already in progress.",
                null
            )
            return
        }

        pendingBackupFileResult = result

        try {
            val intent = Intent(Intent.ACTION_OPEN_DOCUMENT).apply {
                addCategory(Intent.CATEGORY_OPENABLE)
                type = "*/*"
                putExtra(
                    Intent.EXTRA_MIME_TYPES,
                    arrayOf(
                        "application/json",
                        "text/plain",
                        "application/octet-stream"
                    )
                )
                addFlags(
                    Intent.FLAG_GRANT_READ_URI_PERMISSION or
                            Intent.FLAG_GRANT_PERSISTABLE_URI_PERMISSION
                )
            }

            startActivityForResult(intent, REQUEST_BACKUP_FILE)
        } catch (e: Exception) {
            pendingBackupFileResult = null

            result.error(
                "BACKUP_PICKER_ERROR",
                e.message,
                null
            )
        }
    }

    @Deprecated("Deprecated in Android")
    override fun onActivityResult(
        requestCode: Int,
        resultCode: Int,
        data: Intent?
    ) {
        super.onActivityResult(requestCode, resultCode, data)

        when (requestCode) {
            REQUEST_DIRECTORY -> handleDirectoryResult(resultCode, data)
            REQUEST_BACKUP_FILE -> handleBackupFileResult(resultCode, data)
        }
    }

    private fun handleDirectoryResult(
        resultCode: Int,
        data: Intent?
    ) {
        val result = pendingDirectoryResult
        pendingDirectoryResult = null

        if (resultCode != RESULT_OK || data?.data == null) {
            result?.success(null)
            return
        }

        try {
            val uri = data.data!!

            val flags = data.flags and (
                    Intent.FLAG_GRANT_READ_URI_PERMISSION or
                            Intent.FLAG_GRANT_WRITE_URI_PERMISSION
                    )

            contentResolver.takePersistableUriPermission(uri, flags)

            getSharedPreferences(PREFS_NAME, MODE_PRIVATE)
                .edit()
                .putString(DIRECTORY_URI_KEY, uri.toString())
                .apply()

            result?.success(uri.toString())
        } catch (e: Exception) {
            result?.error(
                "PERMISSION_ERROR",
                e.message,
                null
            )
        }
    }

    private fun handleBackupFileResult(
        resultCode: Int,
        data: Intent?
    ) {
        val result = pendingBackupFileResult
        pendingBackupFileResult = null

        if (resultCode != RESULT_OK || data?.data == null) {
            result?.success(null)
            return
        }

        try {
            val uri = data.data!!

            val flags = data.flags and
                    Intent.FLAG_GRANT_READ_URI_PERMISSION

            try {
                contentResolver.takePersistableUriPermission(uri, flags)
            } catch (_: Exception) {
                // Some document providers do not support persistable permissions.
            }

            val fileName = getFileName(uri)

            if (fileName != null &&
                !fileName.lowercase().endsWith(".json")
            ) {
                throw Exception("Please select a JSON backup file.")
            }

            val inputStream = contentResolver.openInputStream(uri)
                ?: throw Exception("Could not open the selected backup file.")

            val content = inputStream.bufferedReader(
                Charsets.UTF_8
            ).use {
                it.readText()
            }

            if (content.trim().isEmpty()) {
                throw Exception("The selected backup file is empty.")
            }

            result?.success(content)
        } catch (e: Exception) {
            result?.error(
                "BACKUP_IMPORT_ERROR",
                e.message,
                null
            )
        }
    }

    private fun getFileName(uri: Uri): String? {
        var cursor: Cursor? = null

        return try {
            cursor = contentResolver.query(
                uri,
                arrayOf(OpenableColumns.DISPLAY_NAME),
                null,
                null,
                null
            )

            if (cursor != null && cursor.moveToFirst()) {
                val index = cursor.getColumnIndex(
                    OpenableColumns.DISPLAY_NAME
                )

                if (index >= 0) cursor.getString(index) else null
            } else {
                null
            }
        } finally {
            cursor?.close()
        }
    }

    private fun getBackupDirectory(): DocumentFile {
        val uriString = getSharedPreferences(PREFS_NAME, MODE_PRIVATE)
            .getString(DIRECTORY_URI_KEY, null)
            ?: throw Exception("No backup directory selected.")

        val uri = Uri.parse(uriString)

        return DocumentFile.fromTreeUri(this, uri)
            ?: throw Exception("Backup directory is not accessible.")
    }

    private fun getBackupFile(
        createIfMissing: Boolean
    ): DocumentFile? {
        val directory = getBackupDirectory()

        if (!directory.canWrite()) {
            throw Exception("Backup directory is not writable.")
        }

        var file = directory.findFile(BACKUP_FILE_NAME)

        if (file == null && createIfMissing) {
            file = directory.createFile(
                "application/json",
                BACKUP_FILE_NAME
            )
        }

        return file
    }

    private fun writeBackup(
        json: String,
        result: MethodChannel.Result
    ) {
        try {
            val file = getBackupFile(true)
                ?: throw Exception("Could not create backup file.")

            val outputStream = contentResolver.openOutputStream(
                file.uri,
                "wt"
            ) ?: throw Exception("Could not open backup file.")

            outputStream.use {
                it.write(json.toByteArray(Charsets.UTF_8))
                it.flush()
            }

            result.success(
                mapOf(
                    "fileName" to BACKUP_FILE_NAME,
                    "lastModified" to file.lastModified()
                )
            )
        } catch (e: Exception) {
            result.error(
                "BACKUP_WRITE_ERROR",
                e.message,
                null
            )
        }
    }

    private fun readBackup(result: MethodChannel.Result) {
        try {
            val file = getBackupFile(false)
                ?: throw Exception("No local backup file found.")

            val inputStream = contentResolver.openInputStream(file.uri)
                ?: throw Exception("Could not read backup file.")

            val content = inputStream.bufferedReader(
                Charsets.UTF_8
            ).use {
                it.readText()
            }

            result.success(content)
        } catch (e: Exception) {
            result.error(
                "BACKUP_READ_ERROR",
                e.message,
                null
            )
        }
    }

    private fun getBackupInfo(result: MethodChannel.Result) {
        try {
            val file = getBackupFile(false)

            result.success(
                mapOf(
                    "exists" to (file != null),
                    "fileName" to BACKUP_FILE_NAME,
                    "lastModified" to (file?.lastModified() ?: 0L)
                )
            )
        } catch (e: Exception) {
            result.success(
                mapOf(
                    "exists" to false,
                    "fileName" to BACKUP_FILE_NAME,
                    "lastModified" to 0L
                )
            )
        }
    }

    private fun clearBackupLocation() {
        val preferences = getSharedPreferences(
            PREFS_NAME,
            MODE_PRIVATE
        )

        val uriString = preferences.getString(
            DIRECTORY_URI_KEY,
            null
        )

        if (uriString != null) {
            try {
                contentResolver.releasePersistableUriPermission(
                    Uri.parse(uriString),
                    Intent.FLAG_GRANT_READ_URI_PERMISSION or
                            Intent.FLAG_GRANT_WRITE_URI_PERMISSION
                )
            } catch (_: Exception) {
                // The permission may already have been revoked.
            }
        }

        preferences.edit()
            .remove(DIRECTORY_URI_KEY)
            .apply()
    }
}
