import CoreImage
import Network
import QuartzCore
import SwiftUI
import UIKit
import VideoToolbox

/// Mostra a mesa num navegador da mesma rede Wi‑Fi, sem cabo.
///
/// O iPhone abre dois servidores: HTTP na porta 8080 (entrega a página `receptor.html`)
/// e WebSocket na 8081 (código de 4 dígitos, depois os quadros). A mesa é desenhada
/// numa janela fora da tela, codificada em H.264 pelo VideoToolbox e
/// enviada em pedaços AVCC. Navegadores sem H.264 recebem JPEG.
///
/// Pacote binário: [u8 tipo][f64 tempo em ms][dados]: 1 avcC, 2 quadro-chave, 3 quadro, 4 JPEG.
@MainActor
@Observable
final class Transmissao {
    static let shared = Transmissao()
    static let portaHTTP: UInt16 = 8080
    /// Pixels do vídeo: 1080p, para um monitor Full HD mostrar ponto a ponto.
    static let largura = 1920, altura = 1080
    /// Pontos da mesa: menos ampliada que em 720p, com mais espaço para as janelas.
    static let pontos = CGSize(width: 1440, height: 810)
    static let escala = CGFloat(largura) / pontos.width

    var ativa = false
    var codigo = "0000"
    var endereco: String?
    var erro: String?
    var conectados = 0
    var fps = 0

    /// true logo depois de o mouse ou o teclado do computador mexer na mesa.
    var pcNoComando: Bool { CACurrentMediaTime() - ultimoPC < 20 }
    @ObservationIgnored private var ultimoPC: CFTimeInterval = -100
    /// Códigos errados somando todas as conexões: contra quem fica tentando adivinhar.
    @ObservationIgnored private var errosCodigo = 0
    @ObservationIgnored private var fechadoAte: CFTimeInterval = 0
    @ObservationIgnored private var http: NWListener?
    @ObservationIgnored private var ws: NWListener?
    @ObservationIgnored private var clientes: [ObjectIdentifier: Cliente] = [:]
    @ObservationIgnored private var janela: UIWindow?
    @ObservationIgnored private weak var conteudo: UIView?
    /// O pedaço da janela que é fotografado, com 1920/3 × 1080/3 pontos.
    @ObservationIgnored private weak var moldura: UIView?
    @ObservationIgnored private var relogio: BatidaQuadros?
    @ObservationIgnored private var codificador: Codificador?
    @ObservationIgnored private var pool: CVPixelBufferPool?
    @ObservationIgnored private var anterior: CVPixelBuffer?
    /// Quadros repetidos que ainda faltam mandar depois que a imagem parou: deixam o texto nítido.
    @ObservationIgnored private var retoques = 0
    @ObservationIgnored private var repete = true
    @ObservationIgnored private var taxa = Codificador.taxaMaxima
    @ObservationIgnored private var mexeuTaxa: CFTimeInterval = 0
    @ObservationIgnored private var contador = 0
    @ObservationIgnored private var quadrosSeg = 0
    @ObservationIgnored private var capturasSeg = 0
    @ObservationIgnored private var inicioSeg = CACurrentMediaTime()
    /// A captura roda na linha principal: depois de cada quadro sobra uma folga curta,
    /// para o trackpad e o resto do app continuarem respondendo.
    @ObservationIgnored private var liberaEm: CFTimeInterval = 0
    @ObservationIgnored private var somaCaptura: Double = 0
    @ObservationIgnored private var somaSeg: Double = 0
    /// Até quando capturar sem parar (algo mudou há pouco: animações levam uns instantes).
    @ObservationIgnored private var movimentoAte: CFTimeInterval = 0
    @ObservationIgnored private var ultimaCaptura: CFTimeInterval = 0
    @ObservationIgnored private let filaJPEG = DispatchQueue(label: "deskos.jpeg", qos: .userInitiated)
    @ObservationIgnored private var fazendoJPEG = false
    /// Pixels por ponto da tela do iPhone (3 no iPhone comum). A moldura da mesa tem 1920/3 × 1080/3 pontos:
    /// assim o iOS desenha exatamente os pixels do vídeo, e não 9 vezes mais para depois encolher.
    @ObservationIgnored private var telaEscala: CGFloat = 1
    @ObservationIgnored private var comparacao = ""
    @ObservationIgnored private var comparou = false
    @ObservationIgnored private var comparando = false
    /// As cores já na forma da tela do iPhone: converter 2 milhões de pixels por quadro custa caro.
    private static let corTela = CGColorSpace(name: CGColorSpace.displayP3)!
    private static let corComum = CGColorSpace(name: CGColorSpace.sRGB)!

    var url: String? { endereco.map { "http://\($0):\(Self.portaHTTP)" } }

    // MARK: liga e desliga

