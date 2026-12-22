import GameController
import UniformTypeIdentifiers
import SwiftUI
import UIKit
import WebKit

enum Modo { case toque, cursor }
enum FormaCursor { case seta, texto, redimensiona }
enum FaseArrasto { case comeca, muda, termina }

/// Para onde vai o que se digita.
enum Foco: Equatable {
    case endereco(UUID), web(UUID), nota(UUID), loja(UUID), busca

    var janela: UUID? {
        switch self {
        case .endereco(let id), .web(let id), .nota(let id), .loja(let id): return id
        case .busca: return nil
        }
    }
}

enum Metrica {
    static let barra: CGFloat = 28
    static let raio: CGFloat = 12
}

/// Uma área clicável da área de trabalho. O mesmo caminho atende o dedo (iPhone sem monitor)
/// e o cursor (monitor externo): a área de trabalho desenha, a Mesa decide o que foi tocado.
struct Alvo {
    var quadro: CGRect = .zero
    var recorte: CGRect?
    var nivel = 0
    var janela: UUID?
    var cursor: FormaCursor = .seta
    var campo = false
    var mantemFoco = false
    var web: Aba?
    var toque: (() -> Void)?
    var duplo: (() -> Void)?
    var direito: ((CGPoint) -> Void)?
    var arrasto: ((FaseArrasto, CGSize) -> Void)?
    var rolagem: ((CGSize) -> Void)?
    var token = UUID()

    func contem(_ p: CGPoint) -> Bool { quadro.contains(p) && (recorte?.contains(p) ?? true) }
    var area: CGFloat { quadro.width * quadro.height }
}

struct ItemMenu: Identifiable {
    let id = UUID()
    var titulo = ""
    var atalho: String?
    var marcado = false
    var ativo = true
    var separador = false
    var acao: () -> Void = {}

    static var linha: ItemMenu { ItemMenu(separador: true) }
}

struct MenuAberto {
    let id: String
    let origem: CGPoint
    let itens: [ItemMenu]
}

struct Aviso: Identifiable {
    let id = UUID()
    let titulo: String
    let texto: String
    let simbolo: String
}

struct ResultadoBusca: Identifiable {
    let id: String
    let titulo: String
    let detalhe: String
    let simbolo: String
    let app: AppID?
    var web: AppWeb?
    let acao: () -> Void
}

/// Sessão de um clique: começa quando o dedo (ou o botão) desce e acaba quando sobe.
struct Sessao {
    let id: String
    let alvo: Alvo
    let inicio: CGPoint
    var ultimo: CGPoint
    var arrastando = false
    var rolagem: Alvo?
}

/// O estado de tudo: janelas, cursor, foco, ajustes. Uma só, compartilhada pelas duas telas.
@MainActor
@Observable
final class Mesa {
    static let shared = Mesa()

    // MARK: tela
    var modo: Modo = .toque
    var tamanho: CGSize = .zero
    var telaExterna: String?
    /// true quando o "monitor" é um navegador recebendo a mesa por Wi‑Fi.
    var telaVirtual = false
    var janelas: [Janela] = []
    var foco: Foco? { didSet { focoMudou(oldValue) } }
    var menu: MenuAberto?
    var buscaAberta = false
    var busca = ""
    var buscaIndice = 0
    var avisos: [Aviso] = []
    var telaCheia: UUID?
    var pulando: String?
    var recuoEsquerdo: CGFloat = 0
    var recuoDireito: CGFloat = 0
    var versaoArquivos = 0
    var tecladoVisivel = false
    var alturaTeclado: CGFloat = 0
    var usouTrackpad = false

    // MARK: cursor
    var cursor = CGPoint(x: 300, y: 200)
    var formaCursor: FormaCursor = .seta {
        didSet { if telaVirtual && formaCursor != oldValue { Transmissao.shared.cursorMudou(); mexeu() } }
    }
    var pressionado = false {
        didSet { if telaVirtual && pressionado != oldValue { Transmissao.shared.cursorMudou(); mexeu() } }
    }
    var hover: String? {
        didSet { if hover != oldValue { mexeu() } }
    }

    // MARK: ajustes guardados
    var fundo = UserDefaults.standard.integer(forKey: "fundo") {
        didSet { UserDefaults.standard.set(fundo, forKey: "fundo") }
    }
    var aparencia = UserDefaults.standard.integer(forKey: "aparencia") {
        didSet { UserDefaults.standard.set(aparencia, forKey: "aparencia") }
    }
    var velocidade = (UserDefaults.standard.object(forKey: "velocidade") as? Double) ?? 1.0 {
        didSet { UserDefaults.standard.set(velocidade, forKey: "velocidade") }
    }
    var bloqueio = (UserDefaults.standard.object(forKey: "bloqueio") as? Bool) ?? true {
        didSet { UserDefaults.standard.set(bloqueio, forKey: "bloqueio"); aplicaBloqueio() }
    }
    var viuBoasVindas = UserDefaults.standard.bool(forKey: "viuBoasVindas") {
        didSet { UserDefaults.standard.set(viuBoasVindas, forKey: "viuBoasVindas") }
    }
    var entraDireto = UserDefaults.standard.bool(forKey: "entraDireto") {
        didSet { UserDefaults.standard.set(entraDireto, forKey: "entraDireto") }
    }
    /// Sem monitor: true quando a mesa está aberta no próprio iPhone (deitado); false mostra o Início.
    var naMesa = UserDefaults.standard.bool(forKey: "entraDireto")
    var esquemaSistema: ColorScheme = .dark

