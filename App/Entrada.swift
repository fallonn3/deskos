import SwiftUI
import UIKit
import UIKit.UIGestureRecognizerSubclass

// MARK: - Alvos

struct ChaveRecorte: EnvironmentKey {
    static let defaultValue: CGRect? = nil
}

extension EnvironmentValues {
    /// Área visível de um trecho que rola: o que sai dela não pode ser clicado.
    var recorteAlvo: CGRect? {
        get { self[ChaveRecorte.self] }
        set { self[ChaveRecorte.self] = newValue }
    }
}

struct ModificadorAlvo: ViewModifier {
    let id: String
    let base: Alvo
    let teste: String?
    @Environment(\.recorteAlvo) var recorte
    @State var token = UUID()

    func body(content: Content) -> some View {
        Mesa.shared.atualizaAlvo(id, base, recorte: recorte, token: token)
        return rotulado(content)
            .background {
                GeometryReader { g in
                    let q = g.frame(in: .named("mesa"))
                    Color.clear
                        .onAppear { Mesa.shared.registra(id, base, quadro: q, recorte: recorte, token: token) }
                        .onChange(of: q) { _, novo in Mesa.shared.moveAlvo(id, novo, token: token) }
                }
            }
            .onDisappear { Mesa.shared.removeAlvo(id, token: token) }
    }

    @ViewBuilder
    func rotulado(_ content: Content) -> some View {
        if let teste {
            content
                .accessibilityElement(children: .combine)
                .accessibilityAddTraits(.isButton)
                .accessibilityIdentifier(teste)
        } else {
            content
        }
    }
}

extension View {
    /// Marca a área como clicável. Nada aqui usa gestos do SwiftUI: o toque e o cursor passam pela Mesa.
    func alvo(_ id: String, janela: UUID? = nil, nivel: Int, cursor: FormaCursor = .seta, campo: Bool = false,
              mantemFoco: Bool = false, web: Aba? = nil, teste: String? = nil,
              toque: (() -> Void)? = nil, duplo: (() -> Void)? = nil, direito: ((CGPoint) -> Void)? = nil,
              arrasto: ((FaseArrasto, CGSize) -> Void)? = nil, rolagem: ((CGSize) -> Void)? = nil) -> some View {
        modifier(ModificadorAlvo(
            id: id,
            base: Alvo(nivel: nivel, janela: janela, cursor: cursor, campo: campo, mantemFoco: mantemFoco, web: web,
                       toque: toque, duplo: duplo, direito: direito, arrasto: arrasto, rolagem: rolagem),
            teste: teste))
    }
}

// MARK: - Toque na área de trabalho do iPhone

/// Lê os dedos na tela do iPhone e entrega à Mesa. Toques na página da web passam direto para ela.
final class ReconhecedorMesa: UIGestureRecognizer, UIGestureRecognizerDelegate {
    var toques = Set<UITouch>()
    var principal: UITouch?
    var inicio = CGPoint.zero
    var moveu = false
    var rolando = false
    var centroAnterior = CGPoint.zero
    var relogio: Timer?

    static func novo() -> ReconhecedorMesa {
        let r = ReconhecedorMesa(target: nil, action: nil)
        r.cancelsTouchesInView = false
        r.delaysTouchesBegan = false
        r.delaysTouchesEnded = false
        r.delegate = r
        return r
    }

    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
        let m = Mesa.shared
        guard m.modo == .toque, m.viuBoasVindas, let v = view else { return false }
        let p = touch.location(in: v)
        if let achado = m.alvo(em: p), achado.alvo.web != nil {
            m.tocouWeb(janela: achado.alvo.janela)
            return false
        }
        return true
    }

    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool {
        true
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent) {
        toques.formUnion(touches)
        guard let v = view else { return }
        if principal == nil, !rolando, toques.count == 1, let t = touches.first {
            principal = t
            inicio = t.location(in: v)
            moveu = false
            Mesa.shared.pressiona(inicio)
            relogio?.invalidate()
            relogio = Timer.scheduledTimer(withTimeInterval: 0.5, repeats: false) { [weak self] _ in
                MainActor.assumeIsolated { self?.segurou() }
            }
        } else if toques.count >= 2 {
            relogio?.invalidate()
            if principal != nil {
                Mesa.shared.cancela()
                principal = nil
            }
            rolando = true
            centroAnterior = centro()
        }
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent) {
        guard let v = view else { return }
        if rolando {
            let c = centro()
            Mesa.shared.rola(c, CGSize(width: centroAnterior.x - c.x, height: centroAnterior.y - c.y))
            centroAnterior = c
            return
        }
        guard let t = principal, touches.contains(t) else { return }
        let p = t.location(in: v)
        if !moveu && hypot(p.x - inicio.x, p.y - inicio.y) > 8 {
            moveu = true
            relogio?.invalidate()
        }
        Mesa.shared.move(p)
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent) {
        if let t = principal, touches.contains(t), let v = view {
            relogio?.invalidate()
            Mesa.shared.solta(t.location(in: v))
            principal = nil
        }
        termina(touches)
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent) {
        if let t = principal, touches.contains(t) {
            relogio?.invalidate()
            Mesa.shared.cancela()
            principal = nil
        }
        termina(touches)
    }

    func termina(_ touches: Set<UITouch>) {
        toques.subtract(touches)
        if toques.isEmpty {
            rolando = false
            state = .failed
        } else if rolando {
            centroAnterior = centro()
        }
    }

    override func reset() {
        super.reset()
        toques.removeAll()
        principal = nil
        rolando = false
        relogio?.invalidate()
    }

    func segurou() {
        guard let t = principal, !moveu, let v = view else { return }
        if Mesa.shared.cliqueLongo(t.location(in: v)) { principal = nil }
    }

    func centro() -> CGPoint {
        guard let v = view, !toques.isEmpty else { return .zero }
        var x: CGFloat = 0, y: CGFloat = 0
        for t in toques {
            let p = t.location(in: v)
            x += p.x
            y += p.y
        }
        return CGPoint(x: x / CGFloat(toques.count), y: y / CGFloat(toques.count))
    }
}

