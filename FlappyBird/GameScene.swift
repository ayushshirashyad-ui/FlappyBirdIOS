import SpriteKit
import UIKit

final class GameScene: SKScene, SKPhysicsContactDelegate {
    private enum Phase {
        case ready
        case playing
        case over
    }

    private enum Physics {
        static let frog: UInt32 = 1 << 0
        static let world: UInt32 = 1 << 1
        static let pipe: UInt32 = 1 << 2
        static let score: UInt32 = 1 << 3
    }

    private let groundHeight: CGFloat = 118
    private let frogRadius: CGFloat = 18
    private let worldGravity: CGFloat = -7.5
    private let initialPipeSpeed: CGFloat = 95
    private let maxPipeSpeed: CGFloat = 240
    private let speedAcceleration: CGFloat = 2.4
    private let speedRampStartScore = 5
    private let minPipeSpacing: CGFloat = 240
    private let maxPipeSpacing: CGFloat = 290
    private let pipeGap: CGFloat = 176
    private let pipeWidth: CGFloat = 68
    private let tapImpulse: CGFloat = 250
    private let holdClimbDelay: CGFloat = 0.08
    private let holdClimbStart: CGFloat = 200
    private let holdClimbRamp: CGFloat = 360
    private let maxRiseSpeed: CGFloat = 520
    private let maxFallSpeed: CGFloat = -290

    private var phase: Phase = .ready
    private var score = 0
    private var frog: SKNode!
    private var scoreLabel: SKLabelNode!
    private var messageLabel: SKLabelNode!
    private var bestLabel: SKLabelNode!
    private var currentPipeSpeed: CGFloat = 95
    private var distanceSinceLastSpawn: CGFloat = 0
    private var lastUpdateTime: TimeInterval = 0
    private var isHolding = false
    private var holdElapsed: CGFloat = 0

    private var frogStartY: CGFloat {
        (groundHeight + size.height) * 0.5
    }

    private var bestScore: Int {
        get { UserDefaults.standard.integer(forKey: "bestScore") }
        set { UserDefaults.standard.set(newValue, forKey: "bestScore") }
    }

    override func didMove(to view: SKView) {
        view.isMultipleTouchEnabled = false
        backgroundColor = SKColor(red: 0.18, green: 0.32, blue: 0.22, alpha: 1)
        physicsWorld.contactDelegate = self
        physicsWorld.gravity = CGVector(dx: 0, dy: worldGravity)
        if frog == nil {
            setupOnce()
            resetRound(showReady: true)
        }
    }

    override func didChangeSize(_ oldSize: CGSize) {
        guard oldSize != size, size.width > 0, frog != nil else { return }
        removeAllChildren()
        removeAllActions()
        setupOnce()
        resetRound(showReady: phase != .playing)
    }

    func pressDown() {
        switch phase {
        case .ready:
            startRound()
            beginJump()
        case .playing:
            if !isHolding {
                beginJump()
            }
        case .over:
            resetRound(showReady: true)
        }
    }

    func pressUp() {
        isHolding = false
        holdElapsed = 0
    }

    override func update(_ currentTime: TimeInterval) {
        let dt = lastUpdateTime == 0 ? 0 : min(CGFloat(currentTime - lastUpdateTime), 0.05)
        lastUpdateTime = currentTime
        guard phase == .playing, let body = frog.physicsBody else { return }

        if isHolding {
            holdElapsed += dt
            applyHoldClimb(to: body)
        }

        let tilt = min(max(body.velocity.dy / 340, -1), 1) * 0.28
        frog.zRotation = tilt

        guard dt > 0 else { return }

        if score >= speedRampStartScore {
            currentPipeSpeed = min(maxPipeSpeed, currentPipeSpeed + speedAcceleration * dt)
        }
        let stepDistance = currentPipeSpeed * dt

        enumerateChildNodes(withName: "pipes") { node, _ in
            node.position.x -= stepDistance
            if node.position.x < -(self.pipeWidth + 40) {
                node.removeFromParent()
            }
        }

        distanceSinceLastSpawn += stepDistance
        let speedProgress = (currentPipeSpeed - initialPipeSpeed) / (maxPipeSpeed - initialPipeSpeed)
        let targetSpacing = minPipeSpacing + (maxPipeSpacing - minPipeSpacing) * speedProgress
        if distanceSinceLastSpawn >= targetSpacing {
            distanceSinceLastSpawn = 0
            spawnPipes()
        }
    }

