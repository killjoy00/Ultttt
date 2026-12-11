package com.killjoy00.ultttt

import androidx.activity.compose.BackHandler
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp

/** No GameSession, preferences, ads, achievements, or network service. */
@Composable
internal fun PracticeScreen(step: Int, onNext: () -> Unit, onSkip: () -> Unit) {
    var game by remember(step) { mutableStateOf(PracticeLessons.initial(step)) }
    val complete = PracticeLessons.complete(step, game)
    val allowed = PracticeLessons.allowed(step, game)
    fun practice(move: Move) {
        if (move in PracticeLessons.allowed(step, game)) game.play(move)?.let { game = it }
    }
    BackHandler(onBack = onSkip)
    val title = when (step) {
        0 -> "Your move chooses their board"
        1 -> "Closed board? Free choice"
        else -> "Win three boards in a row"
    }
    val instruction = when (step) {
        0 -> when (game.moves.size) {
            0 -> "Place X in any square. Its position sends O to the matching board."
            1 -> "Now place O in the highlighted " + boardPositions[game.legalBoards.single()] + " board."
            else -> "You followed the destination rule. Each move chooses the other player's board."
        }
        1 -> when (game.moves.size) {
            PracticeLessons.freePrefix.size -> "O can claim the bottom-middle board by playing its bottom-middle square. Try it."
            PracticeLessons.freePrefix.size + 1 -> "That destination is now won, so X can play in any unfinished board. Pick one."
            else -> "You made a free-choice move after a board closed."
        }
        else -> if (complete) "O won the whole match. The three winning mini-boards are marked with stars."
            else "O already owns the center and bottom-left boards. Claim the top-right board by tapping its bottom-left square."
    }
    Column(Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(16.dp),
        verticalArrangement = Arrangement.spacedBy(12.dp),
        horizontalAlignment = Alignment.CenterHorizontally) {
        Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween,
            verticalAlignment = Alignment.CenterVertically) {
            Text("Practice · " + (step + 1) + " of 3", style = MaterialTheme.typography.labelLarge)
            TextButton(onClick = onSkip, modifier = Modifier.testTag("practice-skip")) { Text("Skip · Play now") }
        }
        Text(title, style = MaterialTheme.typography.headlineSmall, fontWeight = FontWeight.Bold)
        Text(instruction, style = MaterialTheme.typography.bodyLarge)
        BoardGrid(game, enabled = !complete, allowedMoves = allowed, onMove = ::practice)
        // A larger, labeled target is also available for guided single-square examples.
        if (!complete && allowed.size == 1) {
            val target = allowed.single()
            OutlinedButton(onClick = { practice(target) }, modifier = Modifier.fillMaxWidth()) {
                Text("Play " + boardPositions[target.cell] + " square in " + boardPositions[target.board] + " board")
            }
        }
        Button(onClick = onNext, enabled = complete, modifier = Modifier.fillMaxWidth().testTag("practice-next")) {
            Text(if (step == 2) "Let's play" else "Next lesson")
        }
        TextButton(onClick = { game = PracticeLessons.initial(step) }) { Text("Restart lesson") }
    }
}
