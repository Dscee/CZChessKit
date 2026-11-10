//
//  MoveTree.swift
//  CZChessKit
//

import Foundation

// MARK: - MoveTree

/// A game with variations: every node is a position reached by one move,
/// and a node can have several continuations.
///
/// The first child of a node continues its line; the other children are
/// variations of that first child. Following first children from the root
/// gives the main line.
public struct MoveTree: Equatable {

    public typealias NodeID = Int

    public struct Node: Equatable {
        public let id: NodeID
        /// `nil` for the root.
        public let parentID: NodeID?
        /// The move that led here; `nil` for the root.
        public let move: Move?
        /// SAN of `move`, empty for the root.
        public let san: String
        /// Number of the move as written in notation, e.g. `12` for `12. e4` and `12… e5`.
        public let moveNumber: Int
        /// The side that made `move`.
        public let color: Color
        /// Position after `move`.
        public let position: Position
        /// Continuations; the first one is the main continuation.
        public internal(set) var children: [NodeID]

        public var isRoot: Bool { parentID == nil }
    }

    public let rootID: NodeID = 0

    private var nodes: [NodeID: Node]
    private var nextID: NodeID = 1

    public init(startPosition: Position = .initial) {
        nodes = [
            0: Node(
                id: 0,
                parentID: nil,
                move: nil,
                san: "",
                moveNumber: startPosition.fullmoveNumber,
                color: startPosition.activeColor.opposite,
                position: startPosition,
                children: []
            )
        ]
    }

    // MARK: - Access

    public var root: Node { self[rootID] }

    public var startPosition: Position { root.position }

    public subscript(id: NodeID) -> Node {
        guard let node = nodes[id] else {
            preconditionFailure("MoveTree has no node \(id)")
        }
        return node
    }

    public func contains(_ id: NodeID) -> Bool {
        nodes[id] != nil
    }

    public var isEmpty: Bool {
        root.children.isEmpty
    }

    // MARK: - Adding moves

    /// Adds `move` after the node `parentID` and returns the new node.
    /// If the same move is already a continuation of that node, returns it instead.
    ///
    /// `move` must be legal in the parent's position.
    @discardableResult
    public mutating func add(_ move: Move, after parentID: NodeID) -> NodeID {
        let parent = self[parentID]

        if let existing = parent.children.first(where: { isSameMove(self[$0].move, move) }) {
            return existing
        }

        let id = nextID
        nextID += 1

        nodes[id] = Node(
            id: id,
            parentID: parentID,
            move: move,
            san: SAN.generate(move: move, position: parent.position),
            moveNumber: parent.position.fullmoveNumber,
            color: parent.position.activeColor,
            position: parent.position.applying(move),
            children: []
        )
        nodes[parentID]?.children.append(id)
        return id
    }

    /// Adds the legal move `from` → `to` after `parentID`.
    /// Returns `nil` if there is no such legal move.
    @discardableResult
    public mutating func addMove(
        from: Square,
        to: Square,
        promotion: PieceType? = nil,
        after parentID: NodeID
    ) -> NodeID? {
        let position = self[parentID].position
        guard let move = MoveValidator().findLegalMove(from: from, to: to, promotion: promotion, in: position) else {
            return nil
        }
        return add(move, after: parentID)
    }

    /// Adds a move given in UCI (`"e2e4"`, `"e7e8q"`) after `parentID`.
    /// Returns `nil` if the move is not legal there.
    @discardableResult
    public mutating func addMove(uci: String, after parentID: NodeID) -> NodeID? {
        let chars = Array(uci)
        guard chars.count == 4 || chars.count == 5,
              let from = Square(String(chars[0...1])),
              let to = Square(String(chars[2...3])) else {
            return nil
        }
        let promotion: PieceType? = chars.count == 5 ? Self.promotionPiece(chars[4]) : nil
        if chars.count == 5, promotion == nil { return nil }
        return addMove(from: from, to: to, promotion: promotion, after: parentID)
    }

    // MARK: - Lines

    /// Nodes from the first move to `id`, root excluded.
    public func path(to id: NodeID) -> [NodeID] {
        var result: [NodeID] = []
        var current: NodeID? = id
        while let nodeID = current, let node = nodes[nodeID], !node.isRoot {
            result.append(nodeID)
            current = node.parentID
        }
        return result.reversed()
    }

