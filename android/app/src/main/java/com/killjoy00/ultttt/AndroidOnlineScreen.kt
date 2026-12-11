package com.killjoy00.ultttt

import android.content.ClipData
import android.content.ClipboardManager
import android.content.Context
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.Button
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import java.util.Locale

/** Independent of local games: entering or leaving online play never erases the local board. */
@Composable
internal fun AndroidOnlineScreen(
    service: OnlineMatchService,
    playGames: AndroidPlayGames,
    foreground: Boolean,
    onExit: () -> Unit
) {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    var matches by remember { mutableStateOf(emptyList<OnlineMatch>()) }
    var selected by remember { mutableStateOf<OnlineMatch?>(null) }
    var invite by remember { mutableStateOf("") }
    var busy by remember { mutableStateOf(false) }
    var loading by remember { mutableStateOf(true) }
    var error by remember { mutableStateOf<String?>(null) }
    var refreshNumber by remember { mutableIntStateOf(0) }
    var generation by remember { mutableIntStateOf(0) }
    var refreshError by remember { mutableStateOf<String?>(null) }
    var blockedMatches by remember { mutableStateOf(emptySet<String>()) }

    fun accept(updated: OnlineMatch): Boolean {
        val previous = selected?.takeIf { it.id == updated.id }
            ?: matches.firstOrNull { it.id == updated.id }
        if (previous != null && !updated.canReplace(previous)) return false
        selected = updated
        matches = listOf(updated) + matches.filterNot { it.id == updated.id }
        blockedMatches = blockedMatches - updated.id
        if (updated.didWin(service.userId)) playGames.recordOnlineWin(updated.id)
        return true
    }

    fun act(matchToRefresh: String? = null, block: suspend () -> Unit) {
        if (busy) return
        generation++
        busy = true
        error = null
        scope.launch {
            try {
                block()
            } catch (cancelled: CancellationException) {
                throw cancelled
            } catch (failure: Exception) {
                error = failure.localizedMessage ?: "Couldn't reach the online game service."
                // The write may have succeeded despite a lost response. Never retry blindly.
                if (matchToRefresh != null) {
                    blockedMatches = blockedMatches + matchToRefresh
                    error = "Move response was not confirmed. Refresh before playing again."
                    try {
                        val current = service.getMatch(matchToRefresh)
                        if (current != null && accept(current)) {
                            error = "Move response was not confirmed. The latest board is loaded."
                        }
                    } catch (cancelled: CancellationException) {
                        throw cancelled
                    } catch (_: Exception) {
                        // Keep this match blocked until an authoritative refresh succeeds.
                    }
                }
            } finally {
                busy = false
            }
        }
    }

    // Refresh immediately on return to foreground. Discard snapshots superseded
    // by a mutation or user selection, including polls already in flight.
    LaunchedEffect(service.isConfigured, refreshNumber, foreground) {
        if (!service.isConfigured || !foreground) {
            loading = false
            return@LaunchedEffect
        }
        selected?.id?.let { blockedMatches = blockedMatches + it }
        while (true) {
            if (!busy) {
                val epoch = generation
                val selectedId = selected?.id
                try {
                    val fetched = service.listMatches()
                    val current = selectedId?.let { id ->
                        fetched.firstOrNull { it.id == id } ?: service.getMatch(id)
                    }
                    if (epoch == generation && !busy) {
                        matches = fetched.map { fresh ->
                            val previous = matches.firstOrNull { it.id == fresh.id }
                            if (previous == null || fresh.canReplace(previous)) fresh else previous
                        }
                        if (selectedId != null && selected?.id == selectedId) {
                            if (current == null || !accept(current)) {
                                blockedMatches = blockedMatches + selectedId
                                refreshError = "Couldn't confirm the latest match. Refresh to continue."
                            } else {
                                refreshError = null
                            }
                        } else {
                            refreshError = null
                        }
                    }
                } catch (cancelled: CancellationException) {
                    throw cancelled
                } catch (_: Exception) {
                    if (epoch == generation) {
                        refreshError = "Couldn't refresh games. Showing last known state."
                        if (selectedId != null) blockedMatches = blockedMatches + selectedId
                    }
                }
            }
            loading = false
            delay(15000)
        }
    }

    Column(
        modifier = Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(18.dp),
        verticalArrangement = Arrangement.spacedBy(12.dp),
        horizontalAlignment = Alignment.CenterHorizontally
    ) {
        Text("Play online", style = MaterialTheme.typography.headlineMedium, fontWeight = FontWeight.Bold)
        Text(
            "Take turns whenever you're ready. Your games are saved online.",
            style = MaterialTheme.typography.bodyMedium, textAlign = TextAlign.Center
        )

        if (!service.isConfigured) {
            Text(
                "Online play isn't active in this version yet. Your local games are still available.",
                style = MaterialTheme.typography.bodyMedium
            )
            Button(onClick = onExit) { Text("Back to game") }
            return@Column
        }

        error?.let { Text(it, color = MaterialTheme.colorScheme.error) }
        refreshError?.let { Text(it, color = MaterialTheme.colorScheme.error) }
        if (loading) Text("Connecting to online games…")

        if (selected != null) {
            val match = requireNotNull(selected)
            val myMark = match.myMark(service.userId)
            val canPlay = !busy && foreground && match.id !in blockedMatches && match.canPlay(service.userId)
            TextButton(onClick = { generation++; selected = null; error = null }, enabled = !busy) { Text("Back to my matches") }
            if (match.isWaiting) {
                Text("Waiting for another player to join.")
                Text("Share this invitation code:", fontWeight = FontWeight.SemiBold)
                Text(match.inviteCode, style = MaterialTheme.typography.headlineSmall)
                OutlinedButton(onClick = {
                    val clipboard = context.getSystemService(Context.CLIPBOARD_SERVICE) as ClipboardManager
                    clipboard.setPrimaryClip(ClipData.newPlainText("Ultimate TTT invite", match.inviteCode))
                }) { Text("Copy invitation code") }
            } else {
                Text(
                    when {
                        match.isFinished -> when {
                            match.didWin(service.userId) -> "You won!"
                            match.winner == "DRAW" -> "It's a draw."
                            else -> "Match finished."
                        }
                        busy -> "Sending move…"
                        match.id in blockedMatches -> "Refresh required"
                        canPlay -> "Your turn — " + (myMark?.name ?: "")
                        else -> "Opponent's turn"
                    },
                    style = MaterialTheme.typography.titleMedium, fontWeight = FontWeight.Bold
                )
                Text(
                    "You're " + (myMark?.name ?: "a spectator") +
                        "  ·  Move " + match.moves.size,
                    style = MaterialTheme.typography.bodyMedium
                )
                val playCurrent: (Move) -> Unit = { move ->
                    val visible = selected
                    if (foreground && !busy && match.id !in blockedMatches &&
                        visible?.id == match.id && visible.moves == match.moves &&
                        visible.canPlay(service.userId) && visible.game.canPlay(move)) {
                        act(match.id) {
                            check(accept(service.playMove(match, move))) { "Unexpected match response" }
                        }
                    }
                }
                BoardGrid(game = match.game, enabled = canPlay, onMove = playCurrent)
                androidx.compose.runtime.key(match.id) {
                    MoveFocus(match.game, canPlay, onMove = playCurrent)
                }
                if (match.game.macroWinningLine != null) {
                    Text("Stars mark the whole-match winning boards.", style = MaterialTheme.typography.bodySmall)
                }
                if (match.isFinished) {
                    OutlinedButton(onClick = { act { accept(service.createMatch()) } },
                        enabled = !busy) { Text("Start new invitation") }
                    Text("Share a new code with your opponent to play again.",
                        style = MaterialTheme.typography.bodySmall)
                } else if (match.id in blockedMatches) {
                    Text("Refresh to confirm the latest board before making another move.")
                } else if (!busy && !match.canPlay(service.userId)) {
                    Text("This game will refresh while you're here. Return anytime to check their move.")
                }
            }
            OutlinedButton(
                onClick = { refreshNumber++ },
                enabled = !busy
            ) { Text("Refresh match") }
        } else {
            Button(
                onClick = { act { accept(service.findOpponent()) } },
                enabled = !busy, modifier = Modifier.fillMaxWidth()
            ) { Text("Find an opponent") }
            OutlinedButton(
                onClick = { act { accept(service.createMatch()) } },
                enabled = !busy, modifier = Modifier.fillMaxWidth()
            ) { Text("Invite a friend") }

            Text("Have an invitation code?", style = MaterialTheme.typography.titleMedium)
            OutlinedTextField(
                value = invite,
                onValueChange = {
                    invite = it.filter { char -> char.isLetterOrDigit() }
                        .uppercase(Locale.US).take(12)
                },
                label = { Text("12-character invitation code") },
                singleLine = true, modifier = Modifier.fillMaxWidth()
            )
            Button(
                onClick = { act { accept(service.joinMatch(invite)) } },
                enabled = !busy && Regex("^[A-F0-9]{12}$").matches(invite),
                modifier = Modifier.fillMaxWidth()
            ) { Text("Join game") }

            if (matches.isNotEmpty()) {
                Spacer(Modifier.height(4.dp))
                val actionable = matches.count { it.canPlay(service.userId) }
                Text("My games · " + actionable + " your turn", style = MaterialTheme.typography.titleLarge)
                matches.sortedBy { when {
                    it.canPlay(service.userId) -> 0
                    it.isWaiting -> 1
                    it.isFinished -> 3
                    else -> 2
                } }.forEach { match ->
                    val turn = when {
                        match.isWaiting -> "Waiting for an opponent"
                        match.isFinished -> if (match.didWin(service.userId)) "You won"
                            else if (match.winner == "DRAW") "Draw" else "Completed"
                        match.canPlay(service.userId) -> "Your turn"
                        else -> "Opponent's turn"
                    }
                    OutlinedButton(
                        onClick = { generation++; selected = match; error = null; blockedMatches = blockedMatches + match.id; refreshNumber++ },
                        enabled = !busy, modifier = Modifier.fillMaxWidth()
                    ) {
                        Column(horizontalAlignment = Alignment.Start) {
                            Text(turn, fontWeight = FontWeight.SemiBold)
                            Text(
                                "Move " + match.moves.size + " · " + match.inviteCode,
                                style = MaterialTheme.typography.bodySmall
                            )
                        }
                    }
                }
            } else if (!loading) {
                Text("No games yet. Find an opponent or invite a friend.")
            }

            TextButton(onClick = { refreshNumber++ }, enabled = !busy) {
                Text("Refresh my games")
            }
        }
        TextButton(onClick = onExit, enabled = !busy) { Text("Back to local game") }
    }
}
