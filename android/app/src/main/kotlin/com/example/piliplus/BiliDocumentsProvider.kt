package com.example.piliplus

import android.annotation.SuppressLint
import android.content.Context
import android.content.pm.ProviderInfo
import android.database.Cursor
import android.database.MatrixCursor
import android.net.Uri
import android.os.Bundle
import android.os.CancellationSignal
import android.os.ParcelFileDescriptor
import android.provider.DocumentsContract
import android.provider.DocumentsProvider
import android.system.ErrnoException
import android.system.Os
import android.system.OsConstants
import android.webkit.MimeTypeMap
import java.io.File
import java.io.FileNotFoundException
import java.util.Locale

/// https://github.com/BiliRoamingX/BiliRoamingX
class BiliDocumentsProvider : DocumentsProvider() {
    private var packageName: String = ""
    private var dataDir: File? = null
    private var deDataDir: File? = null
    private var exDataDir: File? = null
    private var obbDir: File? = null

    private val defaultRootProjection = arrayOf(
        DocumentsContract.Root.COLUMN_ROOT_ID,
        DocumentsContract.Root.COLUMN_MIME_TYPES,
        DocumentsContract.Root.COLUMN_FLAGS,
        DocumentsContract.Root.COLUMN_ICON,
        DocumentsContract.Root.COLUMN_TITLE,
        DocumentsContract.Root.COLUMN_SUMMARY,
        DocumentsContract.Root.COLUMN_DOCUMENT_ID,
    )

    private val defaultDocumentProjection = arrayOf(
        DocumentsContract.Document.COLUMN_DOCUMENT_ID,
        DocumentsContract.Document.COLUMN_MIME_TYPE,
        DocumentsContract.Document.COLUMN_DISPLAY_NAME,
        DocumentsContract.Document.COLUMN_LAST_MODIFIED,
        DocumentsContract.Document.COLUMN_FLAGS,
        DocumentsContract.Document.COLUMN_SIZE,
        COLUMN_MT_PATH,
        COLUMN_MT_EXTRAS
    )

    override fun onCreate() = true

    @SuppressLint("SdCardPath")
    override fun attachInfo(context: Context, info: ProviderInfo?) {
        super.attachInfo(context, info)
        this.packageName = context.packageName
        val dir = context.filesDir.parentFile
        this.dataDir = dir
        val dirPath = dir?.path.orEmpty()
        if (dirPath.startsWith("/data/user/"))
            deDataDir = File("/data/user_de/" + dirPath.substring(11))
        this.exDataDir = context.getExternalFilesDir(null)?.parentFile
        this.obbDir = context.obbDir
    }

    override fun queryRoots(projection: Array<out String>?): Cursor {
        val context = context!!
        val appInfo = context.applicationInfo
        val appName = appInfo.loadLabel(context.packageManager).toString()
        return MatrixCursor(projection ?: defaultRootProjection).apply {
            newRow().apply {
                add(DocumentsContract.Root.COLUMN_ROOT_ID, packageName)
                add(DocumentsContract.Root.COLUMN_DOCUMENT_ID, packageName)
                add(DocumentsContract.Root.COLUMN_SUMMARY, packageName)
                val flags =
                    DocumentsContract.Root.FLAG_SUPPORTS_CREATE or DocumentsContract.Root.FLAG_LOCAL_ONLY or DocumentsContract.Root.FLAG_SUPPORTS_IS_CHILD
                add(DocumentsContract.Root.COLUMN_FLAGS, flags)
                add(DocumentsContract.Root.COLUMN_TITLE, appName)
                add(DocumentsContract.Root.COLUMN_MIME_TYPES, "*/*")
                add(DocumentsContract.Root.COLUMN_ICON, appInfo.icon)
            }
        }
    }

    override fun queryDocument(documentId: String, projection: Array<out String>?): Cursor {
        return MatrixCursor(projection ?: defaultDocumentProjection)
            .appendFileInfo(documentId, null)
    }