// MARK: - Teclado

/// Recebe o que se digita: teclado da tela do iPhone e teclado Bluetooth.
/// Sem campo ativo, fica com um teclado vazio, para não cobrir a tela, mas ainda recebe atalhos.
final class CapturaTeclado: UIView, UIKeyInput {
    var autocorrectionType: UITextAutocorrectionType = .no
    var autocapitalizationType: UITextAutocapitalizationType = .none
    var spellCheckingType: UITextSpellCheckingType = .no
    var smartQuotesType: UITextSmartQuotesType = .no
    var smartDashesType: UITextSmartDashesType = .no
    var smartInsertDeleteType: UITextSmartInsertDeleteType = .no
    var keyboardAppearance: UIKeyboardAppearance = .default
    var returnKeyType: UIReturnKeyType = .default

    var mostraTeclado = false
    let vazio = UIView(frame: .zero)

    override var canBecomeFirstResponder: Bool { true }
    override var inputView: UIView? { mostraTeclado ? nil : vazio }
    var hasText: Bool { true }

    func insertText(_ text: String) { Mesa.shared.digita(text) }
    func deleteBackward() { Mesa.shared.apaga() }

    func mostra(_ sim: Bool) {
        let mudou = sim != mostraTeclado
        mostraTeclado = sim
        Mesa.shared.tecladoVisivel = sim
        if sim && !isFirstResponder {
            becomeFirstResponder()
        } else if mudou && isFirstResponder {
            reloadInputViews()
        }
    }

    /// Fica pronto para atalhos de teclado Bluetooth, sem abrir o teclado da tela.
    func ativa() {
        if !isFirstResponder { becomeFirstResponder() }
    }

    override func pressesBegan(_ presses: Set<UIPress>, with event: UIPressesEvent?) {
        var resto = Set<UIPress>()
        for p in presses {
            if let k = p.key, Mesa.shared.tecla(k) { continue }
            resto.insert(p)
        }
        if !resto.isEmpty { super.pressesBegan(resto, with: event) }
    }
}

struct CampoCaptura: UIViewRepresentable {
    func makeUIView(context: Context) -> CapturaTeclado {
        let v = CapturaTeclado()
        Mesa.shared.captura = v
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { v.ativa() }
        return v
    }

    func updateUIView(_ v: CapturaTeclado, context: Context) {}
}

// MARK: - Rolagem

/// Conteúdo que rola com dois dedos no trackpad, roda do mouse ou um dedo na tela.
struct Rolavel<Conteudo: View>: View {
    let id: String
    let janela: UUID?
    let nivel: Int
    let campo: Bool
    let segueFim: Bool
    let toque: (() -> Void)?
    let conteudo: Conteudo
    @State var y: CGFloat = 0
    @State var alturaConteudo: CGFloat = 0
    @State var alturaVisivel: CGFloat = 0
    @State var indicador = false
    @State var geracao = 0

    init(id: String, janela: UUID?, nivel: Int = 12, campo: Bool = false, segueFim: Bool = false,
         toque: (() -> Void)? = nil, @ViewBuilder conteudo: () -> Conteudo) {
        self.id = id
        self.janela = janela
        self.nivel = nivel
        self.campo = campo
        self.segueFim = segueFim
        self.toque = toque
        self.conteudo = conteudo()
    }

    var maximo: CGFloat { max(0, alturaConteudo - alturaVisivel) }

    var body: some View {
        GeometryReader { g in
            let quadro = g.frame(in: .named("mesa"))
            conteudo
                .frame(width: g.size.width, alignment: .topLeading)
                .fixedSize(horizontal: false, vertical: true)
                .background {
                    GeometryReader { c in
                        Color.clear
                            .onAppear { alturaConteudo = c.size.height; limita() }
                            .onChange(of: c.size.height) { _, h in
                                alturaConteudo = h
                                if segueFim { y = maximo } else { limita() }
                            }
                    }
                }
                .offset(y: -y)
                .environment(\.recorteAlvo, quadro)
                .onAppear { alturaVisivel = g.size.height; limita() }
                .onChange(of: g.size.height) { _, h in alturaVisivel = h; limita() }
        }
        .clipped()
        .overlay(alignment: .topTrailing) { barra }
        .alvo(id, janela: janela, nivel: nivel, cursor: campo ? .texto : .seta, campo: campo, mantemFoco: true,
              toque: toque, rolagem: { d in rola(d.height) })
    }

    @ViewBuilder
    var barra: some View {
        if maximo > 1 {
            let proporcao = alturaVisivel / max(alturaConteudo, 1)
            let altura = max(28, alturaVisivel * proporcao)
            let posicao = (alturaVisivel - altura) * (y / max(maximo, 1))
            Capsule()
                .fill(Color.primary.opacity(0.35))
                .frame(width: 5, height: altura)
                .offset(x: -3, y: posicao)
                .opacity(indicador ? 1 : 0)
                .allowsHitTesting(false)
        }
    }

    func limita() {
        y = min(max(0, y), maximo)
    }

    func rola(_ d: CGFloat) {
        guard maximo > 0 else { return }
        y = min(max(0, y + d), maximo)
        if !indicador { withAnimation(.easeOut(duration: 0.15)) { indicador = true } }
        geracao += 1
        let g = geracao
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.9) {
            if g == geracao { withAnimation(.easeOut(duration: 0.35)) { indicador = false } }
        }
    }
}