    func liga(codigo fixo: String? = nil) {
        guard !ativa else { return }
        guard Mesa.shared.telaExterna == nil || Mesa.shared.telaVirtual else {
            erro = "Desligue o monitor por cabo antes."
            return
        }
        erro = nil
        codigo = fixo ?? ProcessInfo.processInfo.environment["DESK_CODIGO"] ?? String(format: "%04d", Int.random(in: 0...9999))
        endereco = Self.ipWiFi()
        do {
            let h = try NWListener(using: .tcp, on: NWEndpoint.Port(rawValue: Self.portaHTTP)!)
            h.newConnectionHandler = { c in MainActor.assumeIsolated { Transmissao.shared.serveHTTP(c) } }
            h.stateUpdateHandler = { estado in
                if case .failed(let e) = estado { MainActor.assumeIsolated { Transmissao.shared.falhou(e) } }
            }
            h.start(queue: .main)
            http = h

            // sem juntar pacotes pequenos (Nagle) e com prioridade de vídeo ao vivo no Wi‑Fi
            let tcp = NWProtocolTCP.Options()
            tcp.noDelay = true
            let parametros = NWParameters(tls: nil, tcp: tcp)
            parametros.serviceClass = .interactiveVideo
            let opcoes = NWProtocolWebSocket.Options()
            opcoes.autoReplyPing = true
            opcoes.maximumMessageSize = 1 << 20
            parametros.defaultProtocolStack.applicationProtocols.insert(opcoes, at: 0)
            let w = try NWListener(using: parametros, on: NWEndpoint.Port(rawValue: Self.portaHTTP + 1)!)
            w.newConnectionHandler = { c in MainActor.assumeIsolated { Transmissao.shared.novoCliente(c) } }
            w.stateUpdateHandler = { estado in
                if case .failed(let e) = estado { MainActor.assumeIsolated { Transmissao.shared.falhou(e) } }
            }
            w.start(queue: .main)
            ws = w
        } catch {
            falhou(error)
            return
        }
        withAnimation(.easeInOut(duration: 0.3)) { ativa = true }
        UIApplication.shared.isIdleTimerDisabled = true
        Haptica.sucesso()
    }

    func desliga() {
        http?.cancel(); http = nil
        ws?.cancel(); ws = nil
        for c in clientes.values { c.conexao.cancel() }
        clientes.removeAll()
        paraCaptura()
        withAnimation(.easeInOut(duration: 0.3)) {
            ativa = false
            conectados = 0
        }
        UIApplication.shared.isIdleTimerDisabled = false
    }

    private func falhou(_ e: Error) {
        desliga()
        erro = "Não consegui abrir a transmissão (\(e.localizedDescription))."
    }

    /// Volta do segundo plano: o iOS pode ter derrubado os servidores.
    func voltouAoApp() {
        guard ativa else { return }
        if http?.state != .ready || ws?.state != .ready {
            let mesmoCodigo = codigo // quem já estava no navegador entra de novo sozinho
            desliga()
            liga(codigo: mesmoCodigo)
        }
        endereco = Self.ipWiFi()
    }

    // MARK: HTTP (só a página)

