import SceneKit
import SwiftUI
import simd

/// Thân hình đứng hai chân của một linh thú: đầu, đuôi và màu của nó, mặc đồ thể thao.
/// Mỗi khúc tay chân là một khối đặt giữa hai khớp, nên chỉ cần `Pose` là đủ để dựng.
final class AthleteRig {
    struct Kit { let shirt, shorts, shoes: UIColor; var gloves: UIColor?; var isBare = false }

    let node = SCNNode()
    let racket = SCNNode()
    private let torso = SCNNode(), pelvis = SCNNode(), head = SCNNode()
    private var limbs: [(upper: SCNNode, lower: SCNNode, tip: SCNNode)] = []  // tay phải, tay trái, chân phải, chân trái
    private let sweat = SCNParticleSystem()

    init(_ beast: Beast, _ look: Look, kit: Kit) {
        let skin = StageScene.dark(beast.color("B")), shade = StageScene.dark(beast.color("D")), gold = StageScene.dark(beast.color("G"))
        let belly = StageScene.dark(beast.color("L")), white = UIColor(white: 0.93, alpha: 1)
        let shirt = kit.isBare ? skin : kit.shirt

        // Thân: ngực rộng hơn bụng, vạch trắng hai bên áo.
        torso.addChildNode(Self.box([0.36, 0.44, 0.6], shirt, at: [0, 0.18, 0]))
        torso.addChildNode(Self.box([0.32, 0.4, 0.5], shirt, at: [0, -0.2, 0]))
        if kit.isBare {
            torso.addChildNode(Self.box([0.03, 0.6, 0.34], belly, at: [0.18, 0.02, 0]))
        } else {
            for z in [-0.305, 0.305] { torso.addChildNode(Self.box([0.12, 0.44, 0.02], white, at: [0, 0.18, z])) }
            // Số áo ghép từ ô vuông.
            for (y, z) in [(0.3, -0.06), (0.3, 0), (0.3, 0.06), (0.24, 0.06), (0.18, 0.06), (0.18, 0), (0.12, 0.06), (0.06, 0.06), (0.06, 0), (0.06, -0.06)] {
                torso.addChildNode(Self.box([0.02, 0.06, 0.06], white, at: [0.185, y, -z]))
                torso.addChildNode(Self.box([0.02, 0.06, 0.06], white, at: [-0.185, y, z]))
            }
        }
        torso.addChildNode(Self.box([0.2, 0.14, 0.2], skin, at: [0, 0.44, 0]))
        Self.addBack(of: beast, to: torso, skin: skin, shade: shade, gold: gold)

        pelvis.addChildNode(Self.box([0.34, 0.24, 0.5], kit.shorts, at: [0, -0.02, 0]))
        for i in 0..<4 {
            let tail = Self.box([0.16, 0.13, 0.13], i == 3 ? gold : i.isMultiple(of: 2) ? shade : skin, at: [-0.22 - 0.13 * Double(i), 0.02 + 0.07 * Double(i * i) / 2, 0])
            pelvis.addChildNode(tail)
        }

        for i in 0..<4 {
            let isArm = i < 2, width = isArm ? 0.15 : 0.19, length = isArm ? Pose.upperArm : Pose.thigh
            let upper = Self.box([width, length + 0.06, width], isArm ? (kit.isBare ? skin : shirt) : kit.shorts)
            // Tay áo và ống quần chỉ phủ nửa trên; nửa dưới là da.
            upper.addChildNode(Self.box([width * 0.96, length * 0.5, width * 0.96], skin, at: [0, length * 0.3, 0]))
            if isArm || !kit.isBare { upper.geometry = SCNBox(width: width * 1.12, height: length * 0.62, length: width * 1.12, chamferRadius: 0) }
            upper.geometry?.materials = [Self.matte(isArm ? shirt : kit.shorts)]
            upper.pivot = SCNMatrix4MakeTranslation(0, Float(length * 0.17), 0)
            let lower = Self.box([width * 0.86, length + 0.02, width * 0.86], skin)
            let tip = SCNNode()
            if isArm {
                tip.addChildNode(Self.box(kit.gloves == nil ? [0.17, 0.17, 0.15] : [0.27, 0.25, 0.24], kit.gloves ?? skin))
                lower.addChildNode(Self.box([width * 0.95, 0.07, width * 0.95], white, at: [0, 0.15, 0]))  // băng cổ tay
            } else {
                lower.addChildNode(Self.box([width * 0.95, 0.16, width * 0.95], white, at: [0, 0.18, 0]))  // tất
                tip.addChildNode(Self.box([0.36, 0.12, 0.2], kit.shoes, at: [0.07, -0.02, 0]))
                tip.addChildNode(Self.box([0.38, 0.05, 0.22], white, at: [0.07, -0.09, 0]))
            }
            for n in [upper, lower, tip] { node.addChildNode(n) }
            limbs.append((upper, lower, tip))
        }

        head.addChildNode(Self.face(beast, look))
        let drops = SCNNode()
        drops.position = SCNVector3(0, 0.3, 0)
        sweat.birthRate = 0
        sweat.particleLifeSpan = 0.55
        sweat.particleVelocity = 1.5
        sweat.particleVelocityVariation = 0.6
        sweat.spreadingAngle = 80
        sweat.emittingDirection = SCNVector3(-0.4, 1, 0)
        sweat.acceleration = SCNVector3(0, -5, 0)
        sweat.particleSize = 0.035
        sweat.particleColor = UIColor(red: 0.62, green: 0.86, blue: 1, alpha: 1)
        sweat.particleImage = StageScene.square
        sweat.isLightingEnabled = false
        sweat.isLocal = false
        drops.addParticleSystem(sweat)
        head.addChildNode(drops)
        racket.isHidden = true
        for n in [torso, pelvis, head, racket] { node.addChildNode(n) }
        apply(Athlete(), effort: 0)
    }

