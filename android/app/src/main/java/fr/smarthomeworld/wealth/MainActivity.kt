package fr.smarthomeworld.wealth

import android.Manifest
import android.os.Build
import android.os.Bundle
import androidx.activity.compose.BackHandler
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import androidx.biometric.BiometricManager
import androidx.biometric.BiometricPrompt
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.KeyboardArrowRight
import androidx.compose.material.icons.filled.AccountBalance
import androidx.compose.material.icons.filled.Check
import androidx.compose.material.icons.filled.Person
import androidx.compose.material.icons.filled.PieChart
import androidx.compose.material.icons.filled.Insights
import androidx.compose.material.icons.filled.Refresh
import androidx.compose.material.icons.filled.Settings
import androidx.compose.material.icons.filled.Style
import androidx.compose.material.icons.filled.ShowChart
import androidx.compose.material.icons.filled.SwapVert
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.unit.dp
import androidx.core.content.ContextCompat
import androidx.fragment.app.FragmentActivity
import androidx.lifecycle.compose.LifecycleResumeEffect
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import androidx.lifecycle.viewmodel.compose.viewModel
import fr.smarthomeworld.wealth.data.Account
import fr.smarthomeworld.wealth.data.Person
import fr.smarthomeworld.wealth.ui.*

class MainActivity : FragmentActivity() {

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        enableEdgeToEdge()
        // The home-screen shortcut asks for the triage straight away.
        val start = if (intent?.action == TRIAGE_ACTION) Tab.Triage else Tab.Overview
        setContent {
            WealthTheme {
                val vm: MainViewModel = viewModel()
                App(vm, ::askFingerprint, start)
            }
        }
    }

    /** The phone's own lock, used as this app's. Anything the phone
     *  accepts to unlock itself is accepted here — a fingerprint, a
     *  face, or the PIN when neither is set up. */
    private fun askFingerprint(onOk: () -> Unit) {
        val can = BiometricManager.from(this).canAuthenticate(
            BiometricManager.Authenticators.BIOMETRIC_WEAK or BiometricManager.Authenticators.DEVICE_CREDENTIAL)
        if (can != BiometricManager.BIOMETRIC_SUCCESS) { onOk(); return }
        val prompt = BiometricPrompt(this, ContextCompat.getMainExecutor(this),
            object : BiometricPrompt.AuthenticationCallback() {
                override fun onAuthenticationSucceeded(result: BiometricPrompt.AuthenticationResult) = onOk()
            })
        prompt.authenticate(
            BiometricPrompt.PromptInfo.Builder()
                .setTitle(getString(R.string.dashboard_name))
                .setSubtitle(getString(R.string.unlock_prompt))
                .setAllowedAuthenticators(
                    BiometricManager.Authenticators.BIOMETRIC_WEAK or BiometricManager.Authenticators.DEVICE_CREDENTIAL)
                .build())
    }
}

private enum class Tab { Overview, Portfolio, Triage, Cashflow, Transactions, Settings, Categories, Sync }

/** What the shortcut sends; an explicit component, so no filter is
 *  needed for it. */
const val TRIAGE_ACTION = "fr.smarthomeworld.wealth.action.TRIAGE"