    private func serveHTTP(_ c: NWConnection) {
        c.start(queue: .main)
        c.receive(minimumIncompleteLength: 1, maximumLength: 16 * 1024) { dados, _, _, _ in
          MainActor.assumeIsolated {
            let pedido = dados.flatMap { String(data: $0, encoding: .utf8) } ?? ""
            let caminho = pedido.split(separator: " ").dropFirst().first.map(String.init) ?? "/"
            let corpo: Data
            let status: String
            let tipo: String
            if caminho == "/" || caminho.hasPrefix("/?") || caminho.hasPrefix("/index") {
                corpo = Self.pagina
                status = "200 OK"
                tipo = "text/html; charset=utf-8"
            } else if caminho == "/deskos.json" {
                // o DeskOS para PC procura isto na rede para achar o iPhone sozinho
                corpo = Data(#"{"app":"DeskOS","ws":8081,"controle":true}"#.utf8)
                status = "200 OK"
                tipo = "application/json"
            } else {
                corpo = Data("Não encontrado".utf8)
                status = "404 Not Found"
                tipo = "text/plain; charset=utf-8"
            }
            let cabecalho = "HTTP/1.1 \(status)\r\nContent-Type: \(tipo)\r\nContent-Length: \(corpo.count)\r\nCache-Control: no-store\r\nConnection: close\r\n\r\n"
            c.send(content: Data(cabecalho.utf8) + corpo, completion: .contentProcessed { _ in c.cancel() })
          }
        }
    }

    static let pagina: Data = {
        guard let url = Bundle.main.url(forResource: "receptor", withExtension: "html"),
              let d = try? Data(contentsOf: url) else { return Data("DeskOS".utf8) }
        return d
    }()

    // MARK: WebSocket

    private func novoCliente(_ c: NWConnection) {
        let cliente = Cliente(conexao: c)
        let id = ObjectIdentifier(cliente)
        clientes[id] = cliente
        c.stateUpdateHandler = { estado in
            switch estado {
            case .failed, .cancelled:
                MainActor.assumeIsolated { Transmissao.shared.saiu(id) }
            default: break
            }
        }
        c.start(queue: .main)
        cliente.envia(texto: ["t": "info", "w": Self.largura, "h": Self.altura])
        recebe(cliente, id)
    }

    private func recebe(_ cliente: Cliente, _ id: ObjectIdentifier) {
        cliente.conexao.receiveMessage { dados, contexto, _, erro in
            MainActor.assumeIsolated {
                let t = Transmissao.shared
                guard erro == nil else { cliente.conexao.cancel(); return }
                let meta = contexto?.protocolMetadata(definition: NWProtocolWebSocket.definition) as? NWProtocolWebSocket.Metadata
                if meta?.opcode == .close { cliente.conexao.cancel(); return }
                if meta?.opcode == .text, let dados,
                   let obj = try? JSONSerialization.jsonObject(with: dados) as? [String: Any] {
                    t.mensagem(obj, de: cliente)
                }
                if t.clientes[id] != nil { t.recebe(cliente, id) }
            }
        }
    }

    private func mensagem(_ m: [String: Any], de c: Cliente) {
        switch m["t"] as? String {
        case "ola":
            guard CACurrentMediaTime() >= fechadoAte else {
                c.envia(texto: ["t": "erro", "m": "Muitas tentativas. Espere 30 segundos."])
                return
            }
            guard (m["codigo"] as? String) == codigo else {
                c.tentativas += 1
                errosCodigo += 1
                if errosCodigo >= 10 {
                    errosCodigo = 0
                    fechadoAte = CACurrentMediaTime() + 30
                    codigo = String(format: "%04d", Int.random(in: 0...9999))
                }
                c.envia(texto: ["t": "erro", "m": "Código errado. Confira o código no iPhone."])
                if c.tentativas >= 5 { c.conexao.cancel() }
                Haptica.erro()
                return
            }
            // uma tela por vez: duas dividiriam o Wi‑Fi do iPhone e travariam as duas
            for outro in clientes.values where outro !== c && outro.ok {
                outro.ok = false
                outro.envia(texto: ["t": "erro", "m": "A mesa foi aberta em outra tela. Digite o código para trazê-la de volta."])
            }
            c.ok = true
            c.jpeg = (m["modo"] as? String) == "jpeg"
            c.precisaChave = true
            errosCodigo = 0
            c.envia(texto: ["t": "ok", "controle": true])
            c.envia(texto: Self.estadoCursor())
            mexeu()
            repete = true
            if !c.jpeg, let config = codificador?.config { c.envia(pacote: Self.pacote(1, Self.agoraMs(), config)) }
            codificador?.pedeChave()
            atualizaConectados()
            if m["medir"] as? Bool == true { compara() }
        case "p":
            c.envia(texto: ["t": "p", "a": m["a"] ?? 0, "s": Self.agoraMs()])
        case "chave":
            c.precisaChave = true
            repete = true
            codificador?.pedeChave()
        default:
            if c.ok { comando(m) }
        }
    }

    /// Mouse e teclado do computador. Só chega aqui quem digitou o código certo.
    private func comando(_ m: [String: Any]) {
        guard let tipo = m["t"] as? String, tipo != "k" else { return }
        let mesa = Mesa.shared
        guard mesa.telaVirtual, mesa.modo == .cursor else { return }
        ultimoPC = CACurrentMediaTime()
        if let x = m["x"] as? Double, let y = m["y"] as? Double, x.isFinite, y.isFinite {
            mesa.poeCursor(CGPoint(x: x * mesa.tamanho.width, y: y * mesa.tamanho.height))
        }
        switch tipo {
        case "dn": mesa.pressiona(mesa.cursor)
        case "up": mesa.solta(mesa.cursor)
        case "rc": mesa.cliqueDireito(mesa.cursor)
        case "wh":
            guard let dx = m["dx"] as? Double, let dy = m["dy"] as? Double, dx.isFinite, dy.isFinite else { return }
            mesa.rola(mesa.cursor, CGSize(width: min(max(dx, -2000), 2000), height: min(max(dy, -2000), 2000)))
        case "tx": if let s = m["s"] as? String { mesa.digita(String(s.prefix(5000))) }
        case "kb": if let k = m["k"] as? String { mesa.teclaPC(k) }
        case "at": if let k = m["k"] as? String { mesa.atalho(k, ctrl: (m["c"] as? Bool) ?? false) }
        default: break
        }
    }

    private func saiu(_ id: ObjectIdentifier) {
        guard clientes.removeValue(forKey: id) != nil else { return }
        atualizaConectados()
    }

    private func atualizaConectados() {
        let n = clientes.values.filter(\.ok).count
        conectados = n
        if n > 0 && janela == nil { comecaCaptura() }
        if n == 0 && janela != nil { paraCaptura() }
    }

    // MARK: captura

    private func comecaCaptura() {
        guard let cena = Mesa.shared.cenaTelefone else { return }
        Mesa.shared.conectaVirtual("Navegador · \(Self.largura)×\(Self.altura)")
        let j = UIWindow(windowScene: cena)
        j.windowLevel = UIWindow.Level(rawValue: UIWindow.Level.normal.rawValue - 1)
        j.isUserInteractionEnabled = false
        // A mesa tem 1440×810 pontos e é ampliada para os 1920×1080 pixels do vídeo. O conteúdo é
        // desenhado já nessa escala: cada pixel do vídeo sai nítido, sem esticar imagem pronta.
        let raiz = UIHostingController(rootView: RaizExterna(transmitida: true))
        raiz.view.backgroundColor = .black
        let base = UIViewController()
        base.view.backgroundColor = .black
        base.traitOverrides.displayScale = Self.escala
        telaEscala = max(1, cena.screen.scale)
        base.addChild(raiz)
        let m = UIView()
        m.backgroundColor = .black
        m.clipsToBounds = true
        m.addSubview(raiz.view)
        base.view.addSubview(m)
        moldura = m
        raiz.view.autoresizingMask = []
        raiz.view.bounds = CGRect(origin: .zero, size: Self.pontos)
        raiz.didMove(toParent: base)
        j.rootViewController = base
        conteudo = raiz.view
        // A janela continua grande: o SwiftUI só desenha o que cabe no tamanho dela, sem contar a redução.
        // Numa janela de 640×360 o papel de parede e as listas saíam cortados.
        j.frame = CGRect(x: 0, y: 0, width: Self.largura, height: Self.altura)
        dimensiona(por: telaEscala)
        j.isHidden = false
        janela = j
        // a janela principal (o trackpad) fica por cima
        cena.windows.first { $0 !== j && $0.windowLevel == .normal }?.makeKeyAndVisible()

        let atributos: [String: Any] = [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
            kCVPixelBufferWidthKey as String: Self.largura,
            kCVPixelBufferHeightKey as String: Self.altura,
            kCVPixelBufferCGBitmapContextCompatibilityKey as String: true,
            kCVPixelBufferIOSurfacePropertiesKey as String: [:] as [String: Any],
        ]
        var novoPool: CVPixelBufferPool?
        CVPixelBufferPoolCreate(nil, nil, atributos as CFDictionary, &novoPool)
        pool = novoPool
        codificador = Codificador(largura: Self.largura, altura: Self.altura) { tipo, tempo, dados in
            Task { @MainActor in Transmissao.shared.saida(tipo, tempo, dados) }
        }
        let r = BatidaQuadros { Transmissao.shared.quadro() }
        r.comeca()
        relogio = r
    }

    /// Moldura com `por` pixels de vídeo em cada ponto; o conteúdo continua com 1440×810 pontos por dentro.
    private func dimensiona(por e: CGFloat) {
        let t = CGSize(width: CGFloat(Self.largura) / e, height: CGFloat(Self.altura) / e)
        moldura?.frame = CGRect(origin: .zero, size: t)
        conteudo?.transform = CGAffineTransform(scaleX: Self.escala / e, y: Self.escala / e)
        conteudo?.center = CGPoint(x: t.width / 2, y: t.height / 2)
    }

    private func desenha(em pb: CVPixelBuffer, por e: CGFloat, cor: CGColorSpace) -> CGContext? {
        guard let ctx = CGContext(data: CVPixelBufferGetBaseAddress(pb), width: Self.largura, height: Self.altura, bitsPerComponent: 8,
                                  bytesPerRow: CVPixelBufferGetBytesPerRow(pb), space: cor,
                                  bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue) else { return nil }
        guard let moldura else { return nil }
        ctx.translateBy(x: 0, y: CGFloat(Self.altura))
        ctx.scaleBy(x: e, y: -e)
        UIGraphicsPushContext(ctx)
        moldura.drawHierarchy(in: CGRect(x: 0, y: 0, width: CGFloat(Self.largura) / e, height: CGFloat(Self.altura) / e), afterScreenUpdates: false)
        UIGraphicsPopContext()
        return ctx
    }

    /// Mede neste aparelho o jeito antigo e o novo de fotografar a mesa. Roda uma vez, dura cerca de um segundo.
    private func compara() {
        guard !comparou, let janela, let pool else { return }
        comparou = true
        comparando = true
        let casos: [(String, CGFloat, CGColorSpace)] = [("antigo", 1, Self.corComum), ("antigo-p3", 1, Self.corTela),
                                                         ("novo", telaEscala, Self.corComum), ("novo-p3", telaEscala, Self.corTela)]
        Task { @MainActor in
            var partes: [String] = []
            for (nome, e, cor) in casos {
                self.dimensiona(por: e)
                try? await Task.sleep(for: .milliseconds(120))
                var tempos: [Double] = []
                for i in 0..<5 {
                    guard self.janela === janela else { self.comparando = false; return }
                    var pb: CVPixelBuffer?
                    CVPixelBufferPoolCreatePixelBuffer(nil, pool, &pb)
                    guard let pb else { continue }
                    CVPixelBufferLockBaseAddress(pb, [])
                    let t = CACurrentMediaTime()
                    let ctx = self.desenha(em: pb, por: e, cor: cor)
                    tempos.append((CACurrentMediaTime() - t) * 1000)
                    if i == 4, let ctx { Self.guardaFotoTeste(ctx, "30-captura-\(nome)") }
                    CVPixelBufferUnlockBaseAddress(pb, [])
                    try? await Task.sleep(for: .milliseconds(12))
                }
                let meio = tempos.sorted().dropFirst(tempos.count / 2).first ?? 0
                partes.append("\(nome)=\(Int(meio.rounded()))ms")
            }
            guard self.janela === janela else { self.comparando = false; return }
            self.dimensiona(por: self.telaEscala)
            self.comparacao = partes.joined(separator: " ")
            Codificador.anota("comparação: \(self.comparacao)")
            self.comparando = false
            self.repete = true
        }
    }

    private func paraCaptura() {
        relogio?.para(); relogio = nil
        codificador?.encerra(); codificador = nil
        pool = nil
        anterior = nil
        janela?.isHidden = true
        janela = nil
        conteudo = nil
        fps = 0
        if Mesa.shared.telaVirtual { Mesa.shared.desconecta() }
    }

    /// Clique, tecla, rolagem, arrasto ou hover: captura seguida por um instante.
    func mexeu() { movimentoAte = CACurrentMediaTime() + 0.9 }

    /// O cursor vai à parte, em texto: o navegador desenha na hora, sem esperar o próximo quadro de vídeo.
    func cursorMudou() {
        guard ativa else { return }
        let m = Self.estadoCursor()
        for c in clientes.values where c.ok { c.envia(texto: m) }
    }

    private static func estadoCursor() -> [String: Any] {
        let m = Mesa.shared
        let w = max(m.tamanho.width, 1), h = max(m.tamanho.height, 1)
        let forma: String
        switch m.formaCursor {
        case .seta: forma = "seta"
        case .texto: forma = "texto"
        case .redimensiona: forma = "redimensiona"
        }
        return ["t": "c", "x": Double(m.cursor.x / w), "y": Double(m.cursor.y / h), "f": forma, "p": m.pressionado]
    }

    private func quadro() {
        guard !comparando, janela != nil, let pool else { return }
        let inicio = CACurrentMediaTime()
        guard inicio >= liberaEm else { return }
        // parada: olha 5 vezes por segundo se algo mudou sozinho (vídeo, página carregando, relógio)
        guard inicio < movimentoAte || repete || retoques > 0 || inicio - ultimaCaptura >= 0.2 else { return }
        ultimaCaptura = inicio
        let querH264 = clientes.values.contains { $0.ok && !$0.jpeg }
        let querJPEG = clientes.values.contains { $0.ok && $0.jpeg }
        guard querH264 || querJPEG else { return }
        var pb: CVPixelBuffer?
        CVPixelBufferPoolCreatePixelBuffer(nil, pool, &pb)
        guard let pb else { return }
        let tempo = Self.agoraMs()
        CVPixelBufferLockBaseAddress(pb, [])
        guard let ctx = desenha(em: pb, por: telaEscala, cor: Self.corComum) else {
            CVPixelBufferUnlockBaseAddress(pb, [])
            return
        }
        let imagem = (querJPEG && !fazendoJPEG) ? ctx.makeImage() : nil
        if ProcessInfo.processInfo.environment["DESK_TESTE"] != nil, contador == 25 {
            Self.guardaFotoTeste(ctx, "18-quadro-transmitido")
        }
        CVPixelBufferUnlockBaseAddress(pb, [])
        contador += 1
        let mudou = anterior.map { !Self.iguais($0, pb) } ?? true
        anterior = pb
        let gasto = CACurrentMediaTime() - inicio
        liberaEm = CACurrentMediaTime() + min(gasto * 0.3, 0.008)
        somaCaptura += gasto
        somaSeg += gasto
        if contador % 30 == 0 {
            Codificador.anota("captura: \(Int(somaCaptura / 30 * 1000)) ms por quadro, \(fps) fps")
            somaCaptura = 0
        }

        defer { fechaSegundo() }
        if mudou {
            movimentoAte = max(movimentoAte, CACurrentMediaTime() + 0.25)
            retoques = 3
        } else if repete {
            repete = false
        } else if retoques > 0 {
            retoques -= 1
        } else {
            return // nada mudou e a imagem final já foi: não gasta rede nem bateria
        }
        repete = false
        quadrosSeg += 1

        if querH264 { codificador?.codifica(pb, tempo: tempo) }
        if let imagem {
            fazendoJPEG = true
            filaJPEG.async {
                let d = UIImage(cgImage: imagem).jpegData(compressionQuality: 0.75)
                Task { @MainActor in
                    let t = Transmissao.shared
                    t.fazendoJPEG = false
                    if let d { t.saida(4, tempo, d) }
                }
            }
        }
    }

    /// Uma vez por segundo: FPS e tempo de captura (o navegador mostra no painel da tecla I).
    private func fechaSegundo() {
        capturasSeg += 1
        let agora = CACurrentMediaTime()
        guard agora - inicioSeg >= 1 else { return }
        let novo = Int((Double(quadrosSeg) / (agora - inicioSeg)).rounded())
        if novo != fps { fps = novo }
        let ms = somaSeg / Double(max(capturasSeg, 1)) * 1000
        for c in clientes.values where c.ok { c.envia(texto: ["t": "m", "cap": (ms * 10).rounded() / 10, "fps": novo, "taxa": taxa, "teste": comparacao]) }
        quadrosSeg = 0
        capturasSeg = 0
        somaSeg = 0
        inicioSeg = agora
        // rede folgada há 5 s: devolve a qualidade aos poucos
        if taxa < Codificador.taxaMaxima, agora - mexeuTaxa > 5 {
            taxa = min(Codificador.taxaMaxima, taxa * 5 / 4)
            mexeuTaxa = agora
            codificador?.mudaTaxa(taxa)
        }
    }

    /// Compara uma linha a cada quatro com o quadro anterior: decide se vale a pena mandar.
    private static func iguais(_ a: CVPixelBuffer, _ b: CVPixelBuffer) -> Bool {
        CVPixelBufferLockBaseAddress(a, .readOnly)
        CVPixelBufferLockBaseAddress(b, .readOnly)
        defer {
            CVPixelBufferUnlockBaseAddress(a, .readOnly)
            CVPixelBufferUnlockBaseAddress(b, .readOnly)
        }
        guard let pa = CVPixelBufferGetBaseAddress(a), let pb = CVPixelBufferGetBaseAddress(b) else { return false }
        let la = CVPixelBufferGetBytesPerRow(a), lb = CVPixelBufferGetBytesPerRow(b)
        for y in stride(from: 0, to: altura, by: 4) where memcmp(pa + y * la, pb + y * lb, largura * 4) != 0 { return false }
        return true
    }

    private func saida(_ tipo: UInt8, _ tempo: Double, _ dados: Data) {
        let p = Self.pacote(tipo, tempo, dados)
        for c in clientes.values where c.ok {
            if tipo == 4 {
                if c.jpeg && c.pendentes < 3 { c.envia(pacote: p) }
                continue
            }
            guard !c.jpeg else { continue }
            if tipo == 1 { c.envia(pacote: p); continue }
            if c.precisaChave && tipo != 2 { continue }
            // rede lenta: larga quadros até o próximo quadro-chave em vez de acumular atraso
            if c.pendentes > 8 && tipo == 3 {
                c.precisaChave = true
                repete = true
                codificador?.pedeChave()
                let agora = CACurrentMediaTime()
                if agora - mexeuTaxa > 1 {
                    mexeuTaxa = agora
                    taxa = max(Codificador.taxaMinima, taxa * 7 / 10)
                    codificador?.mudaTaxa(taxa)
                }
                continue
            }
            if tipo == 2 { c.precisaChave = false }
            c.envia(pacote: p)
        }
    }

    // MARK: ajudantes

    static func agoraMs() -> Double { CACurrentMediaTime() * 1000 }

    static func pacote(_ tipo: UInt8, _ tempo: Double, _ dados: Data) -> Data {
        var d = Data(capacity: 9 + dados.count)
        d.append(tipo)
        var t = tempo.bitPattern.bigEndian
        withUnsafeBytes(of: &t) { d.append(contentsOf: $0) }
        d.append(dados)
        return d
    }

    /// IPv4 do Wi‑Fi (en0).
    static func ipWiFi() -> String? {
        var lista: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&lista) == 0, let primeiro = lista else { return nil }
        defer { freeifaddrs(lista) }
        var achado: String?
        for p in sequence(first: primeiro, next: { $0.pointee.ifa_next }) {
            let i = p.pointee
            guard let a = i.ifa_addr, a.pointee.sa_family == UInt8(AF_INET) else { continue }
            let nome = String(cString: i.ifa_name)
            guard nome == "en0" || (achado == nil && nome.hasPrefix("en")) else { continue }
            var host = [CChar](repeating: 0, count: Int(NI_MAXHOST))
            if getnameinfo(a, socklen_t(a.pointee.sa_len), &host, socklen_t(host.count), nil, 0, NI_NUMERICHOST) == 0 {
                achado = String(cString: host)
                if nome == "en0" { break }
            }
        }
        return achado
    }