    override func didSimulatePhysics() {
        guard phase == .playing, let body = frog.physicsBody else { return }
        if isHolding {
            applyHoldClimb(to: body)
        }
        if body.velocity.dy < maxFallSpeed {
            body.velocity = CGVector(dx: 0, dy: maxFallSpeed)
        }
    }

    func didBegin(_ contact: SKPhysicsContact) {
        let mask = contact.bodyA.categoryBitMask | contact.bodyB.categoryBitMask
        if mask == Physics.frog | Physics.world {
            return
        }
        if mask == Physics.frog | Physics.score {
            let sensor = contact.bodyA.categoryBitMask == Physics.score ? contact.bodyA.node : contact.bodyB.node
            sensor?.removeFromParent()
            score += 1
            scoreLabel.text = "\(score)"
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
            return
        }

        if phase == .playing {
            endRound()
        }
    }

    private func setupOnce() {
        addSwampBackdrop()
        addGround()
        addHUD()
        frog = makeFrog()
        addChild(frog)
    }

    private func resetRound(showReady: Bool) {
        enumerateChildNodes(withName: "pipes") { node, _ in
            node.removeFromParent()
        }
        currentPipeSpeed = initialPipeSpeed
        distanceSinceLastSpawn = 0
        lastUpdateTime = 0
        isHolding = false
        holdElapsed = 0

        score = 0
        scoreLabel.text = "0"
        bestLabel.text = "Best \(bestScore)"
        frog.removeAction(forKey: "idle")
        frog.setScale(1)
        frog.position = CGPoint(x: size.width * 0.30, y: frogStartY)
        frog.zRotation = 0
        frog.physicsBody?.velocity = .zero
        frog.physicsBody?.angularVelocity = 0
        frog.physicsBody?.isDynamic = !showReady
        physicsWorld.gravity = CGVector(dx: 0, dy: worldGravity)
        physicsWorld.speed = 1

        if showReady {
            phase = .ready
            messageLabel.text = "Tap to hop\nHold to jump higher"
            messageLabel.isHidden = false
            bestLabel.isHidden = false
            startIdleHover()
        }
    }

    private func startRound() {
        phase = .playing
        messageLabel.isHidden = true
        bestLabel.isHidden = true
        frog.removeAction(forKey: "idle")
        frog.setScale(1)
        frog.physicsBody?.isDynamic = true
        currentPipeSpeed = initialPipeSpeed
        distanceSinceLastSpawn = 120
    }

    private func endRound() {
        phase = .over
        isHolding = false
        holdElapsed = 0
        physicsWorld.speed = 0

        if score > bestScore {
            bestScore = score
        }
        bestLabel.text = "Best \(bestScore)"
        bestLabel.isHidden = false
        messageLabel.text = "You Suck\nTap to retry"
        messageLabel.isHidden = false
        UINotificationFeedbackGenerator().notificationOccurred(.error)
    }

    private func beginJump() {
        guard let body = frog.physicsBody else { return }
        isHolding = true
        holdElapsed = 0
        body.velocity = CGVector(dx: 0, dy: max(body.velocity.dy, 110))
        body.applyImpulse(CGVector(dx: 0, dy: tapImpulse))
        UIImpactFeedbackGenerator(style: .soft).impactOccurred()
    }

    private func applyHoldClimb(to body: SKPhysicsBody) {
        guard holdElapsed > holdClimbDelay else { return }
        let extra = holdElapsed - holdClimbDelay
        let target = min(holdClimbStart + extra * holdClimbRamp, maxRiseSpeed)
        if body.velocity.dy < target {
            body.velocity = CGVector(dx: 0, dy: target)
        }
    }

    private func startIdleHover() {
        frog.removeAction(forKey: "idle")
        let up = SKAction.moveBy(x: 0, y: 7, duration: 0.45)
        up.timingMode = .easeInEaseOut
        let down = SKAction.moveBy(x: 0, y: -7, duration: 0.45)
        down.timingMode = .easeInEaseOut
        frog.run(.repeatForever(.sequence([up, down])), withKey: "idle")
    }

