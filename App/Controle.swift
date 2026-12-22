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
/// Lê os toques direto, sem reconhecedores de gesto: o cursor anda desde o começo do movimento e um
/// toque em que o dedo escorrega um pouco continua sendo clique.
final class Trackpad: UIView {
    let brilho = CAGradientLayer()
    var inercia: CADisplayLink?
    var velocidade = CGPoint.zero
    var rolagemAcumulada: CGFloat = 0

    private var dedos: [UITouch] = []
    private var maxDedos = 0
    private var comecou: TimeInterval = 0
    private var inicio = CGPoint.zero
    private var ultimo = CGPoint.zero
    private var ultimoTempo: TimeInterval = 0
    private var distancia: CGFloat = 0
    private var moveu = false
    private var rolou = false
    private var arrastando = false
    private var cursorInicio = CGPoint.zero
    private var toqueAnterior: (quando: TimeInterval, onde: CGPoint)?
    private var esperaArrasto: DispatchWorkItem?
    // só para os testes conferirem o que cada gesto virou
    private var cliques = 0, direitos = 0, arrastos = 0
    private let emTeste = ProcessInfo.processInfo.environment["DESK_TESTE"] != nil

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
        if emTeste {
            isAccessibilityElement = true
            accessibilityIdentifier = "trackpad-area"
            conta()
        }
    }

    required init?(coder: NSCoder) { fatalError() }

    private func conta() {
        if emTeste { accessibilityValue = "cliques=\(cliques) direitos=\(direitos) arrastos=\(arrastos)" }
    }

    func usou() {
        if !Mesa.shared.usouTrackpad { withAnimation(.easeOut(duration: 0.4)) { Mesa.shared.usouTrackpad = true } }
    }

    // MARK: toques

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        let primeiro = dedos.isEmpty
        for t in touches where !dedos.contains(t) { dedos.append(t) }
        guard let t = dedos.first else { return }
        if primeiro {
            paraInercia()
            comecou = t.timestamp
            inicio = t.location(in: self)
            maxDedos = 0
            distancia = 0
            moveu = false
            rolou = false
            velocidade = .zero
            cursorInicio = Mesa.shared.cursor
            // segundo toque logo depois do primeiro: parado ou andando, vira arrasto
            if dedos.count == 1, let a = toqueAnterior, t.timestamp - a.quando < 0.3,
               hypot(a.onde.x - inicio.x, a.onde.y - inicio.y) < 60 {
                let item = DispatchWorkItem { [weak self] in MainActor.assumeIsolated { self?.comecaArrasto() } }
                esperaArrasto = item
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.2, execute: item)
            }
        }
        maxDedos = max(maxDedos, dedos.count)
        if dedos.count > 1 { cancelaEspera() }
        ultimo = centro()
        ultimoTempo = t.timestamp
        mostraBrilho(ultimo)
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let t = dedos.first else { return }
        let p = centro()
        mostraBrilho(p)
        let d = CGPoint(x: p.x - ultimo.x, y: p.y - ultimo.y)
        let dt = max(t.timestamp - ultimoTempo, 1.0 / 240)
        if arrastando {
            avanca(p, t.timestamp)
            anda(d, dt)
            return
        }
        if maxDedos == 1 {
            distancia = max(distancia, hypot(p.x - inicio.x, p.y - inicio.y))
            if !moveu {
                guard distancia > 3 else { return }
                moveu = true
                usou()
                if esperaArrasto != nil { comecaArrasto() }
            }
            avanca(p, t.timestamp)
            anda(d, dt)
        } else if dedos.count >= 2 {
            if !rolou {
                guard hypot(d.x, d.y) > 4 else { return }
                rolou = true
                usou()
            }
            avanca(p, t.timestamp)
            let m = Mesa.shared
            m.rola(m.cursor, CGSize(width: -d.x * 1.8, height: -d.y * 1.8))
            let v = CGPoint(x: -d.x * 1.8 / dt / 60, y: -d.y * 1.8 / dt / 60)
            velocidade = CGPoint(x: velocidade.x * 0.4 + v.x * 0.6, y: velocidade.y * 0.4 + v.y * 0.6)
            rolagemAcumulada += abs(d.y)
            if rolagemAcumulada > 60 {
                rolagemAcumulada = 0
                Haptica.selecao()
            }
        }
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        let agora = touches.map(\.timestamp).max() ?? 0
        dedos.removeAll { touches.contains($0) }
        guard dedos.isEmpty else {
            ultimo = centro() // tirou um dos dedos: o centro muda, o cursor não pode pular
            return
        }
        escondeBrilho()
        cancelaEspera()
        let m = Mesa.shared
        let duracao = agora - comecou
        if arrastando {
            arrastando = false
            m.solta(m.cursor)
        } else if maxDedos == 1 {
            // toque: rápido e quase no mesmo lugar. O cursor volta para onde a pessoa mirou.
            guard duracao < 0.3, distancia < 14 else { toqueAnterior = nil; return }
            if moveu { m.moveCursor(CGSize(width: cursorInicio.x - m.cursor.x, height: cursorInicio.y - m.cursor.y)) }
            Haptica.clique()
            m.clique()
            cliques += 1
            toqueAnterior = (agora, inicio)
            usou()
        } else if !rolou {
            guard duracao < 0.45 else { return }
            Haptica.clique()
            m.cliqueDireito(m.cursor)
            direitos += 1
            usou()
        } else if agora - ultimoTempo < 0.06, hypot(velocidade.x, velocidade.y) > 2 {
            comecaInercia()
        }
        conta()
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        dedos.removeAll { touches.contains($0) }
        guard dedos.isEmpty else { return }
        cancelaEspera()
        escondeBrilho()
        toqueAnterior = nil
        if arrastando {
            arrastando = false
            Mesa.shared.solta(Mesa.shared.cursor)
        }
    }

    private func centro() -> CGPoint {
        guard !dedos.isEmpty else { return ultimo }
        let pontos = dedos.prefix(2).map { $0.location(in: self) }
        return CGPoint(x: pontos.map(\.x).reduce(0, +) / CGFloat(pontos.count), y: pontos.map(\.y).reduce(0, +) / CGFloat(pontos.count))
    }

    private func avanca(_ p: CGPoint, _ tempo: TimeInterval) {
        ultimo = p
        ultimoTempo = tempo
    }

    /// Devagar é preciso, rápido atravessa a tela.
    private func anda(_ d: CGPoint, _ dt: TimeInterval) {
        let v = hypot(d.x, d.y) / dt
        let ganho = Mesa.shared.fatorCursor * (0.6 + min(2.4, v / 700))
        Mesa.shared.moveCursor(CGSize(width: d.x * ganho, height: d.y * ganho))
    }

    private func comecaArrasto() {
        cancelaEspera()
        guard !arrastando, dedos.count == 1 else { return }
        arrastando = true
        toqueAnterior = nil
        arrastos += 1
        conta()
        Haptica.pega()
        Mesa.shared.pressiona(Mesa.shared.cursor)
    }

    private func cancelaEspera() {
        esperaArrasto?.cancel()
        esperaArrasto = nil
    }

    // MARK: inércia da rolagem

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

    // MARK: brilho que segue o dedo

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