    /// First children after `id`, until the end of the line.
    public func mainContinuation(after id: NodeID) -> [NodeID] {
        var result: [NodeID] = []
        var current = self[id]
        while let next = current.children.first {
            result.append(next)
            current = self[next]
        }
        return result
    }

    /// The whole line `id` belongs to: its path plus its main continuation.
    public func line(through id: NodeID) -> [NodeID] {
        path(to: id) + mainContinuation(after: id)
    }

    /// Nodes of the main line, root excluded.
    public var mainLine: [NodeID] {
        mainContinuation(after: rootID)
    }

    public var mainLineMoves: [Move] {
        mainLine.compactMap { self[$0].move }
    }

    /// Whether `id` and all its ancestors are first children.
    public func isOnMainLine(_ id: NodeID) -> Bool {
        var current = self[id]
        while let parentID = current.parentID {
            let parent = self[parentID]
            if parent.children.first != current.id { return false }
            current = parent
        }
        return true
    }

    /// Position of `id` among its parent's children; 0 is the main continuation.
    public func siblingIndex(of id: NodeID) -> Int {
        guard let parentID = self[id].parentID else { return 0 }
        return self[parentID].children.firstIndex(of: id) ?? 0
    }

    /// Number of moves in the subtree that starts at `id`, `id` included.
    public func subtreeSize(of id: NodeID) -> Int {
        let node = self[id]
        return (node.isRoot ? 0 : 1) + node.children.reduce(0) { $0 + subtreeSize(of: $1) }
    }

    /// Whether `ancestor` is `id` or lies on the path to it.
    public func isAncestor(_ ancestor: NodeID, of id: NodeID) -> Bool {
        var current: NodeID? = id
        while let nodeID = current {
            if nodeID == ancestor { return true }
            current = nodes[nodeID]?.parentID
        }
        return false
    }

    // MARK: - Editing

    /// Makes the line through `id` the main line: `id` and every ancestor
    /// become the first child of their parent.
    public mutating func promoteToMainLine(_ id: NodeID) {
        var current = self[id]
        while let parentID = current.parentID {
            if var children = nodes[parentID]?.children,
               let index = children.firstIndex(of: current.id), index > 0 {
                children.remove(at: index)
                children.insert(current.id, at: 0)
                nodes[parentID]?.children = children
            }
            current = self[parentID]
        }
    }

    /// Swaps the variation `id` with the one before it.
    /// Does nothing for the main continuation or the first variation,
    /// use `promoteToMainLine` to make a variation the main one.
    public mutating func moveVariationUp(_ id: NodeID) {
        guard let parentID = self[id].parentID,
              var children = nodes[parentID]?.children,
              let index = children.firstIndex(of: id), index > 1 else {
            return
        }
        children.swapAt(index, index - 1)
        nodes[parentID]?.children = children
    }

    /// Removes `id` and everything after it. Returns the parent of `id`.
    /// The root cannot be removed; for it this returns `rootID` and does nothing.
    @discardableResult
    public mutating func remove(_ id: NodeID) -> NodeID {
        guard let parentID = self[id].parentID else { return rootID }
        nodes[parentID]?.children.removeAll { $0 == id }
        removeSubtree(id)
        return parentID
    }

    // MARK: - Private

    private mutating func removeSubtree(_ id: NodeID) {
        guard let node = nodes.removeValue(forKey: id) else { return }
        node.children.forEach { removeSubtree($0) }
    }

    private func isSameMove(_ lhs: Move?, _ rhs: Move) -> Bool {
        guard let lhs else { return false }
        return lhs.from == rhs.from && lhs.to == rhs.to && lhs.promotion == rhs.promotion
    }

    private static func promotionPiece(_ char: Character) -> PieceType? {
        switch char.lowercased() {
        case "q": return .queen
        case "r": return .rook
        case "b": return .bishop
        case "n": return .knight
        default: return nil
        }
    }

    public static func == (lhs: MoveTree, rhs: MoveTree) -> Bool {
        lhs.nodes == rhs.nodes
    }
}