    let notas = Notas()

    @ObservationIgnored var alvos: [String: Alvo] = [:]
    @ObservationIgnored var sessao: Sessao?
    @ObservationIgnored var ultimoClique: (id: String, quando: Date)?
    @ObservationIgnored var regrasBloqueio: WKContentRuleList?
    @ObservationIgnored var iniciou = false
    @ObservationIgnored var valorInicialArrasto: Double = 0
    @ObservationIgnored var modoFixo: Modo?
    @ObservationIgnored weak var cenaTelefone: UIWindowScene?
    @ObservationIgnored weak var hospedeiro: UIViewController?
    @ObservationIgnored weak var captura: CapturaTeclado?

    var esquema: ColorScheme { aparencia == 1 ? .light : aparencia == 2 ? .dark : esquemaSistema }
    var orientacoes: UIInterfaceOrientationMask { !viuBoasVindas || modo == .cursor || !naMesa ? .portrait : .landscape }
    var mesaNoTelefone: Bool { modo == .toque && viuBoasVindas && naMesa }
    var tamanhoIcone: CGFloat { modo == .cursor ? 54 : 42 }
    var frente: Janela? { janelas.last { !$0.minimizada } }
    var areaUtil: CGRect {
        let baixo = tamanhoIcone + 26
        return CGRect(x: 0, y: Metrica.barra, width: tamanho.width, height: max(100, tamanho.height - Metrica.barra - baixo))
    }

    // MARK: começo

    func prepara() {
        Arquivos.prepara()
        let env = ProcessInfo.processInfo.environment
        if let teste = env["DESK_TESTE"] {
            viuBoasVindas = env["DESK_BOASVINDAS"] == nil
            naMesa = env["DESK_BOASVINDAS"] == nil && env["DESK_INICIO"] == nil
            if teste == "controle" {
                modoFixo = .cursor
                modo = .cursor
                telaExterna = "Monitor de teste · 1920×1080"
            }
            if let a = env["DESK_APARENCIA"], let n = Int(a) { aparencia = n }
            if let f = env["DESK_FUNDO"], let n = Int(f) { fundo = n }
        }
        UIDevice.current.isBatteryMonitoringEnabled = true
        WKContentRuleListStore.default().compileContentRuleList(forIdentifier: "deskos-bloqueio", encodedContentRuleList: Bloqueio.regras) { lista, _ in
            Task { @MainActor in
                Mesa.shared.regrasBloqueio = lista
                Mesa.shared.aplicaBloqueio()
            }
        }
        NotificationCenter.default.addObserver(forName: .GCMouseDidConnect, object: nil, queue: .main) { aviso in
            guard let mouse = aviso.object as? GCMouse else { return }
            MainActor.assumeIsolated { Mesa.shared.configura(mouse) }
        }
        GCMouse.mice().forEach(configura)
        NotificationCenter.default.addObserver(forName: UIResponder.keyboardWillChangeFrameNotification, object: nil, queue: .main) { aviso in
            let fim = (aviso.userInfo?[UIResponder.keyboardFrameEndUserInfoKey] as? NSValue)?.cgRectValue ?? .zero
            let duracao = (aviso.userInfo?[UIResponder.keyboardAnimationDurationUserInfoKey] as? Double) ?? 0.25
            MainActor.assumeIsolated { Mesa.shared.tecladoMudou(fim, duracao: duracao) }
        }
        NotificationCenter.default.addObserver(forName: UIResponder.keyboardWillHideNotification, object: nil, queue: .main) { aviso in
            let duracao = (aviso.userInfo?[UIResponder.keyboardAnimationDurationUserInfoKey] as? Double) ?? 0.25
            MainActor.assumeIsolated { Mesa.shared.tecladoMudou(.zero, duracao: duracao) }
        }
    }

    /// Quanto o teclado do iPhone cobre a parte de baixo da mesa (só no modo toque).
    func tecladoMudou(_ fim: CGRect, duracao: Double) {
        let telaAltura = cenaTelefone?.screen.bounds.height ?? UIScreen.main.bounds.height
        let nova = fim == .zero ? 0 : max(0, telaAltura - fim.minY)
        guard abs(nova - alturaTeclado) > 1 else { return }
        withAnimation(.easeOut(duration: max(0.2, duracao))) { alturaTeclado = nova }
    }

    func abreIniciais() {
        let lista = ProcessInfo.processInfo.environment["DESK_ABRE"]?
            .split(separator: ",").compactMap { AppID(rawValue: String($0)) } ?? [.navegador]
        for app in lista { novaJanela(app, animado: false) }
    }

    func mudouTamanho(_ novo: CGSize) {
        guard novo.width > 10, novo.height > 10, novo != tamanho else { return }
        let antigo = tamanho
        tamanho = novo
        if !iniciou {
            // espera a tela deitar antes de abrir as primeiras janelas
            cursor = CGPoint(x: novo.width / 2, y: novo.height / 2)
            if modo == .cursor || novo.width > novo.height {
                iniciou = true
                abreIniciais()
            }
            return
        }
        if antigo.width > 10 {
            let sx = novo.width / antigo.width, sy = novo.height / antigo.height
            for j in janelas {
                if j.maximizada {
                    j.quadro = areaUtil
                    continue
                }
                let q = j.quadro
                let r = CGRect(x: q.minX * sx, y: Metrica.barra + (q.minY - Metrica.barra) * sy, width: q.width * sx, height: q.height * sy)
                j.quadro = ajusta(r, app: j.app)
            }
            cursor = CGPoint(x: cursor.x * sx, y: cursor.y * sy)
        }
    }

