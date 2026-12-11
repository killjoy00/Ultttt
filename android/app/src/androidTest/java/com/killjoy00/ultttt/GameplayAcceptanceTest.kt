package com.killjoy00.ultttt

import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.test.*
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.dp
import org.junit.Assert.*
import org.junit.Rule
import org.junit.Test

class GameplayAcceptanceTest {
    @get:Rule val compose = createComposeRule()

    private fun node(tag: String) = compose.onNodeWithTag(tag, useUnmergedTree = true)
    private fun tap(tag: String) = node(tag).performScrollTo().performClick()

    @Test fun previewCommitAndDirectPlayOnNarrowLargeTextDarkSurface() {
        var game by mutableStateOf(Game())
        var commits = 0
        compose.setContent {
            val density = LocalDensity.current
            CompositionLocalProvider(LocalDensity provides Density(density.density, 1.8f)) {
                MaterialTheme(colorScheme = darkColorScheme()) {
                    Column(Modifier.width(320.dp).verticalScroll(rememberScrollState())) {
                        BoardGrid(game, enabled = true) { move ->
                            game.play(move)?.let { game = it; commits++ }
                        }
                        MoveFocus(game, enabled = true) { move ->
                            game.play(move)?.let { game = it; commits++ }
                        }
                    }
                }
            }
        }
        tap("focus-toggle")
        tap("focus-0-4")
        compose.runOnIdle {
            assertEquals(0, commits)
            assertEquals(Game(), game)
        }
        node("focus-destination").performScrollTo().assertIsDisplayed()
            .assertTextContains("Center", substring = true)
        tap("focus-commit")
        compose.runOnIdle {
            assertEquals(1, commits)
            assertEquals(listOf(Move(0, 4)), game.moves)
            assertEquals(listOf(4), game.legalBoards)
        }
        node("focus-commit").assertDoesNotExist()
        node("board-1-cell-0").assertIsNotEnabled()
        tap("board-4-cell-0")
        compose.runOnIdle {
            assertEquals(2, commits)
            assertEquals(listOf(Move(0, 4), Move(4, 0)), game.moves)
        }
    }

    @Test fun changedGameClearsSelectedPreviewInLightTheme() {
        var game by mutableStateOf(Game())
        var commits = 0
        compose.setContent {
            MaterialTheme(colorScheme = lightColorScheme()) {
                Column(Modifier.fillMaxWidth().verticalScroll(rememberScrollState())) {
                    MoveFocus(game, enabled = true) { commits++ }
                }
            }
        }
        tap("focus-toggle")
        tap("focus-0-4")
        node("focus-commit").performScrollTo().assertIsDisplayed()
        compose.runOnIdle { game = requireNotNull(game.play(Move(0, 0))) }
        node("focus-commit").assertDoesNotExist()
        compose.runOnIdle { assertEquals(0, commits) }
        tap("focus-0-4")
        tap("focus-toggle")
        node("focus-commit").assertDoesNotExist()
        compose.runOnIdle { assertEquals(0, commits) }
    }

    @Test fun completeAllThreePracticeLessonsUsingActualBoardControls() {
        var step by mutableStateOf(0)
        var skipped = false
        compose.setContent {
            MaterialTheme {
                if (step < 3) PracticeScreen(step, { step++ }, { skipped = true })
                else Text("Practice complete")
            }
        }
        node("practice-next").assertIsNotEnabled()
        tap("board-0-cell-4")
        node("board-1-cell-0").assertIsNotEnabled()
        tap("board-4-cell-0")
        node("practice-next").assertIsEnabled()
        tap("practice-next")
        node("board-7-cell-0").assertIsNotEnabled()
        tap("board-7-cell-7")
        node("board-7-cell-0").assertIsNotEnabled()
        tap("board-0-cell-0")
        tap("practice-next")
        tap("board-2-cell-6")
        compose.onNodeWithText("O won the whole match", substring = true).assertExists()
        tap("practice-next")
        compose.onNodeWithText("Practice complete").assertExists()
        compose.runOnIdle { assertFalse(skipped) }
    }

    @Test fun skipLeavesPracticeWithoutCallingNext() {
        var next = 0
        var skipped = 0
        compose.setContent {
            MaterialTheme { PracticeScreen(0, { next++ }, { skipped++ }) }
        }
        tap("practice-skip")
        compose.runOnIdle { assertEquals(0, next); assertEquals(1, skipped) }
    }
}