    override fun queryChildDocuments(
        parentDocumentId: String,
        projection: Array<out String>?,
        sortOrder: String?
    ): Cursor {
        val cursor = MatrixCursor(projection ?: defaultDocumentProjection)
        val file = retrieveFile(parentDocumentId, true)
        if (file == null) {
            if (dataDir.let { it != null && it.isDirectory })
                cursor.appendFileInfo(parentDocumentId.appendChild(LABEL_DATA_DIR), dataDir)
            if (deDataDir.let { it != null && it.isDirectory })
                cursor.appendFileInfo(parentDocumentId.appendChild(LABEL_DE_DATA_DIR), deDataDir)
            if (exDataDir.let { it != null && it.isDirectory })
                cursor.appendFileInfo(parentDocumentId.appendChild(LABEL_EX_DATA_DIR), exDataDir)
            if (obbDir.let { it != null && it.isDirectory })
                cursor.appendFileInfo(parentDocumentId.appendChild(LABEL_OBB_DIR), obbDir)
        } else file.listFiles()?.forEach {
            cursor.appendFileInfo(parentDocumentId.appendChild(it.name), it)
        }
        return cursor
    }

    override fun openDocument(
        documentId: String,
        mode: String,
        signal: CancellationSignal?
    ): ParcelFileDescriptor {
        return retrieveFile(documentId, false)?.let {
            ParcelFileDescriptor.open(it, ParcelFileDescriptor.parseMode(mode))
        } ?: throw FileNotFoundException("$documentId not found")
    }

    override fun isChildDocument(parentDocumentId: String, documentId: String): Boolean {
        if (hasUnsafeSegments(parentDocumentId) || hasUnsafeSegments(documentId)) {
            return false
        }
        val parentNorm = parentDocumentId.trimEnd('/')
        val docNorm = documentId.trimEnd('/')
        if (parentNorm.isEmpty() || docNorm.isEmpty()) {
            return false
        }
        return docNorm == parentNorm || docNorm.startsWith("$parentNorm/")
    }

    override fun createDocument(
        parentDocumentId: String,
        mimeType: String,
        displayName: String
    ): String {
        validateDisplayName(displayName)
        val (rootDir, dir) = retrieveFileWithRoot(parentDocumentId, true)
            ?: throw FileNotFoundException("Failed to create document in $parentDocumentId with name $displayName")
        val isDir = DocumentsContract.Document.MIME_TYPE_DIR == mimeType
        val dotIndex = if (isDir) -1 else displayName.lastIndexOf('.')
        val hasExtension = dotIndex > 0 && dotIndex < displayName.length - 1
        val base = if (hasExtension) displayName.substring(0, dotIndex) else displayName
        val ext = if (hasExtension) displayName.substring(dotIndex + 1) else ""
        var file = File(dir, displayName)
        var i = 2
        while (existsOrSymlink(file)) {
            val candidate = if (hasExtension) "$base (${i++}).$ext" else "$displayName (${i++})"
            file = File(dir, candidate)
        }
        if (!isWithinRoot(rootDir, file) || !isWithinRoot(dir, file)) {
            throw FileNotFoundException("Failed to create document in $parentDocumentId with name $displayName")
        }
        try {
            if (if (isDir) file.mkdirs() else file.createNewFile())
                return parentDocumentId.appendChild(file.name)
        } catch (_: Exception) {
        }
        throw FileNotFoundException("Failed to create document in $parentDocumentId with name $displayName")
    }

    override fun removeDocument(documentId: String, parentDocumentId: String) {
        deleteDocument(documentId)
    }

    override fun deleteDocument(documentId: String) {
        val (rootDir, file) = retrieveFileWithRoot(
            documentId,
            check = true,
            allowSymlinkLeaf = true,
        ) ?: throw FileNotFoundException("Failed to delete document $documentId")
        val parent = file.parentFile
        if (parent == null || !isWithinRoot(rootDir, parent)) {
            throw FileNotFoundException("Cannot delete root directory")
        }
        if (!deleteSafely(file)) {
            throw FileNotFoundException("Failed to delete document $documentId")
        }
    }

