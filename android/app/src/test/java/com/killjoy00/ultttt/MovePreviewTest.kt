package com.killjoy00.ultttt

import org.junit.Assert.*
import org.junit.Test

class MovePreviewTest {
    @Test fun openingPreviewIsPureAndMatchesRealMove() {
        val game = Game()
        for (move in game.legalMoves) {
            assertEquals(MoveDestination.Forced(move.cell), game.destinationAfter(move))
            assertEquals(listOf(move.cell), game.play(move)?.legalBoards)
        }
        assertEquals(Game(), game)
        assertNull(game.destinationAfter(Move(-1, 0)))
    }

    @Test fun selfClosingBoardReleasesOpponent() {
        val cells = List(9) { board -> List<Mark?>(9) { cell ->
            if (board == 2 && cell in 0..1) Mark.X else null
        } }
        val game = Game(cells = cells, forcedBoard = 2)
        assertEquals(MoveDestination.FreeChoice(listOf(0, 1, 3, 4, 5, 6, 7, 8)),
            game.destinationAfter(Move(2, 2)))
        assertNull(game.destinationAfter(Move(1, 2)))
        assertNull(game.destinationAfter(Move(2, 1)))
        assertEquals(cells, game.cells)
    }

    @Test fun drawnDestinationAndFinalDraw() {
        val draw = listOf(Mark.X, Mark.O, Mark.X, Mark.X, Mark.O, Mark.O, Mark.O, Mark.X, Mark.X)
        val free = Game(cells = List(9) { if (it == 4) draw else List(9) { null } }, forcedBoard = 0)
        assertEquals(MoveDestination.FreeChoice(listOf(0, 1, 2, 3, 5, 6, 7, 8)),
            free.destinationAfter(Move(0, 4)))
        val almostDrawn = Game(cells = List(9) { board ->
            if (board == 8) draw.mapIndexed { index, mark -> if (index == 8) null else mark }
            else draw
        }, forcedBoard = 8)
        assertEquals(MoveDestination.Finished(Outcome.DRAW), almostDrawn.destinationAfter(Move(8, 8)))
        assertNull(almostDrawn.macroWinningLine)
    }

    @Test fun macroWinOverridesDestination() {
        val cells = List(9) { board -> List<Mark?>(9) { cell ->
            if ((board in 0..1 && cell in 0..2) || (board == 2 && cell in 0..1)) Mark.X else null
        } }
        val game = Game(cells = cells, forcedBoard = 2)
        assertEquals(MoveDestination.Finished(Outcome.X_WON), game.destinationAfter(Move(2, 2)))
        assertNull(game.macroWinningLine)
        val finished = requireNotNull(game.play(Move(2, 2)))
        assertEquals(listOf(0, 1, 2), finished.macroWinningLine)
        assertNull(finished.destinationAfter(Move(3, 4)))
    }
}