    static func qr(_ texto: String) -> UIImage? {
        guard let f = CIFilter(name: "CIQRCodeGenerator") else { return nil }
        f.setValue(Data(texto.utf8), forKey: "inputMessage")
        f.setValue("M", forKey: "inputCorrectionLevel")
        guard let img = f.outputImage?.transformed(by: CGAffineTransform(scaleX: 12, y: 12)),
              let cg = CIContext().createCGImage(img, from: img.extent) else { return nil }
        return UIImage(cgImage: cg)
    }

    private static func guardaFotoTeste(_ ctx: CGContext, _ nome: String) {
        guard ProcessInfo.processInfo.environment["DESK_TESTE"] != nil, let img = ctx.makeImage(), let d = UIImage(cgImage: img).pngData() else { return }
        let pasta = URL(fileURLWithPath: "/tmp/deskos-fotos")
        try? FileManager.default.createDirectory(at: pasta, withIntermediateDirectories: true)
        try? d.write(to: pasta.appendingPathComponent(nome + ".png"))
    }
}

/// Um navegador conectado.
@MainActor
final class Cliente {
    let conexao: NWConnection
    var ok = false
    var jpeg = false
    var precisaChave = true
    var tentativas = 0
    var pendentes = 0

    init(conexao: NWConnection) { self.conexao = conexao }

