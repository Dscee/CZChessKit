import Testing
@testable import CZChessKit

@Suite struct CastlingTests {

    private let generator = MoveGenerator()

    /// Parses a FEN and then forces castling rights back on, bypassing the
    /// FEN sanitising, so the generator's own board checks are exercised.
    private func position(_ fen: String, forcing rights: CastlingRights) throws -> Position {
        var position = try #require(FEN.parse(fen))
        position.castlingRights = rights
        return position
    }

    private func castlingMoves(in position: Position) -> [Move] {
        generator.generateMoves(for: position).filter { $0.castling != nil }
    }

    // MARK: - Normal castling

    @Test func bothSidesAvailableWhenKingAndRooksAreHome() throws {
        let position = try #require(FEN.parse("r3k2r/8/8/8/8/8/8/R3K2R w KQkq - 0 1"))
        #expect(position.castlingRights == .initial)

        let moves = castlingMoves(in: position)
        #expect(Set(moves.map(\.uci)) == ["e1g1", "e1c1"])
    }

    @Test func kingsideCastlingMovesRookAndClearsRights() throws {
        let position = try #require(FEN.parse("r3k2r/8/8/8/8/8/8/R3K2R w KQkq - 0 1"))
        let castle = try #require(castlingMoves(in: position).first { $0.castling == .kingside })

        let after = position.applying(castle)
        #expect(after.board.piece(at: .g1) == Piece(type: .king, color: .white))
        #expect(after.board.piece(at: .f1) == Piece(type: .rook, color: .white))
        #expect(after.board.piece(at: .h1) == nil)
        #expect(after.board.piece(at: .e1) == nil)
        #expect(after.castlingRights.fen == "kq")
    }

    @Test func blackQueensideCastling() throws {
        let position = try #require(FEN.parse("r3k2r/8/8/8/8/8/8/R3K2R b KQkq - 0 1"))
        let castle = try #require(castlingMoves(in: position).first { $0.castling == .queenside })
        #expect(castle.uci == "e8c8")

        let after = position.applying(castle)
        #expect(after.board.piece(at: .c8) == Piece(type: .king, color: .black))
        #expect(after.board.piece(at: .d8) == Piece(type: .rook, color: .black))
        #expect(after.board.piece(at: .a8) == nil)
    }

    // MARK: - King off its home square

    @Test func kingOffE1WithKingsideRightsCannotCastle() throws {
        let fen = "4k3/8/8/8/8/8/8/3K3R w K - 0 1"
        let position = try self.position(fen, forcing: .initial)

        #expect(castlingMoves(in: position).isEmpty)
        #expect(!generator.generateMoves(for: position).contains { $0.uci == "d1f1" || $0.uci == "d1g1" })
    }

    @Test func fenDropsRightsWhenKingIsOffItsHomeSquare() throws {
        let position = try #require(FEN.parse("4k3/8/8/8/8/8/8/3K3R w K - 0 1"))
        #expect(!position.castlingRights.whiteKingside)
        #expect(FEN.generate(from: position) == "4k3/8/8/8/8/8/8/3K3R w - - 0 1")
    }

    @Test func mismatchedKQkqFromPuzzleDataIsCleared() throws {
        // Kings and rooks nowhere near their home squares, yet `KQkq`
        let position = try #require(FEN.parse("6k1/5ppp/8/8/8/8/5PPP/1R4K1 w KQkq - 0 1"))
        #expect(position.castlingRights == .none)
        #expect(castlingMoves(in: position).isEmpty)
    }

    // MARK: - Rook missing from its corner

    @Test func missingH1RookPreventsKingsideOnly() throws {
        let fen = "4k3/8/8/8/8/8/8/R3K3 w KQ - 0 1"
        let position = try self.position(fen, forcing: .initial)

        let moves = castlingMoves(in: position)
        #expect(moves.map(\.uci) == ["e1c1"])
    }

    @Test func fenDropsRightsWhenRookIsMissing() throws {
        let position = try #require(FEN.parse("4k3/8/8/8/8/8/8/R3K3 w KQ - 0 1"))
        #expect(position.castlingRights.fen == "Q")
    }

    @Test func opponentRookOnCornerDoesNotCount() throws {
        // Black rook on a1; the white king is not in check (b1–d1 blocked by the knight)
        let fen = "4k3/8/8/8/8/8/8/rN2K3 w Q - 0 1"
        let position = try self.position(fen, forcing: .initial)

        #expect(castlingMoves(in: position).isEmpty)
        #expect(try #require(FEN.parse(fen)).castlingRights == .none)
    }

    // MARK: - Position.applying with no rook

    @Test func applyingCastlingWithoutRookLeavesOtherPiecesAlone() throws {
        // A castling-flagged move that was never validated; h1 is empty and a knight sits on f1
        let position = try #require(FEN.parse("4k3/8/8/8/8/8/8/4KN2 w - - 0 1"))
        let move = Move(from: .e1, to: .g1, piece: Piece(type: .king, color: .white), castling: .kingside)

        let after = position.applying(move)
        #expect(after.board.piece(at: .g1) == Piece(type: .king, color: .white))
        #expect(after.board.piece(at: .f1) == Piece(type: .knight, color: .white))
        #expect(after.board.piece(at: .h1) == nil)
    }

    @Test func uciTwoFileKingMoveOffHomeSquareIsNotCastling() throws {
        // King on d1 "moving" to f1: before the fix this was flagged as castling and
        // applying it moved h1 onto f1, wiping out the king.
        let position = try #require(FEN.parse("4k3/8/8/8/8/8/8/3K3R w - - 0 1"))
        let move = try #require(UCI.parse("d1f1", position: position))
        #expect(move.castling == nil)

        let after = position.applying(move)
        #expect(after.board.piece(at: .f1) == Piece(type: .king, color: .white))
        #expect(after.board.piece(at: .h1) == Piece(type: .rook, color: .white))
    }
}
