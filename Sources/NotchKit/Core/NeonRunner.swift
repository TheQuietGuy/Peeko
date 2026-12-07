import Foundation

/// Neon Runner, the notch's one-button game: a runner on a neon floor jumps over blocks that come
/// faster as the score climbs. Pure state, stepped by time, so it's testable and the view only
/// draws it. Units are points on a 300 × 80 field; y is height above the floor.
public struct NeonRunner: Equatable, Sendable {
    public static let width = 300.0
    public static let runnerX = 40.0
    public static let runnerSize = 12.0
    public static let blockWidth = 10.0
    static let gravity = 900.0
    static let jumpSpeed = 330.0

    public struct Block: Equatable, Sendable {
        public var x: Double
        public var height: Double
    }

    public var y = 0.0
    var velocity = 0.0
    public var blocks: [Block] = []
    /// Points: one per tenth of a second survived.
    public private(set) var score = 0
    public private(set) var isOver = false
    var time = 0.0
    var nextBlock = 1.2
    /// Deterministic "random" for block heights and gaps, so a test run repeats.
    var seed: UInt64

    public init(seed: UInt64 = 1) { self.seed = seed }

    /// Blocks come at 150 points a second, rising to 330.
    public var speed: Double { min(330, 150 + Double(score) * 0.6) }

    /// Only from the floor: no double jumps.
    public mutating func jump() {
        guard !isOver, y == 0 else { return }
        velocity = Self.jumpSpeed
    }

    public mutating func step(_ dt: Double) {
        guard !isOver, dt > 0 else { return }
        let dt = min(dt, 1 / 20)  // a stalled frame shouldn't teleport anything
        time += dt
        score = Int(time * 10)
        velocity -= Self.gravity * dt
        y = max(0, y + velocity * dt)
        if y == 0 { velocity = 0 }
        for index in blocks.indices { blocks[index].x -= speed * dt }
        blocks.removeAll { $0.x < -Self.blockWidth }
        nextBlock -= dt
        if nextBlock <= 0 {
            blocks.append(Block(x: Self.width, height: 10 + Double(random() % 13)))
            nextBlock = 0.75 + Double(random() % 90) / 100
        }
        let left = Self.runnerX, right = Self.runnerX + Self.runnerSize
        isOver = blocks.contains { $0.x < right - 2 && $0.x + Self.blockWidth > left + 2 && y < $0.height - 1 }
    }

    private mutating func random() -> UInt64 {
        seed = seed &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
        return seed >> 33
    }
}