    func envia(texto obj: [String: Any]) {
        guard let d = try? JSONSerialization.data(withJSONObject: obj) else { return }
        manda(d, .text)
    }

    func envia(pacote d: Data) { manda(d, .binary) }

    private func manda(_ d: Data, _ op: NWProtocolWebSocket.Opcode) {
        let meta = NWProtocolWebSocket.Metadata(opcode: op)
        let contexto = NWConnection.ContentContext(identifier: "deskos", metadata: [meta])
        pendentes += 1
        conexao.send(content: d, contentContext: contexto, isComplete: true, completion: .contentProcessed { [weak self] _ in
            MainActor.assumeIsolated { self?.pendentes -= 1 }
        })
    }
}

/// Bate até 60 vezes por segundo.
final class BatidaQuadros: NSObject {
    private var link: CADisplayLink?
    private let acao: @MainActor () -> Void

    init(_ acao: @escaping @MainActor () -> Void) { self.acao = acao }

    func comeca() {
        let l = CADisplayLink(target: self, selector: #selector(BatidaQuadros.bate))
        l.preferredFrameRateRange = CAFrameRateRange(minimum: 30, maximum: 60, preferred: 60)
        l.add(to: .main, forMode: .common)
        link = l
    }

    func para() { link?.invalidate(); link = nil }

    @objc private func bate() { MainActor.assumeIsolated { acao() } }
}

/// H.264 em tempo real pelo VideoToolbox. Entrega avcC (tipo 1) quando muda e os quadros em AVCC.
final class Codificador: @unchecked Sendable {
    static let taxaMaxima = 16_000_000, taxaMinima = 4_000_000
    private var sessao: VTCompressionSession?
    private let saida: (UInt8, Double, Data) -> Void
    private let trava = NSLock()
    private var _config: Data?
    private var _chave = true

