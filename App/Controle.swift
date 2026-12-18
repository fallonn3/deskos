import SwiftUI
import UIKit

/// O iPhone quando há um monitor: vira trackpad, botões de clique e teclado.
struct Controle: View {
    let mesa = Mesa.shared

    var body: some View {
        VStack(spacing: 12) {
            HStack(spacing: 10) {
                MarcaDeskOS(tamanho: 30)
                Text("DeskOS").font(.system(size: 17, weight: .semibold))
                Spacer()
                HStack(spacing: 6) {
                    Circle().fill(Color.green).frame(width: 7, height: 7)
                    Text(mesa.telaExterna ?? "Monitor").lineLimit(1)
                }
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(.secondary)
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(Capsule().fill(Color.white.opacity(0.07)))
            }
            .padding(.horizontal, 4)

            if mesa.telaVirtual {
                FaixaTransmissao()
            }

            ZStack {
                SuperficieTrackpad()
                if !mesa.usouTrackpad {
                    VStack(spacing: 14) {
                        Image(systemName: "hand.point.up.left")
                            .font(.system(size: 30, weight: .light))
                        VStack(spacing: 6) {
                            Text("Deslize para mover · Toque para clicar")
                            Text("Dois dedos rolam · Toque com dois dedos é o clique direito")
                            Text("Toque duas vezes e segure para arrastar")
                        }
                        .font(.system(size: 13))
                        .multilineTextAlignment(.center)
                    }
                    .foregroundStyle(.white.opacity(0.4))
                    .padding(24)
                    .allowsHitTesting(false)
                    .transition(.opacity)
                }
            }
            .accessibilityIdentifier("trackpad")

            HStack(spacing: 10) {
                BotaoClique(direito: false)
                BotaoClique(direito: true)
            }
            .frame(height: 58)

            HStack(spacing: 10) {
                BotaoControle(simbolo: "keyboard", titulo: "Teclado", aceso: mesa.tecladoVisivel) { mesa.alternaTeclado() }
                BotaoControle(simbolo: "magnifyingglass", titulo: "Buscar", aceso: mesa.buscaAberta) { mesa.alternaBusca() }
                BotaoControle(simbolo: "macwindow.on.rectangle", titulo: "Janelas", aceso: false) { mesa.proximaJanela() }
                BotaoControle(simbolo: "escape", titulo: "Esc", aceso: false) { mesa.esc() }
            }
            .frame(height: 62)
        }
        .padding(.horizontal, 14)
        .padding(.top, 8)
        .padding(.bottom, 10)
        .background(
            LinearGradient(colors: [Color(hex: 0x101014), Color.black], startPoint: .top, endPoint: .bottom)
                .ignoresSafeArea()
        )
        .environment(\.colorScheme, .dark)
        .preferredColorScheme(.dark)
    }
}

struct BotaoClique: View {
    let direito: Bool
    @State var apertado = false
    let mesa = Mesa.shared

    var body: some View {
        RoundedRectangle(cornerRadius: 18, style: .continuous)
            .fill(Color(white: apertado ? 0.22 : 0.12))
            .overlay { RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(Color.white.opacity(0.08), lineWidth: 0.8) }
            .overlay {
                Text(direito ? "Clique direito" : "Clique")
                    .font(.system(size: 14, weight: .medium))
                    .foregroundStyle(.white.opacity(0.55))
            }
            .scaleEffect(apertado ? 0.97 : 1)
            .animation(.spring(response: 0.2, dampingFraction: 0.7), value: apertado)
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { _ in
                        guard !apertado else { return }
                        apertado = true
                        Haptica.clique()
                        if direito { mesa.cliqueDireito(mesa.cursor) } else { mesa.pressiona(mesa.cursor) }
                    }
                    .onEnded { _ in
                        apertado = false
                        if !direito { mesa.solta(mesa.cursor) }
                    }
            )
            .accessibilityIdentifier(direito ? "botao-clique-direito" : "botao-clique")
    }
}

struct BotaoControle: View {
    let simbolo: String
    let titulo: String
    let aceso: Bool
    var acao: () -> Void

