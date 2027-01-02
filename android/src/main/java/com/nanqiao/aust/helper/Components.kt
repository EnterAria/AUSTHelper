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
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.annotation.StringRes
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.automirrored.outlined.KeyboardArrowRight
import androidx.compose.material.icons.automirrored.outlined.Login
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import java.text.NumberFormat
import java.time.Instant
import java.time.LocalDate
import java.time.format.DateTimeFormatter

fun Number.compact(): String = NumberFormat.getNumberInstance().apply { maximumFractionDigits = 2 }.format(this)
fun campusDay(now: Long): LocalDate = Instant.ofEpochMilli(now).atZone(campusZone).toLocalDate()
fun LocalDate.label(): String = format(DateTimeFormatter.ofPattern(
    if (java.util.Locale.getDefault().language == "zh") "M月d日 · EEE" else "MMM d · EEE"
))

@Composable
fun Page(spacing: Dp = 14.dp, content: @Composable ColumnScope.() -> Unit) {
    Column(Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(horizontal = 18.dp, vertical = 10.dp),
        verticalArrangement = Arrangement.spacedBy(spacing)) {
        content()
        Spacer(Modifier.height(12.dp))
    }
}

@Composable
fun SectionTitle(@StringRes title: Int) {
    Text(stringResource(title), style = MaterialTheme.typography.titleMedium,
        fontWeight = FontWeight.SemiBold, modifier = Modifier.padding(top = 4.dp))
}

@Composable
fun Subtle(value: String, modifier: Modifier = Modifier) {
    if (value.isNotEmpty()) Text(value, modifier, style = MaterialTheme.typography.bodyMedium,
        color = MaterialTheme.colorScheme.onSurfaceVariant)
}

@Composable
fun Status(text: String, retry: (() -> Unit)? = null) {
    Surface(shape = MaterialTheme.shapes.medium, color = if (retry == null) MaterialTheme.colorScheme.surfaceContainerLow
        else MaterialTheme.colorScheme.errorContainer) {
        Row(Modifier.fillMaxWidth().padding(16.dp), verticalAlignment = Alignment.CenterVertically) {
            Text(text, Modifier.weight(1f), style = MaterialTheme.typography.bodyMedium)
            if (retry != null) TextButton(onClick = retry) { Text(stringResource(R.string.retry)) }
        }
    }
}

@Composable
fun LinkRow(icon: ImageVector, @StringRes title: Int, subtitle: String = "", onClick: () -> Unit) {
    Surface(onClick = onClick, shape = MaterialTheme.shapes.medium, color = MaterialTheme.colorScheme.surfaceContainerLow) {
        Row(Modifier.fillMaxWidth().padding(16.dp), verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(14.dp)) {
            Surface(color = MaterialTheme.colorScheme.secondaryContainer, shape = CircleShape) {
                Icon(icon, null, Modifier.padding(10.dp))
            }
            Column(Modifier.weight(1f)) {
                Text(stringResource(title), style = MaterialTheme.typography.titleMedium)
                Subtle(subtitle)
            }
            Icon(Icons.AutoMirrored.Outlined.KeyboardArrowRight, null)
        }
    }
}

@Composable
fun AccountGate(model: CampusModel, service: Service) {
    val academic = service == Service.Academic
    val colors = MaterialTheme.colorScheme
    Column(Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(24.dp),
        horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = Arrangement.spacedBy(14.dp, Alignment.CenterVertically)) {
        Surface(shape = MaterialTheme.shapes.large, color = colors.primaryContainer) {
            Icon(if (academic) Screen.Academic.icon else Screen.Activities.icon, null,
                Modifier.padding(18.dp).size(36.dp), tint = colors.onPrimaryContainer)
        }
        Text(stringResource(if (academic) R.string.login_academic else R.string.login_activities),
            style = MaterialTheme.typography.headlineSmall, fontWeight = FontWeight.Bold, textAlign = TextAlign.Center)
        Text(stringResource(if (academic) R.string.academic_hint else R.string.activities_hint),
            Modifier.widthIn(max = 320.dp), style = MaterialTheme.typography.bodyLarge,
            color = colors.onSurfaceVariant, textAlign = TextAlign.Center)
        Button(onClick = { model.loginService = service }, Modifier.widthIn(min = 130.dp).heightIn(min = 48.dp)) {
            Text(stringResource(R.string.login))
        }
    }
}

@Composable
fun LoginPrompt(model: CampusModel, service: Service = Service.Academic) {
    LinkRow(Icons.AutoMirrored.Outlined.Login, if (service == Service.Academic) R.string.login_academic else R.string.login_activities,
        stringResource(if (service == Service.Academic) R.string.academic_hint else R.string.activities_hint)) {
        model.loginService = service
    }
}

@Composable
fun <T : Any> Load(model: CampusModel, key: Any, service: Service = Service.Academic,
                   guest: Boolean = false, fetch: suspend () -> T, content: @Composable (T) -> Unit) {
    val owner = model.account(service)
    if (!guest && !owner.signedIn) {
        LoginPrompt(model, service)
        return
    }
    val context = LocalContext.current
    var revision by remember { mutableIntStateOf(0) }
    var failure by remember(key, revision) { mutableStateOf<String?>(null) }
    var result by remember(key, revision) { mutableStateOf<T?>(null) }
    LaunchedEffect(key, revision, owner.owner) {
        try {
            result = fetch()
        } catch (e: Exception) {
            failure = context.describe(e)
        }
    }
    val data = result
    if (data != null) content(data)
    else if (failure != null) Status(failure.orEmpty()) { revision++ }
    else LinearProgressIndicator(Modifier.fillMaxWidth())
}

@Composable
fun <T> Picker(
    label: String, selected: T, choices: List<T>, describe: (T) -> String,
    centerLabel: Boolean = false, onSelect: (T) -> Unit
) {
    var expanded by remember { mutableStateOf(false) }
    Box {
        OutlinedButton(onClick = { expanded = true }) {
            val text = listOf(label, describe(selected)).filter(String::isNotBlank).joinToString(" · ")
            if (centerLabel) {
                Box(contentAlignment = Alignment.CenterEnd) {
                    Text(text, Modifier.padding(horizontal = 20.dp), textAlign = TextAlign.Center, maxLines = 2)
                    Icon(Icons.Outlined.ArrowDropDown, null, Modifier.size(20.dp))
                }
            } else {
                Text(text, maxLines = 2)
                Icon(Icons.Outlined.ArrowDropDown, null)
            }
        }
        DropdownMenu(expanded = expanded, onDismissRequest = { expanded = false }) {
            choices.forEach {
                DropdownMenuItem(text = { Text(describe(it)) }, onClick = { expanded = false; onSelect(it) })
            }
        }
    }
}

@Composable
fun SearchField(@StringRes hint: Int, value: String, change: (String) -> Unit) {
    OutlinedTextField(value, change, Modifier.fillMaxWidth(), singleLine = true, label = { Text(stringResource(hint)) },
        shape = MaterialTheme.shapes.large, leadingIcon = { Icon(Icons.Outlined.Search, null) },
        trailingIcon = {
            if (value.isNotBlank()) IconButton(onClick = { change("") }) {
                Icon(Icons.Outlined.Close, stringResource(R.string.clear))
            }
        })
}
