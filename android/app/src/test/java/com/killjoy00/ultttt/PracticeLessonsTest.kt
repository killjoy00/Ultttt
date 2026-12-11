package com.killjoy00.ultttt

import org.junit.Assert.*
import org.junit.Test

class PracticeLessonsTest {
    @Test fun realOpeningAndForcedBoard() {
        val start = PracticeLessons.initial(0)
        val one = requireNotNull(start.play(Move(4, 2)))
        assertEquals(listOf(2), one.legalBoards)
        assertTrue(PracticeLessons.allowed(0, one).all { it.board == 2 })
        val two = requireNotNull(one.play(Move(2, 0)))
        assertTrue(PracticeLessons.complete(0, two))
        assertEquals(Game(), start)
    }

    @Test fun actualClosedDestinationAndFreeChoice() {
        val start = PracticeLessons.initial(1)
        assertEquals(setOf(PracticeLessons.releaseMove), PracticeLessons.allowed(1, start))
        assertEquals(listOf(7), start.legalBoards)
        val released = requireNotNull(start.play(PracticeLessons.releaseMove))
        assertEquals(Outcome.O_WON, released.boardResults[7])
        assertNull(released.forcedBoard)
        assertEquals(listOf(0, 1, 2, 3, 4, 5, 6, 8), released.legalBoards)
        assertEquals(6, released.firstReleasedTurn)
        val next = requireNotNull(released.play(released.legalMoves.first()))
        assertTrue(PracticeLessons.complete(1, next))
        assertEquals(5, start.moves.size)
    }

    @Test fun actualMacroWin() {
        val start = PracticeLessons.initial(2)
        assertEquals(Outcome.O_WON, start.boardResults[4])
        assertEquals(Outcome.O_WON, start.boardResults[6])
        assertEquals(Outcome.ONGOING, start.result)
        val finished = requireNotNull(start.play(PracticeLessons.macroMove))
        assertEquals(Outcome.O_WON, finished.result)
        assertEquals(listOf(2, 4, 6), finished.macroWinningLine)
        assertTrue(PracticeLessons.complete(2, finished))
        assertTrue(PracticeLessons.allowed(2, finished).isEmpty())
    }
}