    static func matte(_ color: UIColor) -> SCNMaterial {
        let m = SCNMaterial()
        m.lightingModel = .lambert
        m.diffuse.contents = color
        return m
    }

    static func box(_ size: SIMD3<Double>, _ color: UIColor, at p: SIMD3<Double> = .zero) -> SCNNode {
        let shape = SCNBox(width: size.x, height: size.y, length: size.z, chamferRadius: 0)
        shape.materials = [matte(color)]
        let node = SCNNode(geometry: shape)
        node.simdPosition = SIMD3<Float>(p)
        return node
    }

    /// Đầu cắt từ chính hình linh thú, gồm sừng, mào và mũ, để vẫn nhận ra là con nào.
    private static func face(_ beast: Beast, _ look: Look) -> SCNNode {
        let rows = beast.dressedRows(form: look.form).map(Array.init)
        var eye = (x: 0, y: 0)
        for (y, row) in rows.enumerated() { for (x, c) in row.enumerated() where c == "E" && x >= eye.x { eye = (x, y) } }
        var cells: [(SIMD3<Int>, Character)] = []
        for (y, row) in rows.enumerated() where y <= eye.y + 2 {
            for (x, c) in row.enumerated() where c != "." && x >= eye.x - 3 {
                let isTrim = c == "G" || c == "W"
                for z in (isTrim ? -1...1 : -2...2) {
                    // Mắt chỉ nằm ở hai bên mặt.
                    if c == "E" { cells.append((SIMD3(x - eye.x, eye.y - y, z), abs(z) == 2 ? "E" : beast == .turtle ? "L" : "B")) }
                    else { cells.append((SIMD3(x - eye.x, eye.y - y, z), c)) }
                }
            }
        }
        let geometry = StageScene.mesh(cells) { matte(StageScene.dark(beast.color($0))) }
        let node = SCNNode(geometry: geometry), size: Float = 0.115
        node.simdScale = SIMD3(repeating: size)
        node.simdPosition = SIMD3(0.5, 2, -0.5) * size
        return node
    }