    override fun moveDocument(
        sourceDocumentId: String,
        sourceParentDocumentId: String,
        targetParentDocumentId: String
    ): String {
        val (sourceRoot, sourceFile) = retrieveFileWithRoot(sourceDocumentId, true)
            ?: throw FileNotFoundException("Failed move document $sourceDocumentId to $targetParentDocumentId")
        val (targetRoot, targetDir) = retrieveFileWithRoot(targetParentDocumentId, true)
            ?: throw FileNotFoundException("Failed move document $sourceDocumentId to $targetParentDocumentId")
        val sourceParent = sourceFile.parentFile
        if (sourceParent == null || !isWithinRoot(sourceRoot, sourceParent)) {
            throw FileNotFoundException("Failed move document $sourceDocumentId to $targetParentDocumentId")
        }
        val targetFile = File(targetDir, sourceFile.name)
        if (!isWithinRoot(targetRoot, targetFile) || !isWithinRoot(targetDir, targetFile)) {
            throw FileNotFoundException("Failed move document $sourceDocumentId to $targetParentDocumentId")
        }
        if (!existsOrSymlink(targetFile)) {
            if (sourceFile.isDirectory && isWithinRoot(sourceFile, targetFile)) {
                throw FileNotFoundException("Failed move document $sourceDocumentId to $targetParentDocumentId")
            }
            if (sourceFile.renameTo(targetFile)) {
                return targetParentDocumentId.appendChild(targetFile.name)
            }
            val copied = try {
                sourceFile.copyRecursively(targetFile, overwrite = false)
            } catch (_: Exception) {
                deleteSafely(targetFile)
                false
            }
            if (copied) {
                if (deleteSafely(sourceFile)) {
                    return targetParentDocumentId.appendChild(targetFile.name)
                }
                if (!sourceFile.isDirectory) {
                    deleteSafely(targetFile)
                }
            } else {
                deleteSafely(targetFile)
            }
        }
        throw FileNotFoundException("Failed move document $sourceDocumentId to $targetParentDocumentId")
    }

    override fun renameDocument(documentId: String, displayName: String): String {
        validateDisplayName(displayName)
        val (rootDir, file) = retrieveFileWithRoot(documentId, true)
            ?: throw FileNotFoundException("Failed to rename document $documentId with name $displayName")
        val parentDir = file.parentFile
        if (parentDir == null || !isWithinRoot(rootDir, parentDir)) {
            throw FileNotFoundException("Failed to rename document $documentId with name $displayName")
        }
        val targetFile = File(parentDir, displayName)
        if (!isWithinRoot(rootDir, targetFile) || !isWithinRoot(parentDir, targetFile)) {
            throw FileNotFoundException("Failed to rename document $documentId with name $displayName")
        }
        if (targetFile != file && existsOrSymlink(targetFile)) {
            throw FileNotFoundException("Target document $displayName already exists")
        }
        if (!file.renameTo(targetFile)) {
            throw FileNotFoundException("Failed to rename document $documentId with name $displayName")
        }
        return documentId.trimEnd('/').substringBeforeLast('/').appendChild(displayName)
    }

    override fun getDocumentType(documentId: String): String {
        return retrieveFile(documentId, true)?.mimeType
            ?: throw FileNotFoundException("$documentId not found")
    }

    override fun call(method: String, arg: String?, extras: Bundle?): Bundle? {
        val superResult = super.call(method, arg, extras)
        if (superResult != null || !method.startsWith("mt:") || extras == null)
            return superResult
        val documentId = extras.parcelable<Uri>("uri")?.let {
            DocumentsContract.getDocumentId(it)
        } ?: return Bundle().apply {
            putBoolean("result", false)
            putString("message", "not found documentId")
        }
        when (method) {
            "mt:setPermissions" -> try {
                val file = retrieveFile(documentId, true)
                    ?: return Bundle().apply { putBoolean("result", false) }
                Os.chmod(file.path, extras.getInt("permissions"))
                return Bundle().apply { putBoolean("result", true) }
            } catch (e: Exception) {
                return Bundle().apply {
                    putBoolean("result", false)
                    putString("message", e.message)
                }
            }

            "mt:createSymlink" -> try {
                val (rootDir, file) = retrieveFileWithRoot(documentId, false)
                    ?: return Bundle().apply { putBoolean("result", false) }
                val parentDir = file.parentFile
                if (parentDir == null || !isWithinRoot(rootDir, parentDir)) {
                    return Bundle().apply {
                        putBoolean("result", false)
                        putString("message", "Invalid symlink location")
                    }
                }
                val target = extras.getString("path")
                if (target.isNullOrEmpty() || target.contains('\u0000')) {
                    return Bundle().apply {
                        putBoolean("result", false)
                        putString("message", "Invalid symlink target")
                    }
                }
                val targetFile = File(target)
                val resolvedTarget = if (targetFile.isAbsolute) targetFile else File(parentDir, target)
                if (!isWithinRoot(rootDir, resolvedTarget)) {
                    return Bundle().apply {
                        putBoolean("result", false)
                        putString("message", "Symlink target outside root directory")
                    }
                }
                Os.symlink(target, file.path)
                return Bundle().apply { putBoolean("result", true) }
            } catch (e: Exception) {
                return Bundle().apply {
                    putBoolean("result", false)
                    putString("message", e.message)
                }
            }

            "mt:setLastModified" -> try {
                val file = retrieveFile(documentId, true)
                    ?: return Bundle().apply { putBoolean("result", false) }
                return Bundle().apply {
                    putBoolean("result", file.setLastModified(extras.getLong("time")))
                }
            } catch (e: Exception) {
                return Bundle().apply {
                    putBoolean("result", false)
                    putString("message", e.message)
                }
            }

            else -> return Bundle().apply {
                putBoolean("result", false)
                putString("message", "Unsupported method: $method")
            }
        }
    }

