package com.nanqiao.aust.helper

import androidx.compose.foundation.layout.*
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.outlined.*
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.unit.dp
import android.graphics.BitmapFactory
import android.net.Uri
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.PickVisualMediaRequest
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.text.KeyboardActions
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.foundation.verticalScroll
import androidx.compose.ui.draw.clip
import androidx.compose.ui.focus.FocusDirection
import androidx.compose.ui.platform.LocalFocusManager
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.text.input.PasswordVisualTransformation
import java.io.File
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext

private val keyPattern = Regex("""(?m)^\s*export\s+const\s+MOBILE_JW_DEFAULT_SECRET\s*(?::\s*string)?\s*=\s*['"]([^'"\r\n]+)['"]""")

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun LoginSheet(model: CampusModel, service: Service) {
    val context = LocalContext.current
    val account = model.account(service)
    val scope = rememberCoroutineScope()
    var user by remember { mutableStateOf(account.session?.account.orEmpty()) }
    var password by remember { mutableStateOf("") }
    var key by remember { mutableStateOf("") }
    var showKey by remember { mutableStateOf(!account.hasKey) }
    var rememberPassword by remember { mutableStateOf(account.session?.password != null) }
    var working by remember { mutableStateOf(false) }
    var error by remember { mutableStateOf<String?>(null) }
    val focus = LocalFocusManager.current
    val needsKey = account.allowsKeyEntry && !account.hasKey
    val canSubmit = user.isNotBlank() && password.isNotEmpty() && (!needsKey || key.isNotBlank())
    fun submit() {
        if (working || !canSubmit) return
        working = true
        error = null
        focus.clearFocus()
        scope.launch {
            try {
                model.signIn(service, user, password, rememberPassword, key)
                key = ""
                password = ""
            } catch (e: Exception) {
                error = context.describe(e)
            } finally {
                working = false
            }
        }
    }

    val picker = rememberLauncherForActivityResult(ActivityResultContracts.OpenDocument()) { uri ->
        if (uri == null) return@rememberLauncherForActivityResult
        scope.launch {
            try {
                key = withContext(Dispatchers.IO) {
                    val buffer = CharArray(16384)
                    val input = context.contentResolver.openInputStream(uri) ?: throw CampusError(R.string.missing_key)
                    val size = input.bufferedReader().use { reader ->
                        var read = 0
                        while (read < buffer.size) {
                            val count = reader.read(buffer, read, buffer.size - read)
                            if (count < 0) break
                            read += count
                        }
                        read
                    }
                    require(size < buffer.size)
                    requireNotNull(keyPattern.find(String(buffer, 0, size))?.groupValues?.get(1)?.trim()?.ifEmpty { null })
                }
                error = null
            } catch (_: Exception) {
                error = context.getString(R.string.file_error)
            }
        }
    }
    val state = rememberModalBottomSheetState(skipPartiallyExpanded = true, confirmValueChange = { !working })
    ModalBottomSheet(onDismissRequest = { if (!working) model.loginService = null }, sheetState = state) {
        Column(Modifier.fillMaxWidth().imePadding().verticalScroll(rememberScrollState())
            .padding(start = 24.dp, end = 24.dp, bottom = 24.dp), verticalArrangement = Arrangement.spacedBy(12.dp)) {
            Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(16.dp)) {
                Image(painterResource(R.drawable.seal), null, Modifier.size(54.dp).background(Color.White, CircleShape))
                Column {
                    Text(stringResource(service.label), style = MaterialTheme.typography.headlineSmall)
                    Subtle(stringResource(R.string.university))
                }
            }
            OutlinedTextField(user, { user = it }, Modifier.fillMaxWidth(), singleLine = true, enabled = !working,
                keyboardOptions = KeyboardOptions(imeAction = ImeAction.Next),
                label = { Text(stringResource(R.string.student_id)) })
            OutlinedTextField(password, { password = it }, Modifier.fillMaxWidth(), singleLine = true, enabled = !working,
                keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Password,
                    imeAction = if (account.allowsKeyEntry && showKey) ImeAction.Next else ImeAction.Go),
                keyboardActions = KeyboardActions(onNext = { focus.moveFocus(FocusDirection.Next) }, onGo = { submit() }),
                visualTransformation = PasswordVisualTransformation(),
                label = { Text(stringResource(if (service == Service.Academic) R.string.academic_password else R.string.activity_password)) })
            if (account.allowsKeyEntry) {
                if (showKey) {
                    OutlinedTextField(key, { key = it }, Modifier.fillMaxWidth(), singleLine = true, enabled = !working,
                        keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Password, imeAction = ImeAction.Go),
                        keyboardActions = KeyboardActions(onGo = { submit() }),
                        visualTransformation = PasswordVisualTransformation(), label = { Text(stringResource(R.string.api_key)) })
                    TextButton(onClick = { picker.launch(arrayOf("*/*")) }, enabled = !working) {
                        Icon(Icons.Outlined.FileOpen, null)
                        Spacer(Modifier.width(8.dp))
                        Text(stringResource(R.string.import_key))
                    }
                    if (needsKey) Subtle(stringResource(R.string.key_hint))
                } else TextButton(onClick = { showKey = true }, enabled = !working) {
                    Text(stringResource(R.string.update_key))
                }
            }
            Row(verticalAlignment = Alignment.CenterVertically) {
                Text(stringResource(R.string.auto_login), Modifier.weight(1f))
                Switch(rememberPassword, { rememberPassword = it }, enabled = !working)
            }
            Subtle(stringResource(R.string.auto_hint))
            error?.let { Text(it, color = MaterialTheme.colorScheme.error) }
            Button(onClick = { submit() }, Modifier.fillMaxWidth().heightIn(min = 54.dp),
                enabled = !working && canSubmit) {
                if (working) CircularProgressIndicator(Modifier.size(20.dp), strokeWidth = 2.dp)
                else Text(stringResource(R.string.login))
            }
        }
    }
}