    private func spawnPipes() {
        let playTop = size.height - 28
        let playBottom = groundHeight + 8
        let minCenter = playBottom + pipeGap / 2 + 24
        let maxCenter = playTop - pipeGap / 2 - 24
        guard maxCenter > minCenter else { return }
        let centerY = CGFloat.random(in: minCenter...maxCenter)

        let pair = SKNode()
        pair.name = "pipes"
        pair.zPosition = 4

        let topHeight = max(40, playTop - (centerY + pipeGap / 2))
        let bottomHeight = max(40, centerY - pipeGap / 2 - playBottom)

        let top = makeReed(height: topHeight, capAtBottom: true)
        top.position = CGPoint(x: 0, y: playTop - topHeight / 2)
        let bottom = makeReed(height: bottomHeight, capAtBottom: false)
        bottom.position = CGPoint(x: 0, y: playBottom + bottomHeight / 2)

        let sensor = SKNode()
        sensor.position = CGPoint(x: 0, y: centerY)
        sensor.physicsBody = SKPhysicsBody(rectangleOf: CGSize(width: 8, height: pipeGap))
        sensor.physicsBody?.isDynamic = false
        sensor.physicsBody?.categoryBitMask = Physics.score
        sensor.physicsBody?.contactTestBitMask = Physics.frog
        sensor.physicsBody?.collisionBitMask = 0

        pair.addChild(top)
        pair.addChild(bottom)
        pair.addChild(sensor)
        pair.position = CGPoint(x: size.width + pipeWidth, y: 0)
        addChild(pair)
    }

    private func makeReed(height: CGFloat, capAtBottom: Bool) -> SKNode {
        let node = SKNode()
        let body = SKShapeNode(rectOf: CGSize(width: pipeWidth, height: height), cornerRadius: 10)
        body.fillColor = SKColor(red: 0.22, green: 0.38, blue: 0.16, alpha: 1)
        body.strokeColor = SKColor(red: 0.10, green: 0.20, blue: 0.08, alpha: 1)
        body.lineWidth = 3
        node.addChild(body)

        let stripe = SKShapeNode(rectOf: CGSize(width: 8, height: height - 12), cornerRadius: 3)
        stripe.fillColor = SKColor(red: 0.30, green: 0.48, blue: 0.18, alpha: 1)
        stripe.strokeColor = .clear
        stripe.position = CGPoint(x: -12, y: 0)
        node.addChild(stripe)

        let cap = SKShapeNode(rectOf: CGSize(width: pipeWidth + 14, height: 22), cornerRadius: 8)
        cap.fillColor = SKColor(red: 0.18, green: 0.42, blue: 0.18, alpha: 1)
        cap.strokeColor = SKColor(red: 0.10, green: 0.20, blue: 0.08, alpha: 1)
        cap.lineWidth = 3
        cap.position = CGPoint(x: 0, y: capAtBottom ? -(height / 2) + 11 : (height / 2) - 11)
        node.addChild(cap)

        node.physicsBody = SKPhysicsBody(rectangleOf: CGSize(width: pipeWidth, height: height))
        node.physicsBody?.isDynamic = false
        node.physicsBody?.categoryBitMask = Physics.pipe
        node.physicsBody?.contactTestBitMask = Physics.frog
        node.physicsBody?.collisionBitMask = Physics.frog
        return node
    }