    private fun validateDisplayName(displayName: String) {
        if (displayName.isEmpty() ||
            displayName == "." ||
            displayName == ".." ||
            displayName.contains('/') ||
            displayName.contains('\\') ||
            displayName.contains(File.separatorChar) ||
            displayName.contains('\u0000')
        ) {
            throw IllegalArgumentException("Invalid display name: $displayName")
        }
    }

    private fun hasUnsafeSegments(documentId: String): Boolean {
        return documentId.contains('\\') ||
            documentId.contains('\u0000') ||
            documentId.split('/').any { it == "." || it == ".." }
    }

    private fun existsOrSymlink(file: File): Boolean {
        return try {
            Os.lstat(file.path)
            true
        } catch (e: ErrnoException) {
            e.errno != OsConstants.ENOENT && e.errno != OsConstants.ENOTDIR
        } catch (_: Exception) {
            file.exists()
        }
    }

    private fun deleteSafely(file: File): Boolean {
        val mode = try {
            Os.lstat(file.path).st_mode
        } catch (e: ErrnoException) {
            return e.errno == OsConstants.ENOENT
        } catch (_: Exception) {
            return false
        }
        if (OsConstants.S_ISLNK(mode) || !OsConstants.S_ISDIR(mode)) {
            return try {
                Os.remove(file.path)
                true
            } catch (_: Exception) {
                file.delete()
            }
        }
        val children = file.listFiles() ?: return false
        for (child in children) {
            if (!deleteSafely(child)) {
                return false
            }
        }
        return try {
            Os.remove(file.path)
            true
        } catch (_: Exception) {
            file.delete()
        }
    }

    private fun isWithinRoot(root: File, target: File): Boolean {
        return try {
            val rootCanonical = root.canonicalPath
            val targetCanonical = target.canonicalPath
            targetCanonical == rootCanonical ||
                targetCanonical.startsWith("$rootCanonical${File.separator}")
        } catch (_: Exception) {
            false
        }
    }

    private fun retrieveFile(documentId: String, check: Boolean = true): File? {
        return retrieveFileWithRoot(documentId, check)?.second
    }

    private fun retrieveFileWithRoot(
        documentId: String,
        check: Boolean = true,
        allowSymlinkLeaf: Boolean = false,
    ): Pair<File, File>? {
        if (packageName.isEmpty() ||
            (documentId != packageName && !documentId.startsWith("$packageName/"))
        ) {
            throw FileNotFoundException("$documentId not found")
        }
        val path = documentId.substring(packageName.length)
            .removePrefix("/").removeSuffix("/")
        if (path.isEmpty()) return null
        val rootDirLabel = path.substringBefore('/')
        val childPath = path.substringAfter('/', missingDelimiterValue = "")
        if (childPath.split('/').any { it == ".." || it == "." } ||
            childPath.contains('\\') ||
            childPath.contains('\u0000')
        ) {
            throw FileNotFoundException("$documentId not found")
        }
        val rootDir = when {
            rootDirLabel.equals(LABEL_DATA_DIR, true) -> dataDir
            rootDirLabel.equals(LABEL_DE_DATA_DIR, true) -> deDataDir
            rootDirLabel.equals(LABEL_EX_DATA_DIR, true) -> exDataDir
            rootDirLabel.equals(LABEL_OBB_DIR, true) -> obbDir
            else -> null
        } ?: throw FileNotFoundException("$documentId not found")
        val file = if (childPath.isEmpty()) rootDir else File(rootDir, childPath)
        val lstat = try {
            Os.lstat(file.path)
        } catch (_: Exception) {
            null
        }
        val isSymlinkLeaf = allowSymlinkLeaf &&
            childPath.isNotEmpty() &&
            lstat != null &&
            OsConstants.S_ISLNK(lstat.st_mode)
        if (isSymlinkLeaf) {
            val parent = file.parentFile
            if (parent == null || !isWithinRoot(rootDir, parent)) {
                throw FileNotFoundException("$documentId not found")
            }
        } else if (!isWithinRoot(rootDir, file)) {
            throw FileNotFoundException("$documentId not found")
        }
        if (check && lstat == null) {
            throw FileNotFoundException("$documentId not found")
        }
        return rootDir to file
    }