@Composable
fun AccountPortrait(owner: String?) {
    val context = LocalContext.current
    val file = File(context.noBackupFilesDir, "portrait-$owner.jpg")
    val image = remember(owner) { if (owner != null && file.exists()) BitmapFactory.decodeFile(file.path) else null }
    val modifier = Modifier.size(32.dp).clip(CircleShape).background(Color.White)
    val label = stringResource(R.string.accounts)
    if (image != null) Image(image.asImageBitmap(), label, modifier, contentScale = ContentScale.Crop)
    else Image(painterResource(R.drawable.seal), label, modifier)
}

@Composable
private fun Avatar(model: CampusModel, owner: String) {
    val context = LocalContext.current
    val file = File(context.noBackupFilesDir, "portrait-$owner.jpg")
    var bitmap by remember(owner) { mutableStateOf(if (file.exists()) BitmapFactory.decodeFile(file.path) else null) }
    val scope = rememberCoroutineScope()
    val picker = rememberLauncherForActivityResult(ActivityResultContracts.PickVisualMedia()) { uri: Uri? ->
        if (uri == null) return@rememberLauncherForActivityResult
        scope.launch {
            bitmap = withContext(Dispatchers.IO) {
                runCatching {
                    val bounds = BitmapFactory.Options().apply { inJustDecodeBounds = true }
                    context.contentResolver.openInputStream(uri)?.use { BitmapFactory.decodeStream(it, null, bounds) }
                    val options = BitmapFactory.Options().apply {
                        inSampleSize = (maxOf(bounds.outWidth, bounds.outHeight) / 400).coerceAtLeast(1)
                    }
                    val image = requireNotNull(context.contentResolver.openInputStream(uri)?.use {
                        BitmapFactory.decodeStream(it, null, options)
                    })
                    image
                }.getOrNull()
            }
            val image = bitmap ?: return@launch
            if (model.academic.owner == owner) model.saveAvatar(owner, image)
        }
    }
    val modifier = Modifier.size(64.dp).clip(CircleShape).background(Color.White)
        .clickable { picker.launch(PickVisualMediaRequest(ActivityResultContracts.PickVisualMedia.ImageOnly)) }
    val photo = bitmap
    if (photo != null) Image(photo.asImageBitmap(), stringResource(R.string.avatar), modifier, contentScale = ContentScale.Crop)
    else Image(painterResource(R.drawable.seal), stringResource(R.string.avatar), modifier)
}