@OptIn(ExperimentalMaterial3Api::class)
@Composable
private fun App(vm: MainViewModel, unlock: (() -> Unit) -> Unit, start: Tab = Tab.Overview) {
    val state by vm.state.collectAsStateWithLifecycle()
    val txns by vm.txns.collectAsStateWithLifecycle()
    val triage by vm.triage.collectAsStateWithLifecycle()
    val portfolio by vm.portfolio.collectAsStateWithLifecycle()
    val line by vm.line.collectAsStateWithLifecycle()
    val cashflow by vm.cashflow.collectAsStateWithLifecycle()
    val categories by vm.categories.collectAsStateWithLifecycle()
    val edit by vm.edit.collectAsStateWithLifecycle()
    val sync by vm.sync.collectAsStateWithLifecycle()
    var tab by rememberSaveable { mutableStateOf(start) }
    LaunchedEffect(start) { if (start == Tab.Triage) vm.loadTriage(owning = false) }
    var account by remember { mutableStateOf<Account?>(null) }
    // Set when a Cash Flow line was tapped: the list then says which
    // figure it is the rows behind, and the search stays inside it.
    var categoryFilter by rememberSaveable { mutableStateOf<String?>(null) }
    var categoryTitle by rememberSaveable { mutableStateOf("") }

    if (!state.paired) {
        PairScreen(state.pairing, state.error) { url, code -> vm.pair(url, code) }
        return
    }
    if (state.locked) {
        LockScreen { unlock { vm.unlock() } }
        return
    }
    // The category list is a page under Settings; back goes there.
    BackHandler(enabled = tab == Tab.Categories) { tab = Tab.Settings }
    // The bank sync is opened from Settings and from the overview; back
    // goes to whichever it was.
    var syncFrom by rememberSaveable { mutableStateOf(Tab.Settings) }
    BackHandler(enabled = tab == Tab.Sync) { tab = syncFrom }
    // Each time the page comes to the front, the return from the bank's
    // login in the browser included.
    if (tab == Tab.Sync) LifecycleResumeEffect(Unit) {
        vm.loadSync()
        onPauseOrDispose { }
    }
    // A row's page wants the labels and the choices; ask once, when the
    // first page is opened, and keep them.
    val needCategories = { if (categories.list.isEmpty() && !categories.loading) vm.loadCategories() }

    Scaffold(
        topBar = {
            TopAppBar(
                title = {
                    val heading = when (tab) {
                        Tab.Overview -> stringResource(R.string.tab_overview)
                        Tab.Portfolio -> stringResource(R.string.tab_portfolio)
                        Tab.Triage -> stringResource(R.string.tab_triage)
                        Tab.Cashflow -> stringResource(R.string.tab_cashflow)
                        Tab.Transactions -> stringResource(R.string.tab_transactions)
                        Tab.Settings -> stringResource(R.string.tab_settings)
                        Tab.Categories -> stringResource(R.string.categories_title)
                        Tab.Sync -> stringResource(R.string.sync_title)
                    }
                    Text(account?.name ?: heading)
                },
                actions = {
                    // Whose picture, as the dashboard's own switch has it:
                    // everyone, or one person's accounts. Hidden on a
                    // dashboard that knows nobody (or is too old to say).
                    if (state.people.isNotEmpty()) {
                        PersonSwitch(state.people, state.person, state.personName) { vm.setPerson(it) }
                    }
                    // Two refreshes, and the difference matters: the
                    // left one re-reads what the dashboard already
                    // knows, the right one makes it fetch quotes and
                    // exchange rates. Neither talks to a bank — that is
                    // the bank sync, on a page of its own (Settings).
                    IconButton(onClick = { vm.refreshMarket() }, enabled = !state.pricing) {
                        if (state.pricing) {
                            CircularProgressIndicator(Modifier.size(20.dp), strokeWidth = 2.dp)
                        } else {
                            Icon(Icons.Default.ShowChart, contentDescription = stringResource(R.string.refresh_quotes))
                        }
                    }
                    IconButton(onClick = { vm.refresh() }) {
                        Icon(Icons.Default.Refresh, contentDescription = stringResource(R.string.refresh))
                    }
                },
            )
        },
        bottomBar = {
            NavigationBar {
                NavigationBarItem(
                    selected = tab == Tab.Overview && account == null,
                    onClick = { tab = Tab.Overview; account = null },
                    icon = { Icon(Icons.Default.Insights, null) }, label = { Text(stringResource(R.string.tab_overview)) })
                NavigationBarItem(
                    selected = tab == Tab.Portfolio,
                    onClick = { tab = Tab.Portfolio; account = null; vm.loadPortfolio() },
                    icon = { Icon(Icons.Default.PieChart, null) }, label = { Text(stringResource(R.string.tab_portfolio)) })
                NavigationBarItem(
                    selected = tab == Tab.Triage,
                    onClick = { tab = Tab.Triage; account = null; vm.loadTriage(owning = false) },
                    icon = {
                        val queue = (state.snapshot?.waiting?.uncategorised ?: 0) + triage.waiting
                        BadgedBox(badge = { if (queue > 0) Badge { Text(queue.coerceAtMost(99).toString()) } }) {
                            Icon(Icons.Default.Style, null)
                        }
                    },
                    label = { Text(stringResource(R.string.tab_triage)) })
                NavigationBarItem(
                    selected = tab == Tab.Cashflow || tab == Tab.Transactions,
                    onClick = { tab = Tab.Cashflow; account = null; vm.loadCashflow() },
                    icon = { Icon(Icons.Default.SwapVert, null) }, label = { Text(stringResource(R.string.tab_cashflow)) })
                NavigationBarItem(
                    selected = tab == Tab.Settings || tab == Tab.Categories || tab == Tab.Sync,
                    onClick = { tab = Tab.Settings; account = null },
                    icon = { Icon(Icons.Default.Settings, null) }, label = { Text(stringResource(R.string.tab_settings)) })
            }
        },
    ) { pad ->
        Box(Modifier.padding(pad)) {
            val snap = state.snapshot
            when {
                account != null -> TransactionsScreen(
                    txns, account!!.name,
                    onSearch = { q -> vm.loadTransactions(account!!.id, q) },
                    categories = categories.list, edit = edit,
                    onOpen = { vm.clearEditError(); needCategories() },
                    onCategorise = { t, slug, remember, pattern -> vm.categoriseRow(t, slug, remember, pattern) },
                    onUpdate = { t, fields, done -> vm.updateRow(t, fields, done) },
                )
                tab == Tab.Transactions -> TransactionsScreen(
                    txns,
                    categoryTitle.ifBlank { stringResource(R.string.search_everything) },
                    onSearch = { q -> vm.loadTransactions(null, q, categoryFilter) },
                    categories = categories.list, edit = edit,
                    onOpen = { vm.clearEditError(); needCategories() },
                    onCategorise = { t, slug, remember, pattern -> vm.categoriseRow(t, slug, remember, pattern) },
                    onUpdate = { t, fields, done -> vm.updateRow(t, fields, done) },
                )
                tab == Tab.Categories -> CategoriesScreen(
                    state = categories,
                    onSave = { slug, label, colour, group, done -> vm.saveCategory(slug, label, colour, group, done) },
                    onDelete = { slug, done -> vm.deleteCategory(slug, done) },
                    onDismissError = { vm.clearCategoryError() },
                    onRefresh = { vm.loadCategories() },
                )
                tab == Tab.Sync -> SyncScreen(
                    state = sync,
                    onStart = { vm.startSync() },
                    accountPage = { vm.accountPage(it) },
                )
                tab == Tab.Cashflow -> CashflowScreen(
                    state = cashflow,
                    baseCurrency = snap?.baseCurrency ?: "EUR",
                    onMonths = { vm.loadCashflow(it) },
                    onRefresh = { vm.loadCashflow() },
                    onTransactions = {
                        tab = Tab.Transactions
                        categoryFilter = null; categoryTitle = ""
                        vm.loadTransactions()
                    },
                    onCategory = { slug, label ->
                        categoryFilter = slug
                        categoryTitle = label
                        tab = Tab.Transactions
                        vm.loadTransactions(category = slug)
                    },
                )
                tab == Tab.Portfolio -> PortfolioScreen(
                    state = portfolio,
                    accounts = snap?.accounts.orEmpty(),
                    onPeriod = { vm.setPeriod(it) },
                    onAccount = { account = it; vm.loadTransactions(it.id); needCategories() },
                    onRefresh = { vm.loadPortfolio() },
                )
                tab == Tab.Triage -> Column(Modifier.fillMaxSize()) {
                    // Two queues, one screen: what has no category, and
                    // what nobody has claimed. The dashboard counts both.
                    val unowned = snap?.waiting?.unassignedSpending ?: 0
                    SingleChoiceSegmentedButtonRow(Modifier.fillMaxWidth().padding(horizontal = 16.dp)) {
                        SegmentedButton(
                            selected = !triage.owning, onClick = { vm.loadTriage(owning = false) },
                            shape = SegmentedButtonDefaults.itemShape(0, 2),
                        ) { Text(stringResource(R.string.triage_category)) }
                        SegmentedButton(
                            selected = triage.owning, onClick = { vm.loadTriage(owning = true) },
                            shape = SegmentedButtonDefaults.itemShape(1, 2),
                        ) {
                            Text(if (unowned > 0) stringResource(R.string.triage_whose_count, unowned)
                                 else stringResource(R.string.triage_whose))
                        }
                    }
                    TriageScreen(
                        owning = triage.owning, rows = triage.rows, remaining = triage.remaining,
                        categories = triage.categories, people = triage.people,
                        waiting = triage.waiting, loading = triage.loading, error = triage.error,
                        onDecide = { row, category, owner, pattern, remember ->
                            vm.decide(row, category, owner, pattern, remember)
                        },
                        onUndo = { vm.undoLast() },
                        onRefresh = { vm.loadTriage(triage.owning) },
                    )
                }
                tab == Tab.Settings -> SettingsScreen(
                    server = state.serverName,
                    lock = vm.lockEnabled,
                    watch = vm.watchEnabled,
                    onLock = { vm.setLock(it) },
                    numberFormat = vm.numberFormat,
                    onNumberFormat = { vm.setNumberFormat(it) },
                    onWatch = { vm.setWatch(it) },
                    onForget = { vm.forget() },
                    onCategories = { tab = Tab.Categories; vm.loadCategories() },
                    onSync = { syncFrom = Tab.Settings; tab = Tab.Sync },
                )
                snap == null && state.loading -> Box(Modifier.fillMaxSize(), Alignment.Center) {
                    CircularProgressIndicator()
                }
                snap == null -> Box(Modifier.fillMaxSize(), Alignment.Center) {
                    Text(state.error ?: stringResource(R.string.nothing_yet), Modifier.padding(24.dp))
                }
                else -> OverviewScreen(
                    snapshot = snap, at = state.at, stale = state.stale, error = state.error,
                    history = line.points,
                    window = line.window,
                    onWindow = { vm.loadLine(it) },
                    excluded = state.excluded,
                    onToggleClass = { vm.toggleClass(it) },
                    onSync = { syncFrom = Tab.Overview; tab = Tab.Sync },
                    onTransactions = {
                        tab = Tab.Transactions
                        categoryFilter = null; categoryTitle = ""
                        vm.loadTransactions()
                    },
                )
            }
            if (state.loading && snap != null) {
                LinearProgressIndicator(Modifier.fillMaxWidth().align(Alignment.TopCenter))
            }
        }
    }
}

