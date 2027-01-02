package com.nanqiao.aust.helper

import android.app.Application
import android.content.Context
import android.graphics.Bitmap
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.lifecycle.AndroidViewModel
import androidx.lifecycle.viewModelScope
import java.io.IOException
import java.io.File
import java.io.FileNotFoundException
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.coroutineScope
import kotlinx.coroutines.currentCoroutineContext
import kotlinx.coroutines.ensureActive
import kotlinx.coroutines.isActive
import kotlinx.coroutines.launch
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import kotlinx.coroutines.withContext

fun Context.describe(failure: Exception): String = when (failure) {
    is CancellationException -> throw failure
    is CampusError -> getString(failure.resource)
    is Expired -> getString(R.string.expired)
    is Rejected -> failure.reason.ifBlank { getString(R.string.service_error) }
    is IOException -> getString(R.string.network_error)
    else -> getString(R.string.data_error)
}

private fun login(service: Service, user: String, password: String, key: String) = when (service) {
    Service.Academic -> MobileApi.login(user, password, key)
    Service.Activities -> ActivityApi("").login(user, password)
}

private fun Context.academicKey(): String = try {
    assets.open("aust-jw.txt").bufferedReader().use { it.readText().trim() }
} catch (_: FileNotFoundException) {
    ""
}

class Account(val service: Service, private val vault: Vault, private val bundledKey: String = "") {
    private var data by mutableStateOf(AccountData())
    private var revision = 0L
    private val renewal = Mutex()
    var expired by mutableStateOf(false)
        private set
    val session get() = data.session
    val owner get() = session?.owner
    val signedIn get() = session != null && !expired
    val hasKey get() = data.loginKey.isNotEmpty()
    val allowsKeyEntry get() = service == Service.Academic && bundledKey.isEmpty()

    suspend fun restore() {
        data = withContext(Dispatchers.IO) { vault.account(service) }
    }

    private suspend fun store(value: AccountData) {
        try {
            withContext(Dispatchers.IO) { vault.save(service, value) }
        } catch (e: Exception) {
            if (e is CancellationException) throw e
            throw CampusError(R.string.storage_error)
        }
        data = value
    }

    suspend fun signIn(user: String, password: String, remember: Boolean, inputKey: String) {
        val expected = ++revision
        val key = if (allowsKeyEntry) inputKey.trim().ifEmpty { data.loginKey } else ""
        val fresh = withContext(Dispatchers.IO) { login(service, user, password, bundledKey.ifEmpty { key }) }
        renewal.withLock {
            if (revision != expected) throw CancellationException()
            val owner = session?.takeIf { it.account == user }?.owner ?: fresh.owner
            store(AccountData(fresh.copy(owner = owner, password = password.takeIf { remember }), key))
            expired = false
        }
    }

    suspend fun forgetPassword() = renewal.withLock {
        revision++
        store(data.copy(session = session?.copy(password = null)))
    }

    suspend fun signOut() = renewal.withLock {
        revision++
        store(AccountData())
        expired = false
    }

    private suspend fun renew(old: Session, expected: Long): Session = renewal.withLock {
        if (revision != expected) throw CancellationException()
        val current = session ?: throw Expired()
        if (current.token != old.token) return@withLock current
        val password = current.password
        if (password == null || expired) {
            expired = true
            throw Expired()
        }
        try {
            val key = bundledKey.ifEmpty { data.loginKey }
            val next = withContext(Dispatchers.IO) { login(service, current.account, password, key) }
                .copy(owner = current.owner, password = password)
            if (revision != expected) throw CancellationException()
            store(data.copy(session = next))
            next
        } catch (rejection: Rejected) {
            expired = true
            throw rejection
        }
    }

    suspend fun <T> request(operation: suspend (Session) -> T): T {
        val original = session?.takeUnless { expired } ?: throw Expired()
        val expected = revision
        val result = try {
            withContext(Dispatchers.IO) { operation(original) }
        } catch (failure: Exception) {
            if (expected != revision || failure is CancellationException) throw CancellationException()
            // Only a confirmed expired login permits one retry, including for registration actions.
            val needsLogin = failure is Expired || (service == Service.Academic && failure is Rejected &&
                withContext(Dispatchers.IO) { runCatching { MobileApi(original).valid() }.getOrNull() == false })
            if (!needsLogin) throw failure
            val current = renew(original, expected)
            withContext(Dispatchers.IO) { operation(current) }
        }
        if (expected != revision) throw CancellationException()
        return result
    }
}

class CampusModel(private val app: Application) : AndroidViewModel(app) {
    private val vault = Vault(app)
    val academic = Account(Service.Academic, vault, app.academicKey())
    val activities = Account(Service.Activities, vault)
    var ready by mutableStateOf(false)
        private set
    var agenda by mutableStateOf<Agenda?>(null)
        private set
    var error by mutableStateOf<String?>(null)
    var loginService by mutableStateOf<Service?>(null)
    var syncing by mutableStateOf(false)
        private set
    var scheduleError by mutableStateOf<String?>(null)
        private set
    var examError by mutableStateOf<String?>(null)
        private set
    var activityRevision by mutableStateOf(0)
    private var sync: Job? = null
    private val cacheLock = Mutex()
    private val avatarLock = Mutex()