    var body: some View {
        Button {
            Haptica.leve()
            acao()
        } label: {
            VStack(spacing: 6) {
                Image(systemName: simbolo).font(.system(size: 19, weight: .medium))
                Text(titulo).font(.system(size: 11, weight: .medium))
            }
            .foregroundStyle(aceso ? Color.black : Color.white.opacity(0.8))
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(aceso ? Color.white : Color(white: 0.12)))
            .overlay { RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(Color.white.opacity(0.08), lineWidth: 0.8) }
        }
        .buttonStyle(EstiloAperto())
        .accessibilityIdentifier(titulo)
    }
}

struct EstiloAperto: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.95 : 1)
            .opacity(configuration.isPressed ? 0.85 : 1)
            .animation(.spring(response: 0.2, dampingFraction: 0.7), value: configuration.isPressed)
    }
}

struct SuperficieTrackpad: UIViewRepresentable {
    func makeUIView(context: Context) -> Trackpad { Trackpad() }
    func updateUIView(_ v: Trackpad, context: Context) {}
}

/// O trackpad: um dedo move, toque clica, dois dedos rolam (com inércia), toque duplo e segura arrasta.
final class Trackpad: UIView {
    let brilho = CAGradientLayer()
    var ultimo = CGPoint.zero
    var arrastando = false
    var inercia: CADisplayLink?
    var velocidade = CGPoint.zero
    var rolagemAcumulada: CGFloat = 0