    /// Dấu riêng sau lưng: mai của Quy, cánh của Phụng, bờm của Lân, gai của Rồng.
    private static func addBack(of beast: Beast, to torso: SCNNode, skin: UIColor, shade: UIColor, gold: UIColor) {
        switch beast {
        case .turtle:
            torso.addChildNode(box([0.16, 0.72, 0.66], shade, at: [-0.25, 0.04, 0]))
            torso.addChildNode(box([0.1, 0.5, 0.46], skin, at: [-0.36, 0.04, 0]))
            for (y, z) in [(0.18, -0.12), (0.18, 0.12), (-0.08, 0)] { torso.addChildNode(box([0.05, 0.12, 0.12], gold, at: [-0.42, y, z])) }
        case .phoenix:
            for side in [-1.0, 1.0] {
                for i in 0..<4 {
                    let feather = box([0.07, 0.5 - 0.08 * Double(i), 0.13], i == 3 ? gold : i.isMultiple(of: 2) ? shade : skin, at: [-0.24, 0.12 - 0.05 * Double(i), side * (0.1 + 0.12 * Double(i))])
                    torso.addChildNode(feather)
                }
            }
        case .qilin:
            for i in 0..<4 { torso.addChildNode(box([0.14, 0.15, 0.2], i.isMultiple(of: 2) ? shade : gold, at: [-0.23, 0.42 - 0.17 * Double(i), 0])) }
        case .dragon:
            for i in 0..<4 { torso.addChildNode(box([0.13, 0.11, 0.1], gold, at: [-0.23, 0.36 - 0.2 * Double(i), 0])) }
        }
    }

    // MARK: Đặt tư thế

    private func place(_ node: SCNNode, _ a: Point, _ b: Point) {
        let d = simd_normalize(SIMD3<Float>(b - a))
        node.simdPosition = SIMD3<Float>((a + b) / 2)
        // Quay từ trục đứng; ngược hẳn chiều thì trục quay không xác định nên chọn trục z.
        node.simdOrientation = d.y < -0.9999 ? simd_quatf(angle: .pi, axis: [0, 0, 1]) : simd_quatf(from: [0, 1, 0], to: d)
    }

    func apply(_ f: Athlete, effort: Double) {
        let p = f.pose, up = p.up, side = p.side, front = simd_cross(up, side)
        node.simdPosition = SIMD3<Float>(f.at)
        node.eulerAngles.y = Float(f.yaw)
        let body = simd_quatf(simd_float3x3(SIMD3<Float>(front), SIMD3<Float>(up), SIMD3<Float>(side)))
        torso.simdPosition = SIMD3<Float>(p.hips + up * 0.46)
        torso.simdOrientation = body
        pelvis.simdPosition = SIMD3<Float>(p.hips)
        pelvis.simdOrientation = simd_slerp(simd_quatf(simd_float3x3(SIMD3<Float>(simd_cross(up, [0, 0, 1])), SIMD3<Float>(up), [0, 0, 1])).normalized, body, 0.35)
        // Cổ nối theo thân, còn mặt giữ hướng nhìn riêng.
        head.simdPosition = SIMD3<Float>(p.neck + up * 0.16)
        head.simdOrientation = simd_quatf(angle: Float(p.look), axis: [0, 0, 1])

        for i in 0..<4 {
            let isArm = i < 2, s = i % 2, start = isArm ? p.shoulder(s) : p.hip(s), limb = isArm ? p.arm(s) : p.leg(s)
            place(limbs[i].upper, start, limb.joint)
            place(limbs[i].lower, limb.joint, limb.end)
            let tip = limbs[i].tip
            if isArm {
                tip.simdPosition = SIMD3<Float>(limb.end)
                tip.simdOrientation = limbs[i].lower.simdOrientation
            } else {
                // Đứng trên sàn thì bàn chân phẳng; nhấc lên thì xoay theo ống chân.
                tip.simdPosition = SIMD3<Float>(limb.end)
                let shin = simd_normalize(limb.joint - limb.end), lifted = min(1, max(0, (limb.end.y - 0.12) / 0.25))
                let flat = simd_normalize(simd_mix(Point(0, 1, 0), shin, Point(repeating: lifted * 0.85)))
                tip.simdOrientation = flat.y < -0.99 ? simd_quatf(angle: .pi, axis: [0, 0, 1]) : simd_quatf(from: [0, 1, 0], to: SIMD3<Float>(flat))
            }
        }
        if let dir = f.racket {
            racket.isHidden = false
            racket.simdPosition = SIMD3<Float>(p.arm(0).end)
            racket.simdOrientation = simd_quatf(from: [0, 1, 0], to: SIMD3<Float>(simd_normalize(dir)))
        }
        sweat.birthRate = effort > 0.5 ? CGFloat(26 * (effort - 0.5)) : 0
    }
}