    var config: Data? { trava.lock(); defer { trava.unlock() }; return _config }

    init(largura: Int, altura: Int, saida: @escaping (UInt8, Double, Data) -> Void) {
        self.saida = saida
        let especificacao: [String: Any] = [kVTVideoEncoderSpecification_EnableLowLatencyRateControl as String: true]
        var s: VTCompressionSession?
        var st = VTCompressionSessionCreate(allocator: nil, width: Int32(largura), height: Int32(altura), codecType: kCMVideoCodecType_H264,
                                   encoderSpecification: especificacao as CFDictionary, imageBufferAttributes: nil,
                                   compressedDataAllocator: nil, outputCallback: nil, refcon: nil, compressionSessionOut: &s)
        if s == nil {
            // o modo de baixa latência pede o codificador de hardware; sem ele, usa o comum
            st = VTCompressionSessionCreate(allocator: nil, width: Int32(largura), height: Int32(altura), codecType: kCMVideoCodecType_H264,
                                       encoderSpecification: nil, imageBufferAttributes: nil,
                                       compressedDataAllocator: nil, outputCallback: nil, refcon: nil, compressionSessionOut: &s)
        }
        Self.anota("criar: \(st) sessão=\(s != nil)")
        guard let s else { return }
        VTSessionSetProperty(s, key: kVTCompressionPropertyKey_RealTime, value: kCFBooleanTrue)
        VTSessionSetProperty(s, key: kVTCompressionPropertyKey_ProfileLevel, value: kVTProfileLevel_H264_High_AutoLevel)
        VTSessionSetProperty(s, key: kVTCompressionPropertyKey_AllowFrameReordering, value: kCFBooleanFalse)
        VTSessionSetProperty(s, key: kVTCompressionPropertyKey_MaxKeyFrameInterval, value: 3600 as CFNumber)
        VTSessionSetProperty(s, key: kVTCompressionPropertyKey_ExpectedFrameRate, value: 60 as CFNumber)
        VTSessionSetProperty(s, key: kVTCompressionPropertyKey_AverageBitRate, value: Self.taxaMaxima as CFNumber)
        // teto de compressão: texto nunca vira borrão (só o modo de baixa latência aceita; os outros ignoram)
        VTSessionSetProperty(s, key: kVTCompressionPropertyKey_MaxAllowedFrameQP, value: 32 as CFNumber)
        VTCompressionSessionPrepareToEncodeFrames(s)
        sessao = s
    }