    override init(frame: CGRect) {
        super.init(frame: frame)
        isMultipleTouchEnabled = true
        backgroundColor = UIColor(white: 0.1, alpha: 1)
        layer.cornerRadius = 30
        layer.cornerCurve = .continuous
        layer.borderWidth = 0.8
        layer.borderColor = UIColor(white: 1, alpha: 0.08).cgColor
        clipsToBounds = true

        brilho.type = .radial
        brilho.colors = [UIColor(white: 1, alpha: 0.16).cgColor, UIColor(white: 1, alpha: 0).cgColor]
        brilho.startPoint = CGPoint(x: 0.5, y: 0.5)
        brilho.endPoint = CGPoint(x: 1, y: 1)
        brilho.frame = CGRect(x: 0, y: 0, width: 150, height: 150)
        brilho.opacity = 0
        layer.addSublayer(brilho)

        let gMover = UIPanGestureRecognizer(target: self, action: #selector(Trackpad.mover(_:)))
        gMover.minimumNumberOfTouches = 1
        gMover.maximumNumberOfTouches = 1
        let gRolar = UIPanGestureRecognizer(target: self, action: #selector(Trackpad.rolar(_:)))
        gRolar.minimumNumberOfTouches = 2
        gRolar.maximumNumberOfTouches = 2
        let gTocar = UITapGestureRecognizer(target: self, action: #selector(Trackpad.tocar(_:)))
        let gDireito = UITapGestureRecognizer(target: self, action: #selector(Trackpad.direito(_:)))
        gDireito.numberOfTouchesRequired = 2
        let gArrastar = UILongPressGestureRecognizer(target: self, action: #selector(Trackpad.arrastar(_:)))
        gArrastar.numberOfTapsRequired = 1
        gArrastar.minimumPressDuration = 0.12
        gArrastar.allowableMovement = 2000
        for g in [gMover, gRolar, gTocar, gDireito, gArrastar] as [UIGestureRecognizer] {
            g.cancelsTouchesInView = false
            addGestureRecognizer(g)
        }
    }

    required init?(coder: NSCoder) { fatalError() }

    var fator: CGFloat { Mesa.shared.fatorCursor }

    func usou() {
        if !Mesa.shared.usouTrackpad { withAnimation(.easeOut(duration: 0.4)) { Mesa.shared.usouTrackpad = true } }
    }

    @objc func mover(_ g: UIPanGestureRecognizer) {
        guard !arrastando else { return }
        let t = g.translation(in: self)
        g.setTranslation(.zero, in: self)
        let v = g.velocity(in: self)
        let acel = 1 + min(2.2, hypot(v.x, v.y) / 900)
        Mesa.shared.moveCursor(CGSize(width: t.x * fator * acel, height: t.y * fator * acel))
        if g.state == .began { usou() }
    }

    @objc func rolar(_ g: UIPanGestureRecognizer) {
        let m = Mesa.shared
        switch g.state {
        case .began:
            paraInercia()
            usou()
        case .changed:
            let t = g.translation(in: self)
            g.setTranslation(.zero, in: self)
            m.rola(m.cursor, CGSize(width: -t.x * 1.8, height: -t.y * 1.8))
            rolagemAcumulada += abs(t.y)
            if rolagemAcumulada > 60 {
                rolagemAcumulada = 0
                Haptica.selecao()
            }
        case .ended:
            let v = g.velocity(in: self)
            velocidade = CGPoint(x: -v.x * 1.8 / 60, y: -v.y * 1.8 / 60)
            if hypot(velocidade.x, velocidade.y) > 2 { comecaInercia() }
        default:
            break
        }
    }

    func comecaInercia() {
        paraInercia()
        let d = CADisplayLink(target: self, selector: #selector(Trackpad.passoInercia))
        d.add(to: .main, forMode: .common)
        inercia = d
    }

    func paraInercia() {
        inercia?.invalidate()
        inercia = nil
    }

    @objc func passoInercia() {
        velocidade.x *= 0.94
        velocidade.y *= 0.94
        let m = Mesa.shared
        m.rola(m.cursor, CGSize(width: velocidade.x, height: velocidade.y))
        if hypot(velocidade.x, velocidade.y) < 0.4 { paraInercia() }
    }

    @objc func tocar(_ g: UITapGestureRecognizer) {
        paraInercia()
        Haptica.clique()
        Mesa.shared.clique()
        usou()
    }

    @objc func direito(_ g: UITapGestureRecognizer) {
        Haptica.clique()
        Mesa.shared.cliqueDireito(Mesa.shared.cursor)
        usou()
    }

    @objc func arrastar(_ g: UILongPressGestureRecognizer) {
        let m = Mesa.shared
        let p = g.location(in: self)
        switch g.state {
        case .began:
            arrastando = true
            ultimo = p
            Haptica.pega()
            m.pressiona(m.cursor)
        case .changed:
            let d = CGSize(width: (p.x - ultimo.x) * fator, height: (p.y - ultimo.y) * fator)
            ultimo = p
            m.moveCursor(d)
        default:
            arrastando = false
            m.solta(m.cursor)
        }
    }

    // Brilho que segue o dedo.
    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        super.touchesBegan(touches, with: event)
        if let t = touches.first { mostraBrilho(t.location(in: self)) }
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        super.touchesMoved(touches, with: event)
        if let t = touches.first { mostraBrilho(t.location(in: self)) }
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        super.touchesEnded(touches, with: event)
        escondeBrilho()
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        super.touchesCancelled(touches, with: event)
        escondeBrilho()
    }

    func mostraBrilho(_ p: CGPoint) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        brilho.position = p
        CATransaction.commit()
        if brilho.opacity == 0 {
            let a = CABasicAnimation(keyPath: "opacity")
            a.fromValue = 0
            a.toValue = 1
            a.duration = 0.18
            brilho.add(a, forKey: "aparece")
            brilho.opacity = 1
        }
    }

    func escondeBrilho() {
        let a = CABasicAnimation(keyPath: "opacity")
        a.fromValue = brilho.opacity
        a.toValue = 0
        a.duration = 0.35
        brilho.add(a, forKey: "some")
        brilho.opacity = 0
    }
}


/// No trackpad, enquanto a mesa vai para o navegador: endereço, código, FPS e parar.
struct FaixaTransmissao: View {
    let sem = Transmissao.shared

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "dot.radiowaves.left.and.right")
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(.green)
                .symbolEffect(.variableColor.iterative, options: .repeating)
            VStack(alignment: .leading, spacing: 1) {
                Text(sem.url ?? "Sem fio")
                    .font(.system(size: 13, weight: .semibold, design: .monospaced))
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                Text("Código \(sem.codigo) · \(sem.fps) fps · não saia do app")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 4)
            Button {
                Haptica.leve()
                sem.desliga()
            } label: {
                Text("Parar")
                    .font(.system(size: 13, weight: .semibold))
                    .padding(.horizontal, 14)
                    .frame(height: 32)
                    .background(Color.white.opacity(0.12), in: Capsule())
            }
            .buttonStyle(EstiloAperto())
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }
}