    // MARK: monitor externo

    func conecta(_ tela: UIScreen) {
        let px = tela.nativeBounds.size
        let largura = Int(max(px.width, px.height)), altura = Int(min(px.width, px.height))
        if telaVirtual { Transmissao.shared.desliga() }
        conectaComo("Monitor · \(largura)×\(altura)", aviso: "Use o iPhone como trackpad e teclado.")
    }

    func conectaVirtual(_ nome: String) {
        telaVirtual = true
        conectaComo(nome, aviso: "A mesa está no computador. Mantenha o DeskOS aberto no iPhone.")
    }

    private func conectaComo(_ nome: String, aviso: String) {
        telaExterna = nome
        withAnimation(.easeInOut(duration: 0.35)) { modo = .cursor }
        foco = nil
        menu = nil
        captura?.mostra(false)
        captura?.ativa()
        atualizaOrientacao()
        Haptica.sucesso()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) {
            Mesa.shared.avisa("Monitor conectado", aviso, simbolo: "display")
        }
    }

    func desconecta() {
        telaExterna = nil
        telaVirtual = false
        withAnimation(.easeInOut(duration: 0.35)) { modo = modoFixo ?? .toque }
        foco = nil
        menu = nil
        captura?.mostra(false)
        atualizaOrientacao()
    }

    func atualizaOrientacao() {
        guard let cena = cenaTelefone else { return }
        if let h = hospedeiro {
            h.setNeedsUpdateOfSupportedInterfaceOrientations()
            h.setNeedsStatusBarAppearanceUpdate()
            h.setNeedsUpdateOfHomeIndicatorAutoHidden()
            h.setNeedsUpdateOfScreenEdgesDeferringSystemGestures()
        }
        cena.requestGeometryUpdate(.iOS(interfaceOrientations: orientacoes)) { _ in }
    }

    func entraNaMesa() {
        Haptica.suave()
        withAnimation(.easeInOut(duration: 0.4)) { naMesa = true }
        atualizaOrientacao()
    }

    func voltaAoInicio() {
        foco = nil
        menu = nil
        buscaAberta = false
        captura?.mostra(false)
        withAnimation(.easeInOut(duration: 0.4)) { naMesa = false }
        atualizaOrientacao()
    }

    func reiniciaMesa() {
        fechaTudo()
        telaCheia = nil
        Haptica.sucesso()
        avisa("Mesa reiniciada", "Todas as janelas foram fechadas.", simbolo: "arrow.clockwise")
    }

    func concluiBoasVindas() {
        Haptica.sucesso()
        withAnimation(.easeInOut(duration: 0.4)) { viuBoasVindas = true }
        atualizaOrientacao()
        if modo == .cursor { captura?.ativa() }
    }

    // MARK: alvos

    func registra(_ id: String, _ base: Alvo, quadro: CGRect, recorte: CGRect?, token: UUID) {
        var a = base
        a.quadro = quadro
        a.recorte = recorte
        a.token = token
        alvos[id] = a
    }

    func atualizaAlvo(_ id: String, _ base: Alvo, recorte: CGRect?, token: UUID) {
        guard let atual = alvos[id], atual.token == token else { return }
        var a = base
        a.quadro = atual.quadro
        a.recorte = recorte
        a.token = token
        alvos[id] = a
    }

    func moveAlvo(_ id: String, _ quadro: CGRect, token: UUID) {
        guard alvos[id]?.token == token else { return }
        alvos[id]?.quadro = quadro
    }

    func removeAlvo(_ id: String, token: UUID) {
        if alvos[id]?.token == token { alvos[id] = nil }
    }

    func janela(_ id: UUID?) -> Janela? {
        guard let id else { return nil }
        return janelas.first { $0.id == id }
    }

    func quadroEfetivo(_ j: Janela) -> CGRect {
        let q = telaCheia == j.id ? CGRect(origin: .zero, size: tamanho) : j.quadro
        return desviaTeclado(q, janela: j)
    }

    /// No modo toque, a janela onde se digita sobe (e encolhe se preciso) para ficar acima do teclado.
    private func desviaTeclado(_ q: CGRect, janela j: Janela) -> CGRect {
        guard modo == .toque, alturaTeclado > 0, !j.minimizada else { return q }
        let alvoID = foco?.janela ?? (foco == nil ? frente?.id : nil)
        guard alvoID == j.id else { return q }
        let limite = tamanho.height - alturaTeclado - 6
        guard q.maxY > limite else { return q }
        let topo: CGFloat = telaCheia == j.id ? 0 : Metrica.barra + 4
        let espaco = limite - topo
        if q.height <= espaco {
            return CGRect(x: q.minX, y: limite - q.height, width: q.width, height: q.height)
        }
        return CGRect(x: q.minX, y: topo, width: q.width, height: max(120, espaco))
    }

    func janelaNoTopo(em p: CGPoint) -> Janela? {
        janelas.last { !$0.minimizada && quadroEfetivo($0).contains(p) }
    }

    /// O que está no ponto: a janela de cima ganha das de baixo; dentro dela, o nível mais alto e a área menor.
    func alvo(em p: CGPoint, so filtro: ((Alvo) -> Bool)? = nil) -> (id: String, alvo: Alvo)? {
        let topo = janelaNoTopo(em: p)?.id
        var melhor: (id: String, alvo: Alvo)?
        for (id, a) in alvos where a.contem(p) {
            if let j = a.janela, j != topo { continue }
            if let filtro, !filtro(a) { continue }
            if let m = melhor {
                if a.nivel > m.alvo.nivel || (a.nivel == m.alvo.nivel && a.area < m.alvo.area) { melhor = (id, a) }
            } else {
                melhor = (id, a)
            }
        }
        return melhor
    }

    // MARK: entrada (dedo ou cursor)

    func pressiona(_ p: CGPoint) {
        mexeu()
        pressionado = true
        guard let achado = alvo(em: p) else { sessao = nil; return }
        let id = achado.id, a = achado.alvo
        if let j = janela(a.janela) { traz(j) }
        // clicar fora da janela que está recebendo o texto tira o foco (e esconde o teclado)
        if !a.campo, a.web == nil, let f = foco, a.janela != f.janela { foco = nil }
        var rolagem: Alvo?
        if modo == .toque && a.arrasto == nil { rolagem = alvo(em: p, so: { $0.rolagem != nil })?.alvo }
        sessao = Sessao(id: id, alvo: a, inicio: p, ultimo: p, rolagem: rolagem)
    }

    func move(_ p: CGPoint) {
        mexeu()
        guard var s = sessao else { return }
        let t = CGSize(width: p.x - s.inicio.x, height: p.y - s.inicio.y)
        if !s.arrastando && hypot(t.width, t.height) > 6 {
            s.arrastando = true
            s.alvo.arrasto?(.comeca, t)
        }
        if s.arrastando {
            if let arrasto = s.alvo.arrasto {
                arrasto(.muda, t)
            } else if let r = s.rolagem {
                r.rolagem?(CGSize(width: s.ultimo.x - p.x, height: s.ultimo.y - p.y))
            }
        }
        s.ultimo = p
        sessao = s
    }

    func solta(_ p: CGPoint) {
        mexeu()
        pressionado = false
        guard let s = sessao else { return }
        sessao = nil
        if s.arrastando {
            s.alvo.arrasto?(.termina, CGSize(width: p.x - s.inicio.x, height: p.y - s.inicio.y))
            return
        }
        let agora = Date()
        var duplo = false
        if let u = ultimoClique, u.id == s.id, agora.timeIntervalSince(u.quando) < 0.4 { duplo = true }
        if duplo { ultimoClique = nil } else { ultimoClique = (id: s.id, quando: agora) }
        if let aba = s.alvo.web {
            if modo == .cursor {
                let q = s.alvo.quadro
                aba.clica(em: CGPoint(x: p.x - q.minX, y: p.y - q.minY), largura: q.width)
            }
            return
        }
        if duplo, let d = s.alvo.duplo { d() } else { s.alvo.toque?() }
    }

    func cancela() {
        mexeu()
        pressionado = false
        if let s = sessao, s.arrastando { s.alvo.arrasto?(.termina, .zero) }
        sessao = nil
    }

    func clique() {
        mexeu()
        pressiona(cursor)
        solta(cursor)
    }

    /// Dedo parado em cima por meio segundo: vira clique direito, se ali houver um.
    func cliqueLongo(_ p: CGPoint) -> Bool {
        guard let s = sessao, !s.arrastando, let direito = s.alvo.direito else { return false }
        sessao = nil
        pressionado = false
        Haptica.pega()
        direito(p)
        return true
    }

    func cliqueDireito(_ p: CGPoint) {
        mexeu()
        guard let a = alvo(em: p)?.alvo else { return }
        if let j = janela(a.janela) { traz(j) }
        a.direito?(p)
    }

    func rola(_ p: CGPoint, _ d: CGSize) {
        mexeu()
        guard let a = alvo(em: p)?.alvo else { return }
        if let aba = a.web {
            aba.rola(em: CGPoint(x: p.x - a.quadro.minX, y: p.y - a.quadro.minY), largura: a.quadro.width, delta: d)
            return
        }
        alvo(em: p, so: { $0.rolagem != nil })?.alvo.rolagem?(d)
    }

    /// Cursor passou por cima: muda o formato do cursor e o realce.
    func passa(_ p: CGPoint) {
        let achado = alvo(em: p)
        let forma = achado?.alvo.cursor ?? .seta
        if forma != formaCursor { formaCursor = forma }
        let id = achado?.id
        if id != hover { hover = id }
    }

    var fatorCursor: CGFloat { max(1.4, tamanho.width / 640) * velocidade }

    /// Na transmissão a mesa só é recapturada quando algo muda (o cursor vai à parte).
    private func mexeu() { if telaVirtual { Transmissao.shared.mexeu() } }

    func moveCursor(_ d: CGSize) {
        guard tamanho.width > 0 else { return }
        cursor = CGPoint(x: min(max(0, cursor.x + d.width), tamanho.width - 2),
                         y: min(max(0, cursor.y + d.height), tamanho.height - 2))
        passa(cursor)
        if sessao != nil { move(cursor) }
        if telaVirtual { Transmissao.shared.cursorMudou() }
    }

    func tocouWeb(janela id: UUID?) {
        if let j = janela(id) { traz(j) }
        menu = nil
        if foco != nil { foco = nil }
    }

    // MARK: mouse Bluetooth

    func configura(_ mouse: GCMouse) {
        guard let entrada = mouse.mouseInput else { return }
        entrada.mouseMovedHandler = { _, dx, dy in
            MainActor.assumeIsolated {
                let m = Mesa.shared
                guard m.modo == .cursor else { return }
                m.moveCursor(CGSize(width: CGFloat(dx) * m.velocidade, height: CGFloat(-dy) * m.velocidade))
            }
        }
        entrada.leftButton.pressedChangedHandler = { _, _, apertado in
            MainActor.assumeIsolated {
                let m = Mesa.shared
                guard m.modo == .cursor else { return }
                if apertado { m.pressiona(m.cursor) } else { m.solta(m.cursor) }
            }
        }
        entrada.rightButton?.pressedChangedHandler = { _, _, apertado in
            MainActor.assumeIsolated {
                let m = Mesa.shared
                if apertado && m.modo == .cursor { m.cliqueDireito(m.cursor) }
            }
        }
        entrada.scroll.valueChangedHandler = { _, x, y in
            MainActor.assumeIsolated {
                let m = Mesa.shared
                guard m.modo == .cursor else { return }
                m.rola(m.cursor, CGSize(width: CGFloat(-x) * 12, height: CGFloat(-y) * 12))
            }
        }
    }

    // MARK: teclado

    func focoMudou(_ antigo: Foco?) {
        guard antigo != foco else { return }
        if foco != nil {
            // digitando no teclado do PC: o do iPhone só atrapalharia
            if !(telaVirtual && Transmissao.shared.pcNoComando) { captura?.mostra(true) }
        } else if modo == .toque {
            captura?.mostra(false)
        }
    }

    func alternaTeclado() {
        guard let c = captura else { return }
        c.mostra(!c.mostraTeclado)
    }

    func digita(_ texto: String) {
        mexeu()
        if texto == "\n" || texto == "\r" { enter(); return }
        if texto == "\t" { return }
        switch foco {
        case .busca:
            busca += texto
            buscaIndice = 0
        case .endereco(let id):
            guard let n = janela(id)?.navegador else { return }
            if n.selecionado { n.endereco = ""; n.selecionado = false }
            n.endereco += texto
        case .web(let id):
            janela(id)?.navegador?.atual.digita(texto)
        case .loja:
            Loja.shared.texto += texto
        case .nota(let id):
            guard let j = janela(id) else { return }
            let nota = j.notaAtual ?? novaNota(em: j)
            notas.edita(nota) { $0 += texto }
        case nil:
            if let c = frente?.calculadora {
                for ch in texto { c.teclaDoTeclado(String(ch)) }
            }
        }
    }

    func apaga() {
        mexeu()
        switch foco {
        case .busca:
            if !busca.isEmpty { busca.removeLast() }
            buscaIndice = 0
        case .endereco(let id):
            guard let n = janela(id)?.navegador else { return }
            if n.selecionado { n.endereco = ""; n.selecionado = false } else if !n.endereco.isEmpty { n.endereco.removeLast() }
        case .web(let id):
            janela(id)?.navegador?.atual.apaga()
        case .loja:
            if !Loja.shared.texto.isEmpty { Loja.shared.texto.removeLast() }
        case .nota(let id):
            guard let nota = janela(id)?.notaAtual else { return }
            notas.edita(nota) { if !$0.isEmpty { $0.removeLast() } }
        case nil:
            frente?.calculadora?.apaga()
        }
    }

    func enter() {
        mexeu()
        switch foco {
        case .busca:
            let r = resultados
            if r.indices.contains(buscaIndice) { executa(r[buscaIndice]) }
        case .endereco(let id):
            guard let n = janela(id)?.navegador else { return }
            n.vai(n.endereco)
            foco = nil
        case .web(let id):
            janela(id)?.navegador?.atual.enter()
        case .loja:
            if let site = Loja.shared.siteDigitado, !Loja.shared.tem(site) { Loja.shared.instala(site); Loja.shared.texto = "" }
            foco = nil
        case .nota:
            digitaNaNota("\n")
        case nil:
            frente?.calculadora?.tecla("=")
        }
    }

    private func digitaNaNota(_ t: String) {
        guard case .nota(let id) = foco, let j = janela(id) else { return }
        let nota = j.notaAtual ?? novaNota(em: j)
        notas.edita(nota) { $0 += t }
    }

    /// Teclas especiais e atalhos de um teclado de verdade. Devolve true se tratou.
    func tecla(_ k: UIKey) -> Bool {
        mexeu()
        let cmd = k.modifierFlags.contains(.command)
        let ctrl = k.modifierFlags.contains(.control)
        switch k.keyCode {
        case .keyboardEscape:
            esc()
            return true
        case .keyboardUpArrow where buscaAberta:
            buscaIndice = max(0, buscaIndice - 1)
            return true
        case .keyboardDownArrow where buscaAberta:
            buscaIndice = min(max(0, resultados.count - 1), buscaIndice + 1)
            return true
        default:
            break
        }
        guard cmd else { return false }
        atalho(k.charactersIgnoringModifiers.lowercased(), ctrl: ctrl)
        return true
    }

    /// Teclas sem letra vindas do teclado do computador (navegador ou DeskOS para PC).
    func teclaPC(_ nome: String) {
        mexeu()
        switch nome {
        case "Enter": enter()
        case "Backspace": apaga()
        case "Escape":
            if case .web(let id) = foco, menu == nil, !buscaAberta, telaCheia == nil { janela(id)?.navegador?.atual.especial(nome) } else { esc() }
        case "ArrowUp" where buscaAberta: buscaIndice = max(0, buscaIndice - 1)
        case "ArrowDown" where buscaAberta: buscaIndice = min(max(0, resultados.count - 1), buscaIndice + 1)
        default: frente?.navegador?.atual.especial(nome)
        }
    }

    /// Cursor posto direto num ponto (mouse do computador).
    func poeCursor(_ p: CGPoint) {
        moveCursor(CGSize(width: p.x - cursor.x, height: p.y - cursor.y))
    }

    func atalho(_ letra: String, ctrl: Bool = false) {
        mexeu()
        switch letra {
        case "t": novaAba()
        case "n": novaJanela(frente?.app == .web ? .navegador : frente?.app ?? .navegador)
        case "w": fechaAbaOuJanela()
        case "l": if let j = frente, j.app == .navegador { focaEndereco(j) }
        case "k", " ": alternaBusca()
        case "m": if let j = frente { minimiza(j) }
        case "q": if let j = frente { fechaApp(j) }
        case "r": frente?.navegador?.atual.web.reload()
        case ",": abre(.ajustes)
        case "`", "\t": proximaJanela()
        case "[": frente?.navegador?.atual.web.goBack()
        case "]": frente?.navegador?.atual.web.goForward()
        case "f" where ctrl: if let j = frente { alternaTelaCheia(j) }
        default: break
        }
    }

    func esc() {
        mexeu()
        if menu != nil { menu = nil; return }
        if buscaAberta { fechaBusca(); return }
        if telaCheia != nil { withAnimation(.spring(response: 0.4, dampingFraction: 0.9)) { telaCheia = nil }; return }
        foco = nil
    }

    // MARK: janelas

    func abre(_ app: AppID) {
        if let j = janelas.last(where: { $0.app == app }) {
            mostra(j)
        } else {
            novaJanela(app)
        }
    }

    @discardableResult
    func novaJanela(_ app: AppID, url: URL? = nil, web: AppWeb? = nil, animado: Bool = true) -> Janela {
        let j = Janela(app: app, quadro: quadroInicial(app), url: url, web: web)
        Codificador.anota("abriu janela \(app.rawValue)")
        if app == .notas { j.notaAtual = notas.lista.first?.id }
        if animado {
            withAnimation(.spring(response: 0.38, dampingFraction: 0.84)) { janelas.append(j) }
            Haptica.suave()
        } else {
            janelas.append(j)
        }
        return j
    }

    func quadroInicial(_ app: AppID) -> CGRect {
        let util = areaUtil
        var t = app.tamanhoIdeal(cursor: modo == .cursor)
        t.width = min(t.width, util.width * 0.94)
        t.height = min(t.height, util.height * 0.96)
        let passo = CGFloat(janelas.filter { !$0.minimizada }.count % 6) * 28
        let x = util.midX - t.width / 2 - 40 + passo
        let y = util.minY + max(6, (util.height - t.height) / 2 - 12) + passo * 0.6
        return ajusta(CGRect(x: x, y: y, width: t.width, height: t.height), app: app)
    }

    func ajusta(_ q: CGRect, app: AppID) -> CGRect {
        let util = areaUtil
        var r = q
        if let fixo = app.tamanhoFixo {
            r.size = CGSize(width: min(fixo.width, util.width), height: min(fixo.height, util.height))
        } else {
            r.size.width = min(max(r.width, min(app.tamanhoMinimo.width, util.width)), util.width)
            r.size.height = min(max(r.height, min(app.tamanhoMinimo.height, util.height)), util.height)
        }
        r.origin.x = min(max(r.minX, util.minX - r.width + 120), util.maxX - 120)
        r.origin.y = min(max(r.minY, util.minY), util.maxY - 40)
        return r
    }

    func traz(_ j: Janela) {
        guard let i = janelas.firstIndex(where: { $0 === j }), i != janelas.count - 1 else { return }
        janelas.remove(at: i)
        janelas.append(j)
    }

    func mostra(_ j: Janela) {
        if j.minimizada {
            withAnimation(.spring(response: 0.42, dampingFraction: 0.82)) { j.minimizada = false }
        }
        traz(j)
    }

    func fecha(_ j: Janela) {
        if foco?.janela == j.id { foco = nil }
        if telaCheia == j.id { telaCheia = nil }
        j.navegador?.encerra()
        withAnimation(.spring(response: 0.3, dampingFraction: 0.9)) { janelas.removeAll { $0 === j } }
        Haptica.leve()
    }

    func fechaApp(_ dela: Janela) {
        for j in janelas where j.chaveDock == dela.chaveDock { fecha(j) }
    }

    func fechaTudo() {
        for j in janelas { fecha(j) }
    }

    func minimiza(_ j: Janela) {
        if foco?.janela == j.id { foco = nil }
        if telaCheia == j.id { telaCheia = nil }
        withAnimation(.spring(response: 0.45, dampingFraction: 0.86)) { j.minimizada = true }
        Haptica.suave()
    }

    func minimizaTudo() {
        for j in janelas where !j.minimizada { minimiza(j) }
    }

    func zoom(_ j: Janela) {
        withAnimation(.spring(response: 0.42, dampingFraction: 0.88)) {
            if j.maximizada {
                j.quadro = j.quadroNormal ?? quadroInicial(j.app)
                j.maximizada = false
            } else if j.app.tamanhoFixo == nil {
                j.quadroNormal = j.quadro
                j.quadro = areaUtil
                j.maximizada = true
            }
        }
        Haptica.suave()
    }

    func alternaTelaCheia(_ j: Janela) {
        guard j.app.tamanhoFixo == nil else { return }
        withAnimation(.spring(response: 0.45, dampingFraction: 0.9)) {
            telaCheia = telaCheia == j.id ? nil : j.id
        }
        traz(j)
        Haptica.suave()
        if telaCheia != nil { avisa("Tela cheia", "Esc ou ⌃⌘F para sair.", simbolo: "arrow.up.left.and.arrow.down.right") }
    }

    func proximaJanela() {
        let visiveis = janelas.filter { !$0.minimizada }
        if visiveis.count > 1, let primeira = visiveis.first {
            traz(primeira)
        } else if let m = janelas.first(where: { $0.minimizada }) {
            mostra(m)
        }
        Haptica.leve()
    }

    func organiza() {
        let lista = janelas.filter { !$0.minimizada }
        guard !lista.isEmpty else { return }
        let util = areaUtil.insetBy(dx: 12, dy: 10)
        let colunas = Int(ceil(sqrt(Double(lista.count))))
        let linhas = Int(ceil(Double(lista.count) / Double(colunas)))
        let w = (util.width - CGFloat(colunas - 1) * 12) / CGFloat(colunas)
        let h = (util.height - CGFloat(linhas - 1) * 12) / CGFloat(linhas)
        withAnimation(.spring(response: 0.5, dampingFraction: 0.86)) {
            telaCheia = nil
            for (i, j) in lista.enumerated() {
                let c = i % colunas, l = i / colunas
                j.maximizada = false
                j.quadro = ajusta(CGRect(x: util.minX + CGFloat(c) * (w + 12), y: util.minY + CGFloat(l) * (h + 12), width: w, height: h), app: j.app)
            }
        }
        Haptica.suave()
    }

    func arrastoJanela(_ j: Janela) -> (FaseArrasto, CGSize) -> Void {
        { [weak self] fase, t in
            guard let self else { return }
            switch fase {
            case .comeca:
                if self.telaCheia == j.id { self.telaCheia = nil }
                if j.maximizada, let normal = j.quadroNormal {
                    // sai do zoom e fica debaixo do dedo
                    let px = self.cursorOuDedo.x
                    j.maximizada = false
                    j.quadro = CGRect(x: px - normal.width / 2, y: j.quadro.minY, width: normal.width, height: normal.height)
                }
                j.inicioArrasto = CGRect(origin: CGPoint(x: j.quadro.minX - t.width, y: j.quadro.minY - t.height), size: j.quadro.size)
                Haptica.pega()
            case .muda:
                var q = j.inicioArrasto
                q.origin.x += t.width
                q.origin.y = max(Metrica.barra, q.origin.y + t.height)
                q.origin.x = min(max(q.minX, -q.width + 100), self.tamanho.width - 100)
                q.origin.y = min(q.minY, self.tamanho.height - 60)
                j.quadro = q
            case .termina:
                if j.quadro.minY <= Metrica.barra + 1 && self.cursorOuDedo.y < Metrica.barra + 6 && j.app.tamanhoFixo == nil {
                    self.zoom(j)
                }
            }
        }
    }

    func redimensiona(_ j: Janela) -> (FaseArrasto, CGSize) -> Void {
        { [weak self] fase, t in
            guard let self else { return }
            switch fase {
            case .comeca:
                j.maximizada = false
                j.inicioArrasto = CGRect(origin: j.quadro.origin, size: CGSize(width: j.quadro.width - t.width, height: j.quadro.height - t.height))
            case .muda:
                let minimo = j.app.tamanhoMinimo
                let w = min(max(minimo.width, j.inicioArrasto.width + t.width), self.tamanho.width - j.quadro.minX)
                let h = min(max(minimo.height, j.inicioArrasto.height + t.height), self.tamanho.height - j.quadro.minY)
                j.quadro.size = CGSize(width: w, height: h)
            case .termina:
                break
            }
        }
    }

    var cursorOuDedo: CGPoint { modo == .cursor ? cursor : (sessao?.ultimo ?? cursor) }

    func pontoDoDock(_ chave: String) -> CGPoint {
        if let q = alvos["dock-\(chave)"]?.quadro, q.width > 0 { return CGPoint(x: q.midX, y: q.midY) }
        return CGPoint(x: tamanho.width / 2, y: tamanho.height - 30)
    }

    func clicaDock(_ app: AppID) {
        menu = nil
        let doApp = janelas.filter { $0.app == app }
        if doApp.isEmpty {
            pula(app.rawValue)
            novaJanela(app)
        } else if let visivel = doApp.last(where: { !$0.minimizada }) {
            traz(visivel)
            Haptica.leve()
        } else if let m = doApp.last {
            mostra(m)
            Haptica.suave()
        }
    }

    func pula(_ chave: String) {
        withAnimation(.spring(response: 0.22, dampingFraction: 0.5)) { pulando = chave }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.24) {
            withAnimation(.spring(response: 0.3, dampingFraction: 0.55)) { Mesa.shared.pulando = nil }
        }
    }

    /// Escala do ícone da Dock com o cursor perto (efeito de lupa).
    func escalaDock(_ i: Int, de n: Int) -> CGFloat {
        guard modo == .cursor, menu == nil else { return 1 }
        let tam = tamanhoIcone
        guard cursor.y > tamanho.height - tam * 2.4 else { return 1 }
        let total = CGFloat(n) * tam + CGFloat(n - 1) * 8
        let cx = tamanho.width / 2 - total / 2 + tam / 2 + CGFloat(i) * (tam + 8)
        let f = max(0, 1 - abs(cursor.x - cx) / (tam * 2.6))
        return 1 + 0.5 * (f * f * (3 - 2 * f))
    }

    // MARK: navegador

    func focaEndereco(_ j: Janela) {
        guard j.app == .navegador, let n = j.navegador else { return }
        n.endereco = n.atual.inicio ? "" : (n.atual.url?.absoluteString ?? "")
        n.selecionado = !n.endereco.isEmpty
        foco = .endereco(j.id)
    }

    func novaAba() {
        if let j = frente, j.app == .navegador, let n = j.navegador {
            withAnimation(.spring(response: 0.3, dampingFraction: 0.86)) { n.novaAba() }
            focaEndereco(j)
        } else {
            let j = novaJanela(.navegador)
            focaEndereco(j)
        }
    }

    func fechaAbaOuJanela() {
        guard let j = frente else { return }
        if let n = j.navegador, n.abas.count > 1 {
            withAnimation(.spring(response: 0.3, dampingFraction: 0.86)) { n.fecha(n.atual) }
        } else {
            fecha(j)
        }
    }

    func abreURL(_ url: URL) {
        if let j = janelas.last(where: { $0.app == .navegador }), let n = j.navegador {
            mostra(j)
            if n.atual.inicio { n.atual.carrega(url) } else { withAnimation(.spring(response: 0.3, dampingFraction: 0.86)) { n.novaAba(url) } }
        } else {
            novaJanela(.navegador, url: url)
        }
    }

    func abreArquivo(_ url: URL) {
        abreURL(url)
    }

    func abreNota(_ id: UUID) {
        let j = janelas.last(where: { $0.app == .notas }) ?? novaJanela(.notas)
        j.notaAtual = id
        mostra(j)
    }

    @discardableResult
    func novaNota(em j: Janela) -> UUID {
        let id = notas.nova()
        j.notaAtual = id
        return id
    }

    func aplicaBloqueio() {
        for j in janelas {
            for aba in j.navegador?.abas ?? [] { aba.aplicaBloqueio() }
        }
    }

    // MARK: busca

    func alternaBusca() {
        if buscaAberta { fechaBusca(); return }
        menu = nil
        busca = ""
        buscaIndice = 0
        withAnimation(.spring(response: 0.3, dampingFraction: 0.85)) { buscaAberta = true }
        foco = .busca
        Haptica.leve()
    }

    func fechaBusca() {
        withAnimation(.easeOut(duration: 0.18)) { buscaAberta = false }
        if foco == .busca { foco = nil }
    }

    var resultados: [ResultadoBusca] {
        let q = busca.trimmingCharacters(in: .whitespaces)
        guard !q.isEmpty else {
            return AppID.doSistema.map { app in
                ResultadoBusca(id: app.rawValue, titulo: app.nome, detalhe: "Aplicativo", simbolo: app.simbolo, app: app, acao: { Mesa.shared.abre(app) })
            }
        }
        let n = Mesa.normaliza(q)
        var r: [ResultadoBusca] = []
        for app in AppID.doSistema where Mesa.normaliza(app.nome).contains(n) {
            r.append(ResultadoBusca(id: app.rawValue, titulo: app.nome, detalhe: "Aplicativo", simbolo: app.simbolo, app: app, acao: { Mesa.shared.abre(app) }))
        }
        for a in (Loja.shared.instalados + Loja.catalogo.filter { !Loja.shared.tem($0) }).filter({ Mesa.normaliza($0.nome).contains(n) }).prefix(3) {
            let tem = Loja.shared.tem(a)
            r.append(ResultadoBusca(id: a.chave, titulo: a.nome, detalhe: tem ? "App instalado" : "Instalar da Loja", simbolo: "app.fill", app: nil, web: a,
                                    acao: { tem ? Mesa.shared.abreWeb(a) : Loja.shared.instala(a) }))
        }
        for nota in notas.lista.filter({ Mesa.normaliza($0.texto).contains(n) }).prefix(3) {
            let id = nota.id
            r.append(ResultadoBusca(id: id.uuidString, titulo: nota.titulo, detalhe: "Nota", simbolo: "note.text", app: nil, acao: { Mesa.shared.abreNota(id) }))
        }
        let site = !q.contains(" ") && q.contains(".")
        r.append(ResultadoBusca(id: "web", titulo: site ? "Abrir \(q)" : "Pesquisar “\(q)” na web", detalhe: "Navegador",
                                simbolo: site ? "globe" : "magnifyingglass", app: nil, acao: { Mesa.shared.abreURL(Navegador.url(de: q)) }))
        return r
    }

    func executa(_ r: ResultadoBusca) {
        fechaBusca()
        r.acao()
    }

    static func normaliza(_ s: String) -> String {
        s.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: Locale(identifier: "pt_BR"))
    }

    // MARK: avisos

    func avisa(_ titulo: String, _ texto: String, simbolo: String = "info.circle.fill") {
        let a = Aviso(titulo: titulo, texto: texto, simbolo: simbolo)
        withAnimation(.spring(response: 0.4, dampingFraction: 0.82)) {
            avisos.append(a)
            if avisos.count > 3 { avisos.removeFirst() }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 4.5) {
            withAnimation(.easeInOut(duration: 0.3)) { Mesa.shared.avisos.removeAll { $0.id == a.id } }
        }
    }

    func importar() {
        guard let vc = hospedeiro else { return }
        menu = nil
        let seletor = UIDocumentPickerViewController(forOpeningContentTypes: [.item], asCopy: true)
        seletor.allowsMultipleSelection = true
        seletor.delegate = SeletorArquivos.shared
        vc.present(seletor, animated: true)
        if modo == .cursor { avisa("Escolha no iPhone", "Os arquivos vão para Documentos.", simbolo: "iphone") }
    }

    func cliqueNoFundo() {
        menu = nil
        foco = nil
    }
}