    private func makeFrog() -> SKNode {
        let node = SKNode()
        node.zPosition = 8
        node.name = "frog"

        let backLeg = SKShapeNode(ellipseOf: CGSize(width: 20, height: 12))
        backLeg.fillColor = SKColor(red: 0.18, green: 0.48, blue: 0.18, alpha: 1)
        backLeg.strokeColor = SKColor(red: 0.08, green: 0.28, blue: 0.10, alpha: 1)
        backLeg.lineWidth = 1.5
        backLeg.position = CGPoint(x: -11, y: -12)
        node.addChild(backLeg)

        let frontLeg = SKShapeNode(ellipseOf: CGSize(width: 16, height: 10))
        frontLeg.fillColor = SKColor(red: 0.20, green: 0.52, blue: 0.20, alpha: 1)
        frontLeg.strokeColor = SKColor(red: 0.08, green: 0.28, blue: 0.10, alpha: 1)
        frontLeg.lineWidth = 1.5
        frontLeg.position = CGPoint(x: 11, y: -12)
        node.addChild(frontLeg)

        let body = SKShapeNode(ellipseOf: CGSize(width: 36, height: 28))
        body.fillColor = SKColor(red: 0.28, green: 0.70, blue: 0.28, alpha: 1)
        body.strokeColor = SKColor(red: 0.10, green: 0.36, blue: 0.12, alpha: 1)
        body.lineWidth = 2.5
        node.addChild(body)

        let belly = SKShapeNode(ellipseOf: CGSize(width: 20, height: 14))
        belly.fillColor = SKColor(red: 0.70, green: 0.86, blue: 0.38, alpha: 1)
        belly.strokeColor = .clear
        belly.position = CGPoint(x: 1, y: -4)
        node.addChild(belly)

        for xOffset in [-5.0, 9.0] {
            let eyeWhite = SKShapeNode(circleOfRadius: 7)
            eyeWhite.fillColor = .white
            eyeWhite.strokeColor = SKColor(red: 0.10, green: 0.36, blue: 0.12, alpha: 1)
            eyeWhite.lineWidth = 1.6
            eyeWhite.position = CGPoint(x: xOffset, y: 14)
            node.addChild(eyeWhite)

            let pupil = SKShapeNode(circleOfRadius: 3)
            pupil.fillColor = .black
            pupil.strokeColor = .clear
            pupil.position = CGPoint(x: xOffset + 1.4, y: 14.5)
            node.addChild(pupil)
        }

        let mouth = SKShapeNode(rectOf: CGSize(width: 10, height: 3), cornerRadius: 1.5)
        mouth.fillColor = SKColor(red: 0.12, green: 0.32, blue: 0.12, alpha: 1)
        mouth.strokeColor = .clear
        mouth.position = CGPoint(x: 12, y: 0)
        node.addChild(mouth)

        node.physicsBody = SKPhysicsBody(circleOfRadius: frogRadius)
        node.physicsBody?.allowsRotation = false
        node.physicsBody?.mass = 1
        node.physicsBody?.restitution = 0
        node.physicsBody?.friction = 0.4
        node.physicsBody?.linearDamping = 0.35
        node.physicsBody?.categoryBitMask = Physics.frog
        node.physicsBody?.collisionBitMask = Physics.world | Physics.pipe
        node.physicsBody?.contactTestBitMask = Physics.world | Physics.pipe | Physics.score
        return node
    }

    private func addSwampBackdrop() {
        let sky = SKShapeNode(rectOf: CGSize(width: size.width * 2, height: size.height * 2))
        sky.fillColor = SKColor(red: 0.22, green: 0.38, blue: 0.28, alpha: 1)
        sky.strokeColor = .clear
        sky.position = CGPoint(x: size.width / 2, y: size.height / 2)
        sky.zPosition = -8
        addChild(sky)

        let haze = SKShapeNode(rectOf: CGSize(width: size.width * 2, height: size.height * 0.55))
        haze.fillColor = SKColor(red: 0.16, green: 0.28, blue: 0.20, alpha: 0.7)
        haze.strokeColor = .clear
        haze.position = CGPoint(x: size.width / 2, y: size.height * 0.28)
        haze.zPosition = -7
        addChild(haze)

        for i in 0..<7 {
            let reed = SKShapeNode(rectOf: CGSize(width: 5, height: CGFloat.random(in: 50...110)), cornerRadius: 2)
            reed.fillColor = SKColor(red: 0.14, green: 0.32, blue: 0.14, alpha: 0.85)
            reed.strokeColor = .clear
            reed.position = CGPoint(x: CGFloat(i) * (size.width / 6.5) + 18, y: groundHeight + 40)
            reed.zPosition = -5
            addChild(reed)
        }

        for _ in 0..<4 {
            let mist = SKShapeNode(ellipseOf: CGSize(width: CGFloat.random(in: 90...160), height: CGFloat.random(in: 22...36)))
            mist.fillColor = SKColor(red: 0.62, green: 0.72, blue: 0.52, alpha: 0.22)
            mist.strokeColor = .clear
            mist.position = CGPoint(
                x: CGFloat.random(in: 30...max(50, size.width - 30)),
                y: CGFloat.random(in: size.height * 0.42...size.height * 0.82)
            )
            mist.zPosition = -4
            addChild(mist)
        }
    }