    func mudaTaxa(_ bits: Int) {
        guard let sessao else { return }
        VTSessionSetProperty(sessao, key: kVTCompressionPropertyKey_AverageBitRate, value: bits as CFNumber)
    }

    func pedeChave() { trava.lock(); _chave = true; trava.unlock() }

    /// Só nos testes: deixa o estado do codificador ao lado das fotos.
    static func anota(_ texto: String) {
        guard ProcessInfo.processInfo.environment["DESK_TESTE"] != nil else { return }
        let url = URL(fileURLWithPath: "/tmp/deskos-fotos/codificador.txt")
        let linha = Data((texto + "\n").utf8)
        if let h = try? FileHandle(forWritingTo: url) { h.seekToEndOfFile(); h.write(linha); try? h.close() }
        else { try? linha.write(to: url) }
    }

    func codifica(_ pb: CVPixelBuffer, tempo: Double) {
        guard let sessao else { return }
        trava.lock(); let chave = _chave; _chave = false; trava.unlock()
        let pts = CMTime(value: CMTimeValue(tempo * 1000), timescale: 1_000_000)
        let props: CFDictionary? = chave ? [kVTEncodeFrameOptionKey_ForceKeyFrame as String: true] as CFDictionary : nil
        VTCompressionSessionEncodeFrame(sessao, imageBuffer: pb, presentationTimeStamp: pts, duration: .invalid,
                                        frameProperties: props, infoFlagsOut: nil) { [weak self] status, _, amostra in
            if status != noErr { Self.anota("codificar: \(status)") }
            guard status == noErr, let amostra, let self else { return }
            self.entrega(amostra, tempo: tempo)
        }
    }

