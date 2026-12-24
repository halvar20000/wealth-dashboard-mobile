package fr.smarthomeworld.wealth.ui

import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.CheckCircle
import androidx.compose.material.icons.filled.Error
import androidx.compose.material.icons.filled.Schedule
import androidx.compose.material.icons.filled.Warning
import androidx.compose.material3.*
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalUriHandler
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import fr.smarthomeworld.wealth.R
import fr.smarthomeworld.wealth.SyncState
import fr.smarthomeworld.wealth.data.AutoSync
import fr.smarthomeworld.wealth.data.Connection
import fr.smarthomeworld.wealth.data.SyncItem
import fr.smarthomeworld.wealth.data.SyncRun

private val Amber = Color(0xFFFBBF24)

/**
 * The bank sync, as the dashboard's own Settings card shows it: a button
 * that syncs every connected account, a bar while it runs, and one line
 * per account. The dashboard does the work; the phone watches.
 */
@Composable
fun SyncScreen(
    state: SyncState,
    onStart: () -> Unit,
    /** The account's page on the dashboard, to connect a bank again. */
    accountPage: (Int) -> String,
) {
    val report = state.report
    val run = report?.run ?: SyncRun()
    val watching = state.watched && run.items.isNotEmpty()
    LazyColumn(
        Modifier.fillMaxSize(),
        contentPadding = PaddingValues(16.dp),
        verticalArrangement = Arrangement.spacedBy(12.dp),
    ) {
        if (report == null && state.loading) {
            item { Box(Modifier.fillMaxWidth().padding(32.dp), Alignment.Center) { CircularProgressIndicator() } }
        }
        report?.auto?.let { auto ->
            item { Note(autoLine(auto)) }
        }
        if (report != null) {
            item {
                if (state.canStart) {
                    Button(onClick = onStart, modifier = Modifier.fillMaxWidth(),
                        enabled = !run.running && !state.starting && report.connections.isNotEmpty()) {
                        Text(stringResource(R.string.sync_start))
                    }
                } else {
                    Note(stringResource(R.string.sync_too_old))
                }
            }
        }
        state.error?.let { error ->
            item { Text(error, color = Loss, style = MaterialTheme.typography.bodySmall) }
        }
        if (watching) {
            item {
                Column(verticalArrangement = Arrangement.spacedBy(6.dp)) {
                    LinearProgressIndicator(
                        progress = { if (run.total > 0) run.done.toFloat() / run.total else 0f },
                        modifier = Modifier.fillMaxWidth(),
                        color = if (run.failed > 0) Amber else Gain,
                    )
                    Note(if (run.running)
                        stringResource(R.string.sync_progress, (run.done + 1).coerceAtMost(run.total), run.total)
                    else
                        stringResource(R.string.sync_done, run.total - run.failed, run.total) + " " +
                            plural(R.plurals.sync_new_rows, run.inserted))
                }
            }
            // In the order the run takes them, so no line jumps.
            items(run.items) { RunRow(it, accountPage) }
        } else if (report != null) {
            if (report.connections.isEmpty()) item { Note(stringResource(R.string.sync_none)) }
            items(report.connections) { ConnectionRow(it, accountPage) }
        }
    }
}

@Composable
private fun RunRow(item: SyncItem, accountPage: (Int) -> String) {
    SyncRow(
        account = item.account, source = item.source.orEmpty(),
        mark = {
            when (item.status) {
                "running" -> CircularProgressIndicator(Modifier.size(20.dp), strokeWidth = 2.dp)
                "ok" -> Mark("green")
                "error" -> Mark("red")
                else -> Mark("")
            }
        },
        detail = when (item.status) {
            "pending" -> stringResource(R.string.sync_pending)
            "running" -> stringResource(R.string.tile_syncing)
            "ok" -> if (item.inserted > 0) plural(R.plurals.sync_new_rows, item.inserted)
                    else stringResource(R.string.sync_up_to_date)
            else -> if (item.lapsed) stringResource(R.string.sync_lapsed) else item.error.orEmpty()
        },
        bad = item.status == "error",
        reconnect = if (item.lapsed) accountPage(item.accountId) else null,
    )
}

@Composable
private fun ConnectionRow(c: Connection, accountPage: (Int) -> String) {
    val last = Fmt.since(LocalContext.current, c.lastSyncAt)
        ?.let { stringResource(R.string.sync_last, it) } ?: stringResource(R.string.sync_never)
    SyncRow(
        account = c.account, source = c.provider,
        mark = { Mark(c.status) },
        detail = when (c.hint) {
            "expired" -> stringResource(R.string.sync_lapsed) + " " + last
            "error" -> listOfNotNull(c.error, last).joinToString("\n")
            "expiring" -> plural(R.plurals.sync_expiring, c.daysLeft ?: 0) + " " + last
            else -> last
        },
        bad = c.status == "red",
        // Soon over counts too: renewing early costs nothing.
        reconnect = if (c.hint == "expired" || c.hint == "expiring") accountPage(c.accountId) else null,
    )
}

/** One account: its mark, its name and bank, what there is to say, and
 *  the way to the bank's login where that is what it needs. */
@Composable
private fun SyncRow(
    account: String,
    source: String,
    mark: @Composable () -> Unit,
    detail: String,
    bad: Boolean,
    reconnect: String?,
) {
    val browser = LocalUriHandler.current
    Column {
        Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(12.dp)) {
            Box(Modifier.size(24.dp), Alignment.Center) { mark() }
            Column(Modifier.weight(1f)) {
                Text(account, style = MaterialTheme.typography.bodyMedium, fontWeight = FontWeight.SemiBold)
                if (source.isNotBlank()) Note(source)
                Text(detail, style = MaterialTheme.typography.bodySmall,
                    color = if (bad) Loss else MaterialTheme.colorScheme.onSurfaceVariant)
                if (reconnect != null) {
                    // A phone without a browser has nowhere to go; the
                    // line above still says what is wrong.
                    FilledTonalButton(onClick = { runCatching { browser.openUri(reconnect) } },
                        modifier = Modifier.padding(top = 6.dp)) {
                        Text(stringResource(R.string.sync_reconnect, source))
                    }
                    Note(stringResource(R.string.sync_reconnect_note))
                }
            }
        }
        HorizontalDivider(Modifier.padding(top = 12.dp))
    }
}

@Composable
private fun Mark(status: String) {
    val (icon, colour, word) = when (status) {
        "green" -> Triple(Icons.Default.CheckCircle, Gain, R.string.sync_mark_ok)
        "yellow" -> Triple(Icons.Default.Warning, Amber, R.string.sync_mark_warn)
        "red" -> Triple(Icons.Default.Error, Loss, R.string.sync_mark_bad)
        else -> Triple(Icons.Default.Schedule, MaterialTheme.colorScheme.onSurfaceVariant, R.string.sync_pending)
    }
    Icon(icon, contentDescription = stringResource(word), tint = colour, modifier = Modifier.size(20.dp))
}

@Composable
private fun Note(text: String) {
    Text(text, style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.onSurfaceVariant)
}

/** The dashboard's clock is shown as it reads there: it runs the sync. */
@Composable
private fun autoLine(auto: AutoSync): String {
    val last = auto.last?.takeIf { it.length >= 16 }
        ?.let { stringResource(R.string.sync_auto_last, Fmt.day(it), it.substring(11, 16)) }
        ?: stringResource(R.string.sync_auto_none)
    val next = if (auto.enabled) stringResource(R.string.sync_auto_next, auto.time ?: "12:00")
               else stringResource(R.string.sync_auto_off)
    return "$last $next"
}