/** A button naming whose figures these are, and a menu to change it. */
@Composable
private fun PersonSwitch(
    people: List<Person>,
    chosen: Int?,
    chosenName: String?,
    onPick: (Person?) -> Unit,
) {
    var open by remember { mutableStateOf(false) }
    Box {
        TextButton(onClick = { open = true }) {
            Icon(Icons.Default.Person, contentDescription = stringResource(R.string.person_switch), modifier = Modifier.size(18.dp))
            Spacer(Modifier.width(4.dp))
            Text(if (chosen == null) stringResource(R.string.person_everyone) else people.firstOrNull { it.id == chosen }?.name ?: chosenName ?: "#$chosen", maxLines = 1)
        }
        DropdownMenu(expanded = open, onDismissRequest = { open = false }) {
            DropdownMenuItem(
                text = { Text(stringResource(R.string.person_everyone)) },
                onClick = { open = false; onPick(null) },
                trailingIcon = { if (chosen == null) Icon(Icons.Default.Check, null) },
            )
            people.forEach { p ->
                DropdownMenuItem(
                    text = { Text(p.name) },
                    onClick = { open = false; onPick(p) },
                    trailingIcon = { if (chosen == p.id) Icon(Icons.Default.Check, null) },
                )
            }
        }
    }
}

