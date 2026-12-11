package com.killjoy00.ultttt

/** Every setup is reachable via legal history, not fabricated cell ownership. */
internal object PracticeLessons {
    val freePrefix = listOf(Move(6, 7), Move(7, 1), Move(1, 7), Move(7, 4), Move(4, 7))
    val macroPrefix = listOf(Move(2, 2), Move(2, 4), Move(4, 6), Move(6, 2), Move(2, 1), Move(1, 5), Move(5, 0), Move(0, 8), Move(8, 2), Move(2, 8), Move(8, 6), Move(6, 0), Move(0, 4), Move(4, 5), Move(5, 6), Move(6, 3), Move(3, 4), Move(4, 3), Move(3, 1), Move(1, 0), Move(0, 6), Move(6, 1), Move(1, 4), Move(4, 4), Move(1, 2), Move(2, 7), Move(7, 2))
    val releaseMove = Move(7, 7)
    val macroMove = Move(2, 6)

    fun initial(step: Int): Game = when (step) {
        0 -> Game()
        1 -> requireNotNull(Game.replay(freePrefix))
        2 -> requireNotNull(Game.replay(macroPrefix))
        else -> error("Unknown practice lesson")
    }

    fun allowed(step: Int, game: Game): Set<Move> = when {
        complete(step, game) -> emptySet()
        step == 1 && game.moves.size == freePrefix.size -> setOf(releaseMove)
        step == 2 -> setOf(macroMove)
        else -> game.legalMoves.toSet()
    }

    fun complete(step: Int, game: Game): Boolean = when (step) {
        0 -> game.moves.size >= 2
        1 -> game.moves.size >= freePrefix.size + 2
        2 -> game.result == Outcome.O_WON
        else -> false
    }
}
