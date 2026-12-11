package com.killjoy00.ultttt

/** A hypothetical legal move; no session, storage or service is touched. */
sealed interface MoveDestination {
    data class Forced(val board: Int) : MoveDestination
    data class FreeChoice(val boards: List<Int>) : MoveDestination
    data class Finished(val outcome: Outcome) : MoveDestination
}

fun Game.destinationAfter(move: Move): MoveDestination? {
    val next = play(move) ?: return null
    if (next.result.isFinished) return MoveDestination.Finished(next.result)
    return next.forcedBoard?.let { MoveDestination.Forced(it) }
        ?: MoveDestination.FreeChoice(next.legalBoards)
}

val Game.macroWinningLine: List<Int>?
    get() = Game.winningLine(boardResults.map { it.winner })

val Game.firstReleasedTurn: Int?
    get() {
        var replay = Game()
        for ((index, move) in moves.withIndex()) {
            val wasForced = replay.forcedBoard != null
            replay = replay.play(move) ?: return null
            if (wasForced && replay.forcedBoard == null && !replay.result.isFinished)
                return index + 1
        }
        return null
    }

internal val boardPositions = listOf("Top left", "Top middle", "Top right",
    "Middle left", "Center", "Middle right", "Bottom left", "Bottom middle", "Bottom right")

internal fun MoveDestination.description(): String = when (this) {
    is MoveDestination.Forced -> "Next: " + boardPositions[board]
    is MoveDestination.FreeChoice -> "Next: free choice of open boards"
    is MoveDestination.Finished -> when (outcome) {
        Outcome.X_WON -> "X wins the match"
        Outcome.O_WON -> "O wins the match"
        Outcome.DRAW -> "Match ends in a draw"
        Outcome.ONGOING -> "Match continues"
    }
}
