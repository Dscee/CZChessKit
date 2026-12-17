import Testing
@testable import CZChessKit

@Suite struct TimeoutTests {

    @Test func timeoutIsAWinWhenTheOpponentCanStillMate() throws {
        var game = try #require(Game(fen: FEN.startingPosition))

        game.timeout(color: .white)

        #expect(game.status == .gameOver(result: .win(.black, reason: .timeout)))
    }

    @Test func timeoutIsADrawAgainstABareKing() throws {
        // White has only the king; black, with rooks and pawns, runs out of time.
        var game = try #require(Game(fen: "r5k1/pp3ppp/2p3b1/r2p4/8/8/5K2/8 b - - 0 29"))

        game.timeout(color: .black)

        #expect(game.status == .gameOver(result: .draw(.insufficientMaterial)))
    }

    @Test func timeoutIsADrawAgainstAKingAndOneMinorPiece() throws {
        var knightGame = try #require(Game(fen: "4k3/pppp4/8/8/8/8/8/4K1N1 b - - 0 40"))
        var bishopGame = try #require(Game(fen: "4k1b1/8/8/8/8/8/PPPP4/4K3 w - - 0 40"))

        knightGame.timeout(color: .black)
        bishopGame.timeout(color: .white)

        #expect(knightGame.status.isDraw)
        #expect(bishopGame.status.isDraw)
    }

    @Test func timeoutIsAWinForASideThatKeepsAPawnOrTwoMinorPieces() throws {
        var pawnGame = try #require(Game(fen: "4k3/pppp4/8/8/8/8/4P3/4K3 b - - 0 40"))
        var twoKnightsGame = try #require(Game(fen: "4k3/pppp4/8/8/8/8/8/1N2K1N1 b - - 0 40"))

        pawnGame.timeout(color: .black)
        twoKnightsGame.timeout(color: .black)

        #expect(pawnGame.status.winner == .white)
        #expect(twoKnightsGame.status.winner == .white)
    }

    @Test func timeoutIsDecidedByTheOpponentsMaterialNotTheFlaggedSides() throws {
        // The flagged side being down to a bare king does not save it.
        var game = try #require(Game(fen: "4k3/8/8/8/8/8/PPPP4/R3K3 b - - 0 40"))

        game.timeout(color: .black)

        #expect(game.status == .gameOver(result: .win(.white, reason: .timeout)))
    }
}
