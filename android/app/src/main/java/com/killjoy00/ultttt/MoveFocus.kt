package com.killjoy00.ultttt

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.stateDescription
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp

/** The full board stays one-tap. The optional large cells are preview-only. */
@Composable
internal fun MoveFocus(game: Game, enabled: Boolean, onMove: (Move) -> Unit) {
    var expanded by remember { mutableStateOf(false) }
    var boardChoice by remember(game) { mutableStateOf<Int?>(null) }
    var selected by remember(game, enabled) { mutableStateOf<Move?>(null) }
    var choosingBoard by remember(game) { mutableStateOf(false) }
    val board = boardChoice?.takeIf { it in game.legalBoards } ?: game.legalBoards.firstOrNull()
    if (!enabled || board == null || game.result.isFinished) return
    Column(Modifier.fillMaxWidth(), verticalArrangement = Arrangement.spacedBy(8.dp)) {
        TextButton(onClick = { expanded = !expanded; selected = null },
            modifier = Modifier.fillMaxWidth().testTag("focus-toggle")) {
            Text(if (expanded) "Close Focus" else "Focus · preview moves")
        }
        if (expanded) {
            if (game.legalBoards.size > 1) {
                Box {
                    OutlinedButton(onClick = { choosingBoard = true }) {
                        Text("Board: " + boardPositions[board])
                    }
                    DropdownMenu(expanded = choosingBoard, onDismissRequest = { choosingBoard = false }) {
                        game.legalBoards.forEach { index ->
                            DropdownMenuItem(text = { Text(boardPositions[index]) }, onClick = {
                                boardChoice = index; selected = null; choosingBoard = false
                            })
                        }
                    }
                }
            } else Text("Inspect " + boardPositions[board] + " board", fontWeight = FontWeight.Bold)
            Text("Tap a square to inspect. Only Play selected commits the move.",
                style = MaterialTheme.typography.bodySmall)
            for (row in 0..2) {
                Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(4.dp)) {
                    for (col in 0..2) {
                        val cell = row * 3 + col
                        val move = Move(board, cell)
                        val destination = game.destinationAfter(move)
                        val shape = RoundedCornerShape(8.dp)
                        val label = boardPositions[board] + " board, " + boardPositions[cell] +
                            " square, " + (game.cells[board][cell]?.name ?: "empty") +
                            (destination?.let { ", " + it.description() + ", preview only" } ?: ", unavailable")
                        OutlinedButton(
                            onClick = { selected = move }, enabled = destination != null,
                            modifier = Modifier.weight(1f).heightIn(min = 68.dp).testTag("focus-$board-$cell")
                                .then(if (selected == move) Modifier.border(3.dp,
                                    MaterialTheme.colorScheme.primary, shape) else Modifier)
                                .semantics {
                                    contentDescription = label
                                    if (selected == move) stateDescription = "Preview selected"
                                },
                            shape = shape, contentPadding = PaddingValues(4.dp)
                        ) {
                            Column(horizontalAlignment = Alignment.CenterHorizontally) {
                                Text(game.cells[board][cell]?.name ?: "+", fontWeight = FontWeight.Bold)
                                destination?.let {
                                    val short = when (it) {
                                        is MoveDestination.Forced -> boardPositions[it.board]
                                        is MoveDestination.FreeChoice -> "Free choice"
                                        is MoveDestination.Finished -> "Match ends"
                                    }
                                    Text(short, style = MaterialTheme.typography.labelSmall,
                                        textAlign = TextAlign.Center)
                                }
                            }
                        }
                    }
                }
            }
            val move = selected
            val destination = move?.takeIf { it.board == board }?.let(game::destinationAfter)
            if (move != null && destination != null) {
                val nextBoards = when (destination) {
                    is MoveDestination.Forced -> listOf(destination.board)
                    is MoveDestination.FreeChoice -> destination.boards
                    is MoveDestination.Finished -> emptyList()
                }
                Row(verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                    Column(verticalArrangement = Arrangement.spacedBy(2.dp)) {
                        for (row in 0..2) Row(horizontalArrangement = Arrangement.spacedBy(2.dp)) {
                            for (col in 0..2) {
                                val marked = row * 3 + col in nextBoards
                                Box(Modifier.size(14.dp)
                                    .background(if (marked) MaterialTheme.colorScheme.primaryContainer
                                        else MaterialTheme.colorScheme.surface)
                                    .border(if (marked) 2.dp else 0.5.dp, MaterialTheme.colorScheme.onSurface))
                            }
                        }
                    }
                    Text(destination.description(), fontWeight = FontWeight.Bold,
                        modifier = Modifier.testTag("focus-destination"))
                }
                Button(onClick = {
                    if (enabled && game.canPlay(move)) {
                        selected = null
                        onMove(move)
                    }
                }, modifier = Modifier.fillMaxWidth().testTag("focus-commit")) { Text("Play selected square") }
            }
        }
    }
}