@Composable
private fun SettingsScreen(
    server: String?,
    lock: Boolean,
    watch: Boolean,
    onLock: (Boolean) -> Unit,
    numberFormat: String,
    onNumberFormat: (String) -> Unit,
    onWatch: (Boolean) -> Unit,
    onForget: () -> Unit,
    onCategories: () -> Unit,
    onSync: () -> Unit,
) {
    var locked by remember { mutableStateOf(lock) }
    var watching by remember { mutableStateOf(watch) }
    // Android 13 asks before anything may reach the lock screen. Ask at
    // the moment the switch is turned on, which is the moment it makes
    // sense — not on the first start, when it means nothing yet.
    val ask = rememberLauncherForActivityResult(ActivityResultContracts.RequestPermission()) { }
    var showNews by remember { mutableStateOf(false) }
    if (showNews) WhatsNewDialog { showNews = false }
    Column(Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(20.dp),
        verticalArrangement = Arrangement.spacedBy(16.dp)) {
        Text(stringResource(R.string.paired_with, server ?: stringResource(R.string.your_dashboard)), style = MaterialTheme.typography.bodyLarge)
        Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween,
            verticalAlignment = Alignment.CenterVertically) {
            Column(Modifier.weight(1f)) {
                Text(stringResource(R.string.setting_lock), style = MaterialTheme.typography.bodyMedium)
                Text(stringResource(R.string.setting_lock_note),
                    style = MaterialTheme.typography.bodySmall,
                    color = MaterialTheme.colorScheme.onSurfaceVariant)
            }
            Switch(checked = locked, onCheckedChange = { locked = it; onLock(it) })
        }
        Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween,
            verticalAlignment = Alignment.CenterVertically) {
            Column(Modifier.weight(1f)) {
                Text(stringResource(R.string.setting_watch), style = MaterialTheme.typography.bodyMedium)
                Text(stringResource(R.string.setting_watch_note),
                    style = MaterialTheme.typography.bodySmall,
                    color = MaterialTheme.colorScheme.onSurfaceVariant)
            }
            Switch(checked = watching, onCheckedChange = {
                watching = it
                onWatch(it)
                if (it && Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                    ask.launch(Manifest.permission.POST_NOTIFICATIONS)
                }
            })
        }
        // The separators of every amount, if not the phone's own.
        var shape by remember { mutableStateOf(numberFormat) }
        var picking by remember { mutableStateOf(false) }
        val phone = stringResource(R.string.number_format_phone)
        Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween,
            verticalAlignment = Alignment.CenterVertically) {
            Column(Modifier.weight(1f)) {
                Text(stringResource(R.string.setting_number_format), style = MaterialTheme.typography.bodyMedium)
                Text(stringResource(R.string.setting_number_format_note),
                    style = MaterialTheme.typography.bodySmall,
                    color = MaterialTheme.colorScheme.onSurfaceVariant)
            }
            Box {
                TextButton(onClick = { picking = true }) {
                    Text(if (shape.isEmpty()) phone else Fmt.example(shape))
                }
                DropdownMenu(expanded = picking, onDismissRequest = { picking = false }) {
                    (listOf("") + Fmt.SHAPES.keys).forEach { code ->
                        DropdownMenuItem(
                            text = { Text(if (code.isEmpty()) phone else Fmt.example(code)) },
                            onClick = { picking = false; shape = code; onNumberFormat(code) },
                            trailingIcon = { if (shape == code) Icon(Icons.Default.Check, null) },
                        )
                    }
                }
            }
        }
        // How the bank connections stand, and the button to sync them.
        Row(Modifier.fillMaxWidth().clickable(onClick = onSync).padding(vertical = 4.dp),
            verticalAlignment = Alignment.CenterVertically) {
            Column(Modifier.weight(1f)) {
                Text(stringResource(R.string.sync_title), style = MaterialTheme.typography.bodyMedium)
                Text(stringResource(R.string.setting_sync_note),
                    style = MaterialTheme.typography.bodySmall,
                    color = MaterialTheme.colorScheme.onSurfaceVariant)
            }
            Icon(Icons.AutoMirrored.Filled.KeyboardArrowRight, null)
        }
        // The dashboard's category list, to make and change them here.
        Row(Modifier.fillMaxWidth().clickable(onClick = onCategories).padding(vertical = 4.dp),
            verticalAlignment = Alignment.CenterVertically) {
            Column(Modifier.weight(1f)) {
                Text(stringResource(R.string.setting_categories), style = MaterialTheme.typography.bodyMedium)
                Text(stringResource(R.string.setting_categories_note),
                    style = MaterialTheme.typography.bodySmall,
                    color = MaterialTheme.colorScheme.onSurfaceVariant)
            }
            Icon(Icons.AutoMirrored.Filled.KeyboardArrowRight, null)
        }
        OutlinedButton(onClick = onForget) { Text(stringResource(R.string.forget)) }
        Text(
            stringResource(R.string.forget_note),
            style = MaterialTheme.typography.bodySmall,
            color = MaterialTheme.colorScheme.onSurfaceVariant,
        )
        HorizontalDivider()
        // Which build this is, and what each one brought. The version
        // comes from the tag (see app/build.gradle.kts); the notes from
        // CHANGELOG.md, the same file TestFlight gets.
        Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween,
            verticalAlignment = Alignment.CenterVertically) {
            Text(stringResource(R.string.app_version, BuildConfig.VERSION_NAME, BuildConfig.VERSION_CODE),
                style = MaterialTheme.typography.bodyMedium,
                color = MaterialTheme.colorScheme.onSurfaceVariant)
            TextButton(onClick = { showNews = true }) { Text(stringResource(R.string.whats_new)) }
        }
    }
}
