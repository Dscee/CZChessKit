import Testing
@testable import CZChessKit

@Suite struct MoveTreeTests {

    @Test func mainLineIsFirstChildren() throws {
        var tree = MoveTree()
        let ids = try add(["e2e4", "e7e5", "g1f3"], to: &tree)

        #expect(tree.mainLine == ids)
        #expect(tree.mainLine.map { tree[$0].san } == ["e4", "e5", "Nf3"])
        #expect(ids.allSatisfy(tree.isOnMainLine))
    }

    @Test func numbersAndColorsFollowThePosition() throws {
        var tree = MoveTree()
        let ids = try add(["e2e4", "e7e5", "g1f3"], to: &tree)

        #expect(ids.map { tree[$0].moveNumber } == [1, 1, 2])
        #expect(ids.map { tree[$0].color } == [.white, .black, .white])
    }

    @Test func startingWithBlackToMove() throws {
        let start = try #require(FEN.parse("rnbqkbnr/pppppppp/8/8/4P3/8/PPPP1PPP/RNBQKBNR b KQkq e3 0 1"))
        var tree = MoveTree(startPosition: start)
        let ids = try add(["e7e5", "g1f3"], to: &tree)

        #expect(tree[ids[0]].color == .black)
        #expect(tree[ids[0]].moveNumber == 1)
        #expect(tree[ids[1]].moveNumber == 2)
    }

    @Test func moveFromTheMiddleAddsVariationAndKeepsTheMainLine() throws {
        var tree = MoveTree()
        let main = try add(["e2e4", "e7e5", "g1f3", "b8c6"], to: &tree)

        let variation = try addMove("c7c5", after: main[0], to: &tree)

        #expect(tree.mainLine == main)
        #expect(tree[main[0]].children == [main[1], variation])
        #expect(!tree.isOnMainLine(variation))
        #expect(tree.siblingIndex(of: variation) == 1)
        #expect(tree[variation].san == "c5")
    }

    @Test func sameMoveTwiceReturnsTheExistingNode() throws {
        var tree = MoveTree()
        let main = try add(["e2e4", "e7e5"], to: &tree)

        let again = tree.addMove(uci: "e7e5", after: main[0])

        #expect(again == main[1])
        #expect(tree[main[0]].children == [main[1]])
    }

    @Test func alternativeFirstMoveHangsOffTheRoot() throws {
        var tree = MoveTree()
        let main = try add(["e2e4", "e7e5"], to: &tree)

        let d4 = try addMove("d2d4", after: tree.rootID, to: &tree)

        #expect(tree.root.children == [main[0], d4])
        #expect(tree[d4].parentID == tree.rootID)
        #expect(tree.path(to: d4) == [d4])
    }

    @Test func illegalMoveIsRejected() {
        var tree = MoveTree()

        #expect(tree.addMove(uci: "e2e5", after: tree.rootID) == nil)
        #expect(tree.addMove(uci: "e7e5", after: tree.rootID) == nil)
        #expect(tree.isEmpty)
    }

    @Test func lineThroughAVariationFollowsItsFirstChildren() throws {
        var tree = MoveTree()
        let main = try add(["e2e4", "e7e5", "g1f3"], to: &tree)
        let c5 = try addMove("c7c5", after: main[0], to: &tree)
        let nf3 = try addMove("g1f3", after: c5, to: &tree)
        let d6 = try addMove("d7d6", after: nf3, to: &tree)

        #expect(tree.path(to: nf3) == [main[0], c5, nf3])
        #expect(tree.line(through: c5) == [main[0], c5, nf3, d6])
        #expect(tree.subtreeSize(of: c5) == 3)
        #expect(tree.isAncestor(c5, of: d6))
        #expect(!tree.isAncestor(main[1], of: d6))
    }

    @Test func promoteMakesTheWholeLineMain() throws {
        var tree = MoveTree()
        let main = try add(["e2e4", "e7e5", "g1f3", "b8c6"], to: &tree)
        let c5 = try addMove("c7c5", after: main[0], to: &tree)
        let nf3 = try addMove("g1f3", after: c5, to: &tree)
        let nc3 = try addMove("b1c3", after: c5, to: &tree)

        tree.promoteToMainLine(nc3)

        #expect(tree.mainLine == [main[0], c5, nc3])
        #expect(tree[main[0]].children == [c5, main[1]])
        #expect(tree[c5].children == [nc3, nf3])
        #expect(tree.isOnMainLine(nc3))
        #expect(!tree.isOnMainLine(main[1]))
    }

    @Test func moveVariationUpSwapsWithThePreviousVariationOnly() throws {
        var tree = MoveTree()
        let main = try add(["e2e4", "e7e5"], to: &tree)
        let c5 = try addMove("c7c5", after: main[0], to: &tree)
        let e6 = try addMove("e7e6", after: main[0], to: &tree)

        tree.moveVariationUp(c5)
        #expect(tree[main[0]].children == [main[1], c5, e6])

        tree.moveVariationUp(e6)
        #expect(tree[main[0]].children == [main[1], e6, c5])
    }

    @Test func removeDropsTheSubtreeAndReturnsTheParent() throws {
        var tree = MoveTree()
        let main = try add(["e2e4", "e7e5", "g1f3"], to: &tree)
        let c5 = try addMove("c7c5", after: main[0], to: &tree)
        let nf3 = try addMove("g1f3", after: c5, to: &tree)

        let parent = tree.remove(c5)

        #expect(parent == main[0])
        #expect(tree[main[0]].children == [main[1]])
        #expect(!tree.contains(c5))
        #expect(!tree.contains(nf3))
        #expect(tree.mainLine == main)
    }

    @Test func removingAMainLineMoveCutsTheGameThere() throws {
        var tree = MoveTree()
        let main = try add(["e2e4", "e7e5", "g1f3"], to: &tree)
        let c5 = try addMove("c7c5", after: main[0], to: &tree)

        tree.remove(main[1])

        #expect(tree.mainLine == [main[0], c5])
    }

    @Test func sanUsesDisambiguationAndCheckSuffix() throws {
        let start = try #require(FEN.parse("4k3/8/8/8/8/8/8/R4RK1 w - - 0 1"))
        var tree = MoveTree(startPosition: start)

        let rd1 = try addMove("a1d1", after: tree.rootID, to: &tree)
        #expect(tree[rd1].san == "Rad1")

        let check = try addMove("f1f8", after: tree.rootID, to: &tree)
        #expect(tree[check].san == "Rf8+")
    }

    @Test func promotionNeedsThePiece() throws {
        let start = try #require(FEN.parse("8/P6k/8/8/8/8/8/K7 w - - 0 1"))
        var tree = MoveTree(startPosition: start)

        let knight = try addMove("a7a8n", after: tree.rootID, to: &tree)
        let queen = try addMove("a7a8q", after: tree.rootID, to: &tree)

        #expect(tree[knight].san == "a8=N")
        #expect(tree[queen].san == "a8=Q")
        #expect(tree.root.children == [knight, queen])
    }

    // MARK: - Helpers

    private func addMove(_ uci: String, after parent: MoveTree.NodeID, to tree: inout MoveTree) throws -> MoveTree.NodeID {
        let id = tree.addMove(uci: uci, after: parent)
        return try #require(id, "\(uci) is not legal")
    }

    private func add(_ moves: [String], to tree: inout MoveTree) throws -> [MoveTree.NodeID] {
        var parent = tree.rootID
        var ids: [MoveTree.NodeID] = []
        for uci in moves {
            parent = try addMove(uci, after: parent, to: &tree)
            ids.append(parent)
        }
        return ids
    }
}
