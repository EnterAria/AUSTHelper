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
import android.content.Intent
import android.os.Build
import android.os.Bundle
import android.graphics.Color.TRANSPARENT
import androidx.activity.ComponentActivity
import androidx.activity.SystemBarStyle
import androidx.activity.compose.BackHandler
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import androidx.activity.viewModels
import androidx.annotation.StringRes
import androidx.compose.foundation.isSystemInDarkTheme
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.automirrored.outlined.ArrowBack
import androidx.compose.material.icons.automirrored.outlined.EventNote
import androidx.compose.runtime.saveable.rememberSaveableStateHolder
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.platform.LocalConfiguration
import androidx.lifecycle.compose.LifecycleResumeEffect
import kotlinx.coroutines.delay

class MainActivity : ComponentActivity() {
    val model by viewModels<CampusModel>()
    private var destination by mutableStateOf<String?>(null)

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        if (savedInstanceState == null) destination = intent.getStringExtra("destination")
        enableEdgeToEdge(statusBarStyle = SystemBarStyle.auto(TRANSPARENT, TRANSPARENT))
        setContent {
            CampusTheme {
                if (model.ready) {
                    Root(model, destination) { destination = null }
                } else {
                    Surface(Modifier.fillMaxSize()) {
                        Box(contentAlignment = Alignment.Center) { CircularProgressIndicator() }
                    }
                }
            }
        }
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        destination = intent.getStringExtra("destination")
    }
}

@Composable
fun CampusTheme(content: @Composable () -> Unit) {
    val context = LocalContext.current
    val dark = isSystemInDarkTheme()
    val colors = when {
        Build.VERSION.SDK_INT >= 31 -> if (dark) dynamicDarkColorScheme(context) else dynamicLightColorScheme(context)
        dark -> darkColorScheme(
            primary = Color(0xFFA2CDFF), onPrimary = Color(0xFF00325A),
            primaryContainer = Color(0xFF064979), onPrimaryContainer = Color(0xFFD1E6FF),
            secondaryContainer = Color(0xFF34495E), onSecondaryContainer = Color(0xFFD6E5F9),
            tertiaryContainer = Color(0xFF0B504B), onTertiaryContainer = Color(0xFFAAF2E9),
            background = Color(0xFF101418), surface = Color(0xFF101418),
            surfaceContainer = Color(0xFF1E252D), surfaceContainerLow = Color(0xFF191F25)
        )
        else -> lightColorScheme(
            primary = Color(0xFF095A96), onPrimary = Color.White,
            primaryContainer = Color(0xFFD2E6FF), onPrimaryContainer = Color(0xFF002E51),
            secondaryContainer = Color(0xFFD9E5F4), onSecondaryContainer = Color(0xFF23384A),
            tertiaryContainer = Color(0xFFB0F0E6), onTertiaryContainer = Color(0xFF004A42),
            background = Color(0xFFF8F9FF), surface = Color(0xFFF8F9FF),
            surfaceContainer = Color(0xFFECF0F7), surfaceContainerLow = Color(0xFFF1F4FB)
        )
    }
    MaterialTheme(colorScheme = colors, shapes = Shapes(
        medium = RoundedCornerShape(16.dp), large = RoundedCornerShape(24.dp), extraLarge = RoundedCornerShape(32.dp)
    ), content = content)
}

enum class Screen(@get:StringRes val title: Int, val icon: ImageVector) {
    Today(R.string.home, Icons.Outlined.Home),
    Courses(R.string.timetable, Icons.Outlined.CalendarMonth),
    Academic(R.string.study, Icons.Outlined.School),
    Activities(R.string.activities_short, Icons.Outlined.Groups),
    Account(R.string.me, Icons.Outlined.AccountCircle),
    Exams(R.string.exams, Icons.AutoMirrored.Outlined.EventNote),
    Grades(R.string.grades, Icons.Outlined.BarChart),
    Progress(R.string.progress, Icons.Outlined.School),
    Plan(R.string.plan, Icons.Outlined.MenuBook),
    Rooms(R.string.rooms, Icons.Outlined.Apartment),
    Profile(R.string.profile, Icons.Outlined.Badge),
    Record(R.string.record, Icons.Outlined.WorkspacePremium),
    ActivityDetail(R.string.activity_detail, Icons.Outlined.Event)
}

private val tabs = listOf(Screen.Today, Screen.Courses, Screen.Academic, Screen.Activities, Screen.Account)
val LocalNow = compositionLocalOf { System.currentTimeMillis() }