    private fun MatrixCursor.appendFileInfo(documentId: String, file: File?): MatrixCursor {
        val finalFile = file ?: retrieveFile(documentId, true)
        ?: run {
            newRow().apply {
                add(DocumentsContract.Document.COLUMN_DOCUMENT_ID, packageName)
                add(DocumentsContract.Document.COLUMN_DISPLAY_NAME, packageName)
                add(DocumentsContract.Document.COLUMN_SIZE, 0L)
                add(
                    DocumentsContract.Document.COLUMN_MIME_TYPE,
                    DocumentsContract.Document.MIME_TYPE_DIR
                )
                add(DocumentsContract.Document.COLUMN_LAST_MODIFIED, 0L)
                add(DocumentsContract.Document.COLUMN_FLAGS, 0)
            }
            return this
        }
        val path = finalFile.path
        var extraInfo = false
        val name = when {
            dataDir.let { it != null && path == it.path } -> LABEL_DATA_DIR
            deDataDir.let { it != null && path == it.path } -> LABEL_DE_DATA_DIR
            exDataDir.let { it != null && path == it.path } -> LABEL_EX_DATA_DIR
            obbDir.let { it != null && path == it.path } -> LABEL_OBB_DIR
            else -> {
                extraInfo = true
                finalFile.name
            }
        }
        var flags = if (finalFile.isDirectory && finalFile.canWrite())
            DocumentsContract.Document.FLAG_DIR_SUPPORTS_CREATE
        else if (finalFile.isFile && finalFile.canWrite())
            DocumentsContract.Document.FLAG_SUPPORTS_WRITE
        else 0
        if (extraInfo && finalFile.parentFile.let { it != null && it.canWrite() })
            flags = flags or DocumentsContract.Document.FLAG_SUPPORTS_DELETE or
                    DocumentsContract.Document.FLAG_SUPPORTS_RENAME or
                    DocumentsContract.Document.FLAG_SUPPORTS_REMOVE or
                    DocumentsContract.Document.FLAG_SUPPORTS_MOVE
        val row = newRow().apply {
            add(DocumentsContract.Document.COLUMN_DOCUMENT_ID, documentId)
            add(DocumentsContract.Document.COLUMN_DISPLAY_NAME, name)
            add(DocumentsContract.Document.COLUMN_SIZE, finalFile.length())
            add(DocumentsContract.Document.COLUMN_MIME_TYPE, finalFile.mimeType)
            add(DocumentsContract.Document.COLUMN_LAST_MODIFIED, finalFile.lastModified())
            add(DocumentsContract.Document.COLUMN_FLAGS, flags)
            add(COLUMN_MT_PATH, finalFile.absolutePath)
        }
        if (extraInfo) try {
            buildString {
                val lstat = Os.lstat(path)
                append(lstat.st_mode)
                append('|')
                append(lstat.st_uid)
                append('|')
                append(lstat.st_gid)
                if (OsConstants.S_ISLNK(lstat.st_mode)) {
                    append('|')
                    append(Os.readlink(path))
                }
            }.let { row.add(COLUMN_MT_EXTRAS, it) }
        } catch (_: Exception) {
        }
        return this
    }

    companion object {
        private const val LABEL_DATA_DIR = "data"
        private const val LABEL_DE_DATA_DIR = "user_de_data"
        private const val LABEL_EX_DATA_DIR = "android_data"
        private const val LABEL_OBB_DIR = "android_obb"

        private const val COLUMN_MT_PATH = "mt_path"
        private const val COLUMN_MT_EXTRAS = "mt_extras"

        private fun String.appendChild(name: String) =
            if (endsWith("/")) "$this$name" else "$this/$name"

        private val File.mimeType: String
            get() = if (isDirectory) DocumentsContract.Document.MIME_TYPE_DIR
            else extension.takeIf { it.isNotEmpty() }?.let {
                MimeTypeMap.getSingleton().getMimeTypeFromExtension(it.lowercase(Locale.ROOT))
            } ?: "application/octet-stream"
    }
}