    private func addGround() {
        let water = SKShapeNode(rectOf: CGSize(width: size.width * 2, height: 28))
        water.fillColor = SKColor(red: 0.12, green: 0.34, blue: 0.28, alpha: 1)
        water.strokeColor = .clear
        water.position = CGPoint(x: size.width / 2, y: groundHeight - 2)
        water.zPosition = 5
        addChild(water)

        let mud = SKShapeNode(rectOf: CGSize(width: size.width * 2, height: groundHeight))
        mud.fillColor = SKColor(red: 0.28, green: 0.22, blue: 0.12, alpha: 1)
        mud.strokeColor = .clear
        mud.position = CGPoint(x: size.width / 2, y: groundHeight / 2)
        mud.zPosition = 6
        addChild(mud)

        let moss = SKShapeNode(rectOf: CGSize(width: size.width * 2, height: 18))
        moss.fillColor = SKColor(red: 0.24, green: 0.48, blue: 0.18, alpha: 1)
        moss.strokeColor = .clear
        moss.position = CGPoint(x: size.width / 2, y: groundHeight - 6)
        moss.zPosition = 7
        addChild(moss)

        for i in 0..<5 {
            let pad = SKShapeNode(ellipseOf: CGSize(width: CGFloat.random(in: 28...44), height: 12))
            pad.fillColor = SKColor(red: 0.22, green: 0.52, blue: 0.22, alpha: 1)
            pad.strokeColor = SKColor(red: 0.10, green: 0.30, blue: 0.10, alpha: 1)
            pad.lineWidth = 1
            pad.position = CGPoint(x: 36 + CGFloat(i) * (size.width / 5), y: groundHeight + 8)
            pad.zPosition = 7
            addChild(pad)
        }

        let body = SKNode()
        body.position = CGPoint(x: size.width / 2, y: groundHeight / 2)
        body.physicsBody = SKPhysicsBody(rectangleOf: CGSize(width: size.width, height: groundHeight))
        body.physicsBody?.isDynamic = false
        body.physicsBody?.friction = 0.8
        body.physicsBody?.restitution = 0
        body.physicsBody?.categoryBitMask = Physics.world
        body.physicsBody?.contactTestBitMask = Physics.frog
        body.physicsBody?.collisionBitMask = Physics.frog
        addChild(body)

        let ceiling = SKNode()
        ceiling.position = CGPoint(x: size.width / 2, y: size.height + 8)
        ceiling.physicsBody = SKPhysicsBody(rectangleOf: CGSize(width: size.width, height: 20))
        ceiling.physicsBody?.isDynamic = false
        ceiling.physicsBody?.categoryBitMask = Physics.world
        ceiling.physicsBody?.contactTestBitMask = Physics.frog
        ceiling.physicsBody?.collisionBitMask = Physics.frog
        addChild(ceiling)
    }

    private func addHUD() {
        scoreLabel = SKLabelNode(fontNamed: "AvenirNext-Heavy")
        scoreLabel.fontSize = 44
        scoreLabel.fontColor = SKColor(red: 0.90, green: 0.95, blue: 0.72, alpha: 1)
        scoreLabel.position = CGPoint(x: size.width / 2, y: size.height - 92)
        scoreLabel.zPosition = 20
        scoreLabel.text = "0"
        scoreLabel.horizontalAlignmentMode = .center
        addChild(scoreLabel)

        messageLabel = SKLabelNode(fontNamed: "AvenirNext-Bold")
        messageLabel.fontSize = 24
        messageLabel.fontColor = SKColor(red: 0.92, green: 0.96, blue: 0.78, alpha: 1)
        messageLabel.numberOfLines = 2
        messageLabel.preferredMaxLayoutWidth = size.width - 40
        messageLabel.verticalAlignmentMode = .center
        messageLabel.horizontalAlignmentMode = .center
        messageLabel.position = CGPoint(x: size.width / 2, y: size.height * 0.72)
        messageLabel.zPosition = 20
        addChild(messageLabel)

        bestLabel = SKLabelNode(fontNamed: "AvenirNext-DemiBold")
        bestLabel.fontSize = 18
        bestLabel.fontColor = SKColor(red: 0.86, green: 0.92, blue: 0.68, alpha: 0.95)
        bestLabel.position = CGPoint(x: size.width / 2, y: size.height * 0.72 - 46)
        bestLabel.zPosition = 20
        addChild(bestLabel)
    }
}