@OptIn(ExperimentalMaterial3Api::class)
@Composable
private fun Root(model: CampusModel, destination: String?, consumed: () -> Unit) {
    val wide = LocalConfiguration.current.screenWidthDp >= 700
    var tab by rememberSaveable { mutableStateOf(Screen.Today) }
    var child by rememberSaveable { mutableStateOf<Screen?>(null) }
    var activityId by rememberSaveable { mutableStateOf("") }
    val screen = child ?: tab
    val largeType = androidx.compose.ui.platform.LocalDensity.current.fontScale > 1.25f
    var listMode by rememberSaveable(largeType) { mutableStateOf(largeType) }
    val state = rememberSaveableStateHolder()
    val snackbar = remember { SnackbarHostState() }
    var now by remember { mutableLongStateOf(System.currentTimeMillis()) }

    fun open(target: Screen) {
        if (target in tabs) {
            tab = target
            child = null
        } else child = target
    }

    LaunchedEffect(destination) {
        when (destination) {
            "courses" -> open(Screen.Courses)
            "exams" -> {
                tab = Screen.Academic
                open(Screen.Exams)
            }
        }
        consumed()
    }
    LifecycleResumeEffect(model) {
        now = System.currentTimeMillis()
        model.refreshIfNeeded()
        onPauseOrDispose { }
    }
    LaunchedEffect(Unit) {
        while (true) {
            delay(30_000)
            now = System.currentTimeMillis()
        }
    }
    LaunchedEffect(model.error) {
        val message = model.error ?: return@LaunchedEffect
        snackbar.showSnackbar(message)
        model.error = null
    }
    BackHandler(child != null || tab != Screen.Today) {
        if (child != null) child = null else tab = Screen.Today
    }

    CompositionLocalProvider(LocalNow provides now) {
        Row(Modifier.fillMaxSize()) {
            if (wide) NavigationRail {
                tabs.forEach { item ->
                    NavigationRailItem(selected = tab == item, onClick = { open(item) },
                        icon = { Icon(item.icon, null) }, label = { Text(stringResource(item.title)) })
                }
            }
            Scaffold(
                modifier = Modifier.weight(1f),
                snackbarHost = { SnackbarHost(snackbar) },
                topBar = {
                    TopAppBar(
                        colors = TopAppBarDefaults.topAppBarColors(containerColor = Color.Transparent),
                        title = {
                            val title = when (screen) {
                                Screen.Today -> R.string.app_name
                                Screen.Courses -> R.string.schedule_title
                                Screen.Activities -> R.string.activities
                                else -> screen.title
                            }
                            Text(stringResource(title), maxLines = 1,
                                overflow = androidx.compose.ui.text.style.TextOverflow.Ellipsis,
                                fontWeight = androidx.compose.ui.text.font.FontWeight.SemiBold)
                        },
                        navigationIcon = {
                            if (child != null) IconButton(onClick = { child = null }) {
                                Icon(Icons.AutoMirrored.Outlined.ArrowBack, stringResource(R.string.back))
                            }
                        },
                        actions = {
                            if (screen == Screen.Courses && model.agenda?.schedule != null) {
                                IconButton(onClick = { listMode = !listMode }) {
                                    Icon(if (listMode) Icons.Outlined.GridView else Icons.Outlined.ViewAgenda,
                                        stringResource(if (listMode) R.string.week_view else R.string.list_view))
                                }
                                CalendarExport(model.agenda?.schedule?.visible.orEmpty(), false)
                            }
                            if (screen == Screen.Activities) ScanButton(model, null, ScanStyle.Icon)
                            if (screen == Screen.Exams) CalendarExport(model.agenda?.exams.orEmpty(), true)
                            if (screen in listOf(Screen.Today, Screen.Courses, Screen.Exams) && model.academic.signedIn) {
                                IconButton(enabled = !model.syncing, onClick = model::refresh) {
                                    Icon(Icons.Outlined.Refresh, stringResource(R.string.refresh))
                                }
                            }
                            if (screen == Screen.Today) IconButton(onClick = { open(Screen.Account) }) {
                                AccountPortrait(model.academic.owner)
                            }
                        }
                    )
                },
                bottomBar = {
                    if (!wide && child == null) NavigationBar {
                        tabs.forEach { item ->
                            NavigationBarItem(selected = tab == item, onClick = { open(item) },
                                icon = { Icon(item.icon, null) }, label = { Text(stringResource(item.title), maxLines = 1) })
                        }
                    }
                }
            ) { insets ->
                Box(Modifier.fillMaxSize().padding(insets).consumeWindowInsets(insets), contentAlignment = Alignment.TopCenter) {
                    Box(Modifier.widthIn(max = if (screen == Screen.Courses) 1150.dp else 760.dp).fillMaxSize()) {
                        val owner = when (screen) {
                            Screen.Activities, Screen.ActivityDetail, Screen.Record -> model.activities.owner
                            else -> model.academic.owner
                        }
                        state.SaveableStateProvider("${screen.name}:$owner") {
                            when (screen) {
                                Screen.Today -> TodayPage(model) { target ->
                                    if (target == Screen.Activities) {
                                        state.removeState("${Screen.Activities.name}:${model.activities.owner}")
                                    }
                                    open(target)
                                }
                                Screen.Courses -> TimetablePage(model, listMode)
                                Screen.Academic -> AcademicPage(model, ::open)
                                Screen.Activities -> ActivitiesPage(model, { open(Screen.Record) }) { id ->
                                    activityId = id
                                    open(Screen.ActivityDetail)
                                }
                                Screen.Account -> AccountPage(model) { open(Screen.Profile) }
                                Screen.Exams -> ExamsPage(model)
                                Screen.Grades -> GradesPage(model)
                                Screen.Progress, Screen.Plan -> PlanPage(model, screen == Screen.Progress)
                                Screen.Rooms -> RoomsPage(model)
                                Screen.Profile -> ProfilePage(model)
                                Screen.Record -> RecordPage(model)
                                Screen.ActivityDetail -> key(activityId) { ActivityDetailPage(model, activityId) }
                            }
                        }
                        if (model.syncing && screen in listOf(Screen.Today, Screen.Courses, Screen.Exams)) {
                            LinearProgressIndicator(Modifier.fillMaxWidth())
                        }
                    }
                }
            }
        }
    }
    model.loginService?.let { service -> key(service) { LoginSheet(model, service) } }
}