@Composable
fun AccountPage(model: CampusModel, profile: () -> Unit) {
    var confirming by remember { mutableStateOf<Service?>(null) }
    Page {
        for (service in Service.entries) {
            val account = model.account(service)
            val session = account.session
            SectionTitle(service.label)
            if (session == null) {
                CampusGroup {
                    val academic = service == Service.Academic
                    CampusRow(if (academic) Screen.Academic.icon else Screen.Activities.icon,
                        if (academic) Screen.Academic else Screen.Activities,
                        stringResource(if (academic) R.string.login_academic else R.string.login_activities)) {
                        model.loginService = service
                    }
                }
                continue
            }
            Surface(shape = MaterialTheme.shapes.large, color = MaterialTheme.colorScheme.surfaceContainer) {
                Column(Modifier.padding(18.dp), verticalArrangement = Arrangement.spacedBy(12.dp)) {
                    Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(16.dp)) {
                        if (service == Service.Academic) Avatar(model, session.owner)
                        Column(Modifier.weight(1f)) {
                            Text(session.name.ifEmpty { session.account }, style = MaterialTheme.typography.titleLarge)
                            Subtle(listOf(session.college, session.account).filter { it.isNotEmpty() }.joinToString(" · "))
                        }
                    }
                    if (account.expired) Subtle(stringResource(R.string.expired))
                    Row(verticalAlignment = Alignment.CenterVertically) {
                        Text(stringResource(R.string.auto_login), Modifier.weight(1f))
                        Switch(session.password != null, { enabled ->
                            if (enabled) model.loginService = service else model.disableAutoLogin(service)
                        })
                    }
                    Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween) {
                        FilledTonalButton(onClick = { model.loginService = service }) { Text(stringResource(R.string.relogin)) }
                        TextButton(onClick = { confirming = service }) { Text(stringResource(R.string.logout)) }
                    }
                }
            }
            if (service == Service.Academic) LinkRow(Screen.Profile.icon, R.string.profile, onClick = profile)
        }
        SectionTitle(R.string.application)
        CampusGroup {
            val context = LocalContext.current
            val language = android.os.Build.VERSION.SDK_INT >= 33
            val action = if (language) android.provider.Settings.ACTION_APP_LOCALE_SETTINGS
                else android.provider.Settings.ACTION_APPLICATION_DETAILS_SETTINGS
            val intent = android.content.Intent(action, Uri.parse("package:" + context.packageName))
            if (intent.resolveActivity(context.packageManager) != null) {
                CampusRow(Icons.Outlined.Language, Screen.Account,
                    stringResource(if (language) R.string.language else R.string.settings)) {
                    context.startActivity(intent)
                }
            }
            Subtle(stringResource(R.string.version), Modifier.padding(16.dp))
        }
    }
    confirming?.let { service ->
        AlertDialog(onDismissRequest = { confirming = null },
            title = { Text(stringResource(R.string.logout)) },
            text = { Text(stringResource(if (service == Service.Academic) R.string.clear_academic else R.string.clear_activities)) },
            confirmButton = { TextButton(onClick = { confirming = null; model.signOut(service) }) { Text(stringResource(R.string.logout)) } },
            dismissButton = { TextButton(onClick = { confirming = null }) { Text(stringResource(R.string.cancel)) } })
    }
}