    private func entrega(_ amostra: CMSampleBuffer, tempo: Double) {
        var chave = true
        if let anexos = CMSampleBufferGetSampleAttachmentsArray(amostra, createIfNecessary: false) as? [[String: Any]],
           let primeiro = anexos.first, primeiro[kCMSampleAttachmentKey_NotSync as String] as? Bool == true {
            chave = false
        }
        if chave, let formato = CMSampleBufferGetFormatDescription(amostra), let avcc = Self.avcC(formato) {
            trava.lock()
            let mudou = avcc != _config
            _config = avcc
            trava.unlock()
            if mudou { saida(1, tempo, avcc) }
        }
        guard let bloco = CMSampleBufferGetDataBuffer(amostra) else { return }
        var tamanho = 0
        var ponteiro: UnsafeMutablePointer<CChar>?
        guard CMBlockBufferGetDataPointer(bloco, atOffset: 0, lengthAtOffsetOut: nil, totalLengthOut: &tamanho, dataPointerOut: &ponteiro) == noErr,
              let ponteiro else { return }
        saida(chave ? 2 : 3, tempo, Data(bytes: ponteiro, count: tamanho))
    }

    /// Monta o registro avcC a partir do SPS e do PPS.
    private static func avcC(_ f: CMFormatDescription) -> Data? {
        var conjuntos: [Data] = []
        var total = 0
        CMVideoFormatDescriptionGetH264ParameterSetAtIndex(f, parameterSetIndex: 0, parameterSetPointerOut: nil, parameterSetSizeOut: nil,
                                                           parameterSetCountOut: &total, nalUnitHeaderLengthOut: nil)
        for i in 0..<total {
            var p: UnsafePointer<UInt8>?
            var n = 0
            if CMVideoFormatDescriptionGetH264ParameterSetAtIndex(f, parameterSetIndex: i, parameterSetPointerOut: &p, parameterSetSizeOut: &n,
                                                                  parameterSetCountOut: nil, nalUnitHeaderLengthOut: nil) == noErr, let p {
                conjuntos.append(Data(bytes: p, count: n))
            }
        }
        guard conjuntos.count >= 2 else { return nil }
        let sps = conjuntos[0], pps = conjuntos[1]
        guard sps.count >= 4 else { return nil }
        var d = Data([1, sps[1], sps[2], sps[3], 0xFF, 0xE1])
        d.append(contentsOf: [UInt8(sps.count >> 8), UInt8(sps.count & 0xFF)])
        d.append(sps)
        d.append(1)
        d.append(contentsOf: [UInt8(pps.count >> 8), UInt8(pps.count & 0xFF)])
        d.append(pps)
        return d
    }

    func encerra() {
        if let sessao {
            VTCompressionSessionCompleteFrames(sessao, untilPresentationTimeStamp: .invalid)
            VTCompressionSessionInvalidate(sessao)
        }
        sessao = nil
    }
}