    init {
        viewModelScope.launch {
            for (account in listOf(academic, activities)) {
                try {
                    account.restore()
                } catch (e: Exception) {
                    error = app.getString(R.string.storage_error)
                }
            }
            try {
                agenda = withContext(Dispatchers.IO) { vault.agenda(academic.owner) }
            } catch (e: Exception) {
                error = app.getString(R.string.storage_error)
            }
            ready = true
            refreshIfNeeded()
        }
    }

    fun account(service: Service) = if (service == Service.Academic) academic else activities

    suspend fun <T> academicRequest(operation: suspend (MobileApi) -> T): T =
        academic.request { operation(MobileApi(it)) }

    suspend fun <T> activityRequest(guest: Boolean = false, operation: (ActivityApi) -> T): T =
        if (!activities.signedIn && guest) withContext(Dispatchers.IO) { operation(ActivityApi("")) }
        else activities.request { operation(ActivityApi(it.token)) }

    suspend fun signIn(service: Service, name: String, password: String, remember: Boolean, key: String) {
        val previous = academic.owner
        account(service).signIn(name.trim(), password, remember, key)
        if (service == Service.Academic) {
            stopSync()
            if (previous != null && previous != academic.owner) saveAvatar(previous, null)
            if (agenda?.owner != academic.owner) changeAgenda(null)
            refresh()
        } else activityRevision++
        loginService = null
    }

    fun signOut(service: Service) = viewModelScope.launch {
        try {
            val previous = academic.owner
            account(service).signOut()
            if (service == Service.Academic) {
                stopSync()
                changeAgenda(null)
                if (previous != null) saveAvatar(previous, null)
            } else activityRevision++
        } catch (e: Exception) {
            error = app.describe(e)
        }
    }

    fun saveAvatar(owner: String, image: Bitmap?) = viewModelScope.launch {
        avatarLock.withLock {
            if (image != null && academic.owner != owner) return@withLock
            try {
                withContext(Dispatchers.IO) {
                    val file = File(app.noBackupFilesDir, "portrait-$owner.jpg")
                    if (image == null) file.delete()
                    else file.outputStream().use { image.compress(Bitmap.CompressFormat.JPEG, 85, it) }
                }
            } catch (_: IOException) {
                error = app.getString(R.string.storage_error)
            }
        }
    }

    fun disableAutoLogin(service: Service) = viewModelScope.launch {
        try {
            account(service).forgetPassword()
        } catch (e: Exception) {
            error = app.describe(e)
        }
    }

    private fun stopSync() {
        sync?.cancel()
        syncing = false
        scheduleError = null
        examError = null
    }

    private suspend fun changeAgenda(value: Agenda?) {
        currentCoroutineContext().ensureActive()
        agenda = value
        cacheLock.withLock {
            val latest = agenda
            try {
                withContext(Dispatchers.IO) {
                    vault.saveAgenda(latest)
                    AgendaWidget.updateAll(app, latest)
                }
            } catch (e: Exception) {
                if (e is CancellationException) throw e
                error = app.getString(R.string.storage_error)
            }
        }
    }

    fun toggleIgnored(event: StudyEvent) = viewModelScope.launch {
        val current = agenda ?: return@launch
        val schedule = current.schedule ?: return@launch
        val ignored = schedule.ignored.toMutableSet()
        if (!ignored.add(event.series)) ignored.remove(event.series)
        changeAgenda(current.copy(schedule = schedule.copy(ignored = ignored)))
    }

    fun refreshIfNeeded() {
        val current = agenda
        val oldest = minOf(current?.coursesUpdated ?: 0L, current?.examsUpdated ?: 0L)
        if (ready && System.currentTimeMillis() - oldest !in 0L until 1_800_000L) refresh()
    }

    fun refresh() {
        val owner = academic.owner ?: return
        if (!academic.signedIn || syncing) return
        syncing = true
        scheduleError = null
        examError = null
        sync = viewModelScope.launch {
            try {
                val term = academicRequest { it.semester() }
                coroutineScope {
                    launch {
                        try {
                            val table = academicRequest { it.schedule(term) }
                            val previous = agenda ?: Agenda(owner)
                            val ignored = previous.schedule?.takeIf { it.term.id == term.id }?.ignored.orEmpty()
                            changeAgenda(previous.copy(schedule = table.copy(ignored = ignored), coursesUpdated = System.currentTimeMillis()))
                        } catch (e: Exception) {
                            scheduleError = app.describe(e)
                        }
                    }
                    launch {
                        try {
                            val exams = academicRequest { it.exams(term) }
                            val previous = agenda ?: Agenda(owner)
                            changeAgenda(previous.copy(exams = exams, examTerm = term.id, examsUpdated = System.currentTimeMillis()))
                        } catch (e: Exception) {
                            examError = app.describe(e)
                        }
                    }
                }
            } catch (e: Exception) {
                scheduleError = app.describe(e)
                examError = scheduleError
            } finally {
                if (isActive) syncing = false
            }
        }
    }
}
