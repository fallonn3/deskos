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
/// 11, 12 e 13 são o mesmo para o segundo vídeo, menor, usado só enquanto a imagem se mexe.
@MainActor
@Observable
final class Transmissao {
    static let shared = Transmissao()
    static let portaHTTP: UInt16 = 8080
    /// Pixels do vídeo: 1080p, para um monitor Full HD mostrar ponto a ponto.
    static let largura = 1920, altura = 1080
    /// Pontos da mesa: menos ampliada que em 720p, com mais espaço para as janelas.
    static let pontos = CGSize(width: 1440, height: 810)
    /// Vídeo menor, para a imagem em movimento num iPhone que não captura 1080p a tempo.
    static let larguraRapida = 1440, alturaRapida = 810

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
    /// A mesa inteira, com 1440×810 pontos, encolhida para caber na moldura.
    @ObservationIgnored private weak var conteudo: UIView?
    /// O pedaço da janela que é fotografado, com 1920/3 × 1080/3 pontos.
    @ObservationIgnored private weak var moldura: UIView?
    @ObservationIgnored private var relogio: BatidaQuadros?
    /// 0 = 1080p, 1 = menor. Cada um tem a própria sequência de quadros, então trocar não custa um quadro-chave.
    @ObservationIgnored private var codificadores: [Codificador] = []
    @ObservationIgnored private var pools: [CVPixelBufferPool] = []
    @ObservationIgnored private let carteiro = Carteiro()
    /// A rede tem fila própria: um quadro pronto sai na hora, sem esperar a captura seguinte liberar a linha principal.
    @ObservationIgnored private let filaRede = DispatchQueue(label: "deskos.rede", qos: .userInteractive)
    @ObservationIgnored private var rapido = false
    @ObservationIgnored private var posTroca = false
    @ObservationIgnored private var mudancasSeguidas = 0
    @ObservationIgnored private var ultimaMudanca: CFTimeInterval = 0
    @ObservationIgnored private var emMovimentoAte: CFTimeInterval = 0
    /// Tempo médio de uma captura em 1080p, em segundos.
    @ObservationIgnored private var mediaCheia: Double = 0
    @ObservationIgnored private var direto = false
    @ObservationIgnored private var agendado = false
    @ObservationIgnored private var ultimoCursorMandado = ""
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
        carteiro.lista([])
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
                DispatchQueue.main.async { MainActor.assumeIsolated { Transmissao.shared.saiu(id) } }
            default: break
            }
        }
        c.start(queue: filaRede)
        cliente.envia(texto: ["t": "info", "w": Self.largura, "h": Self.altura])
        Self.recebe(cliente)
    }

    /// Roda na fila da rede. Só o que mexe na mesa vai para a linha principal, na ordem em que chegou.
    nonisolated private static func recebe(_ cliente: Cliente) {
        cliente.conexao.receiveMessage { dados, contexto, _, erro in
            guard erro == nil else { cliente.conexao.cancel(); return }
            let meta = contexto?.protocolMetadata(definition: NWProtocolWebSocket.definition) as? NWProtocolWebSocket.Metadata
            if meta?.opcode == .close { cliente.conexao.cancel(); return }
            if meta?.opcode == .text, let dados,
               let m = try? JSONSerialization.jsonObject(with: dados) as? [String: Any] {
                switch m["t"] as? String {
                case "k": break
                case "p": cliente.envia(texto: ["t": "p", "a": m["a"] ?? 0, "s": agoraMs()])
                case "mv", "wh":
                    // se a linha principal estiver ocupada, junta tudo num movimento só
                    if cliente.junta(m) {
                        DispatchQueue.main.async {
                            MainActor.assumeIsolated {
                                for junto in cliente.pegaJuntos() { Transmissao.shared.mensagem(junto, de: cliente) }
                            }
                        }
                    }
                default:
                    DispatchQueue.main.async { MainActor.assumeIsolated { Transmissao.shared.mensagem(m, de: cliente) } }
                }
            }
            recebe(cliente)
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
            c.duplo = (m["duplo"] as? Bool) ?? false
            c.nitido = (m["nitido"] as? Bool) ?? false
            errosCodigo = 0
            c.envia(texto: ["t": "ok", "controle": true])
            c.envia(texto: Self.estadoCursor())
            mexeu()
            repete = true
            carteiro.precisaChave(c)
            for k in codificadores { k.pedeChave() }
            atualizaConectados()
            if m["medir"] as? Bool == true { compara() }
        case "nitido":
            c.nitido = (m["v"] as? Bool) ?? false
        case "chave":
            let qual = (m["s"] as? Int) == 1 ? 1 : 0
            carteiro.precisaChave(c, qual)
            repete = true
            if codificadores.indices.contains(qual) { codificadores[qual].pedeChave() }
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
        carteiro.lista(clientes.values.filter(\.ok))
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
        base.traitOverrides.displayScale = CGFloat(Self.largura) / Self.pontos.width
        telaEscala = max(1, cena.screen.scale)
        base.addChild(raiz)
        let m = UIView()
        m.backgroundColor = .black
        // O SwiftUI só desenha o que cabe na vista de fora, sem contar a redução: numa moldura de 640×360 o papel
        // de parede e as listas saíam cortados. O palco tem o tamanho inteiro da mesa e é ele que encolhe.
        let palco = UIView(frame: CGRect(origin: .zero, size: Self.pontos))
        palco.addSubview(raiz.view)
        m.addSubview(palco)
        base.view.addSubview(m)
        moldura = m
        raiz.view.autoresizingMask = []
        raiz.view.frame = CGRect(origin: .zero, size: Self.pontos)
        raiz.didMove(toParent: base)
        j.rootViewController = base
        conteudo = palco
        j.frame = CGRect(x: 0, y: 0, width: Self.largura, height: Self.altura)
        rapido = false
        dimensiona()
        j.isHidden = false
        janela = j
        // a janela principal (o trackpad) fica por cima
        cena.windows.first { $0 !== j && $0.windowLevel == .normal }?.makeKeyAndVisible()

        for (i, (w, h)) in [(Self.largura, Self.altura), (Self.larguraRapida, Self.alturaRapida)].enumerated() {
            let atributos: [String: Any] = [
                kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
                kCVPixelBufferWidthKey as String: w,
                kCVPixelBufferHeightKey as String: h,
                kCVPixelBufferCGBitmapContextCompatibilityKey as String: true,
                kCVPixelBufferIOSurfacePropertiesKey as String: [:] as [String: Any],
            ]
            var novo: CVPixelBufferPool?
            CVPixelBufferPoolCreate(nil, nil, atributos as CFDictionary, &novo)
            guard let novo else { continue }
            pools.append(novo)
            let carteiro = carteiro
            codificadores.append(Codificador(largura: w, altura: h) { tipo, tempo, dados in
                carteiro.entrega(tipo, tempo, dados, fluxo: i)
            })
        }
        let r = BatidaQuadros { Transmissao.shared.quadro() }
        r.comeca()
        relogio = r
    }

    private var tamanhoAtual: (w: Int, h: Int) { rapido ? (Self.larguraRapida, Self.alturaRapida) : (Self.largura, Self.altura) }

    /// Moldura com um pixel de vídeo por pixel de tela; o conteúdo continua com 1440×810 pontos por dentro.
    private func dimensiona() {
        let p = tamanhoAtual
        let t = CGSize(width: CGFloat(p.w) / telaEscala, height: CGFloat(p.h) / telaEscala)
        let k = t.width / Self.pontos.width
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        moldura?.frame = CGRect(origin: .zero, size: t)
        conteudo?.transform = CGAffineTransform(scaleX: k, y: k)
        conteudo?.center = CGPoint(x: t.width / 2, y: t.height / 2)
        CATransaction.commit()
    }

    private func novoBuffer() -> CVPixelBuffer? {
        let i = rapido ? 1 : 0
        guard pools.indices.contains(i) else { return nil }
        var pb: CVPixelBuffer?
        CVPixelBufferPoolCreatePixelBuffer(nil, pools[i], &pb)
        if let pb {
            CVBufferSetAttachment(pb, kCVImageBufferColorPrimariesKey, kCVImageBufferColorPrimaries_P3_D65, .shouldPropagate)
            CVBufferSetAttachment(pb, kCVImageBufferTransferFunctionKey, kCVImageBufferTransferFunction_sRGB, .shouldPropagate)
            CVBufferSetAttachment(pb, kCVImageBufferYCbCrMatrixKey, kCVImageBufferYCbCrMatrix_ITU_R_709_2, .shouldPropagate)
        }
        return pb
    }

    private func desenha(em pb: CVPixelBuffer, cor: CGColorSpace, direto: Bool) -> CGContext? {
        let p = tamanhoAtual, e = telaEscala
        guard let moldura, let ctx = CGContext(data: CVPixelBufferGetBaseAddress(pb), width: p.w, height: p.h, bitsPerComponent: 8,
                                  bytesPerRow: CVPixelBufferGetBytesPerRow(pb), space: cor,
                                  bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue) else { return nil }
        if direto {
            // cópia ponto a ponto: nada para suavizar nem misturar
            ctx.interpolationQuality = .none
            ctx.setBlendMode(.copy)
        }
        ctx.translateBy(x: 0, y: CGFloat(p.h))
        ctx.scaleBy(x: e, y: -e)
        UIGraphicsPushContext(ctx)
        moldura.drawHierarchy(in: CGRect(x: 0, y: 0, width: CGFloat(p.w) / e, height: CGFloat(p.h) / e), afterScreenUpdates: false)
        UIGraphicsPopContext()
        return ctx
    }

    /// Mede neste aparelho os jeitos de fotografar a mesa e fica com o mais rápido. Roda uma vez, dura meio segundo.
    private func compara() {
        guard !comparou, let janela else { return }
        comparou = true
        comparando = true
        let casos: [(nome: String, rapido: Bool, cor: CGColorSpace, direto: Bool)] = [
            ("srgb", false, Self.corComum, false), ("p3", false, Self.corTela, false),
            ("direto", false, Self.corTela, true), ("rapido", true, Self.corTela, true)]
        Task { @MainActor in
            var medidos: [String: Double] = [:]
            for caso in casos {
                self.rapido = caso.rapido
                self.dimensiona()
                try? await Task.sleep(for: .milliseconds(40))
                var tempos: [Double] = []
                for i in 0..<4 {
                    guard self.janela === janela else { self.comparando = false; return }
                    guard let pb = self.novoBuffer() else { continue }
                    CVPixelBufferLockBaseAddress(pb, [])
                    let t = CACurrentMediaTime()
                    let ctx = self.desenha(em: pb, cor: caso.cor, direto: caso.direto)
                    tempos.append((CACurrentMediaTime() - t) * 1000)
                    if i == 3, let ctx { Self.guardaFotoTeste(ctx, "30-captura-\(caso.nome)") }
                    CVPixelBufferUnlockBaseAddress(pb, [])
                    try? await Task.sleep(for: .milliseconds(6))
                }
                medidos[caso.nome] = tempos.sorted().dropFirst(tempos.count / 2).first ?? 0
            }
            if ProcessInfo.processInfo.environment["DESK_TESTE"] != nil, let moldura = self.moldura, let conteudo = self.conteudo {
                self.rapido = false
                moldura.frame = CGRect(origin: .zero, size: Self.pontos)
                conteudo.transform = .identity
                conteudo.center = CGPoint(x: Self.pontos.width / 2, y: Self.pontos.height / 2)
                try? await Task.sleep(for: .milliseconds(80))
                if let pb = self.novoBuffer() {
                    CVPixelBufferLockBaseAddress(pb, [])
                    let t = CACurrentMediaTime()
                    let ctx = self.desenha(em: pb, cor: Self.corTela, direto: false)
                    Codificador.anota("comparação plano B: \(Int((CACurrentMediaTime() - t) * 1000))ms")
                    if let ctx { Self.guardaFotoTeste(ctx, "30-captura-planoB") }
                    CVPixelBufferUnlockBaseAddress(pb, [])
                }
            }
            guard self.janela === janela else { self.comparando = false; return }
            self.direto = (medidos["direto"] ?? 999) < (medidos["p3"] ?? 0)
            self.mediaCheia = min(medidos["direto"] ?? 0, medidos["p3"] ?? 0) / 1000
            self.rapido = false
            self.dimensiona()
            self.anterior = nil
            self.comparacao = casos.map { "\($0.nome)=\(Int((medidos[$0.nome] ?? 0).rounded()))ms" }.joined(separator: " ")
            Codificador.anota("comparação: \(self.comparacao)")
            self.comparando = false
            self.repete = true
        }
    }

    private func paraCaptura() {
        relogio?.para(); relogio = nil
        for c in codificadores { c.encerra() }
        codificadores = []
        pools = []
        rapido = false
        posTroca = false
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
        let forma = "\(m["f"] ?? "")\(m["p"] ?? "")"
        // quem está com o mouse na mão já desenha o cursor no lugar: só avisa se ele mudar de forma
        if CACurrentMediaTime() - ultimoPC < 0.4 && forma == ultimoCursorMandado { return }
        ultimoCursorMandado = forma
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
        guard !comparando, janela != nil else { return }
        let inicio = CACurrentMediaTime()
        guard inicio >= liberaEm else { return }
        // parada: olha 5 vezes por segundo se algo mudou sozinho (vídeo, página carregando, relógio)
        guard inicio < movimentoAte || repete || retoques > 0 || rapido || inicio - ultimaCaptura >= 0.2 else { return }
        let ativos = clientes.values.filter(\.ok)
        let querH264 = ativos.contains { !$0.jpeg }
        let querJPEG = ativos.contains { $0.jpeg }
        guard querH264 || querJPEG else { return }

        // Imagem se mexendo num iPhone que não dá conta de 1080p a 60: captura menor. Parou, volta a 1080p.
        // Letra digitada, clique e cursor piscando não contam como movimento e nunca perdem nitidez.
        let podeRapido = mediaCheia > 0.015 && ativos.allSatisfy { $0.duplo && !$0.nitido }
        let querRapido = podeRapido && inicio < emMovimentoAte
        if querRapido != rapido {
            rapido = querRapido
            dimensiona()
            anterior = nil
            posTroca = true
            mudancasSeguidas = 0
            movimentoAte = max(movimentoAte, inicio + 0.3)
            liberaEm = inicio + 0.012 // tempo de o sistema aplicar o tamanho novo
            return
        }

        ultimaCaptura = inicio
        guard let pb = novoBuffer() else { return }
        let tempo = Self.agoraMs()
        CVPixelBufferLockBaseAddress(pb, [])
        guard let ctx = desenha(em: pb, cor: Self.corTela, direto: direto) else {
            CVPixelBufferUnlockBaseAddress(pb, [])
            return
        }
        let imagem = (querJPEG && !fazendoJPEG) ? ctx.makeImage() : nil
        if ProcessInfo.processInfo.environment["DESK_TESTE"] != nil, contador == 25 {
            Self.guardaFotoTeste(ctx, "18-quadro-transmitido")
        }
        CVPixelBufferUnlockBaseAddress(pb, [])
        contador += 1
        let gasto = CACurrentMediaTime() - inicio
        let mudou = anterior.map { !Self.iguais($0, pb) } ?? true
        anterior = pb
        if !rapido { mediaCheia = mediaCheia == 0 ? gasto : mediaCheia * 0.85 + gasto * 0.15 }
        somaCaptura += gasto
        somaSeg += gasto
        if contador % 30 == 0 {
            Codificador.anota("captura: \(Int(somaCaptura / 30 * 1000)) ms por quadro, \(fps) fps\(rapido ? ", rápido" : "")")
            somaCaptura = 0
        }

        let agora = CACurrentMediaTime()
        let folga = min(max(gasto * 0.12, 0.002), 0.005)
        liberaEm = agora + folga
        defer {
            fechaSegundo()
            // captura mais longa que um passo da tela: segue logo, sem esperar o passo seguinte inteiro
            if gasto > 0.0145, agora < movimentoAte, !agendado {
                agendado = true
                DispatchQueue.main.asyncAfter(deadline: .now() + folga) {
                    MainActor.assumeIsolated {
                        Transmissao.shared.agendado = false
                        Transmissao.shared.quadro()
                    }
                }
            }
        }

        if posTroca {
            posTroca = false
            if !rapido { retoques = 3 }
        } else if mudou {
            movimentoAte = max(movimentoAte, agora + 0.25)
            let intervalo = max(0.15, gasto * 2.5)
            mudancasSeguidas = agora - ultimaMudanca < intervalo ? mudancasSeguidas + 1 : 1
            ultimaMudanca = agora
            if rapido || mudancasSeguidas >= 3 { emMovimentoAte = agora + max(0.18, gasto * 2.5) }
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

        let fluxo = rapido ? 1 : 0
        if querH264, codificadores.indices.contains(fluxo) { codificadores[fluxo].codifica(pb, tempo: tempo) }
        if let imagem {
            fazendoJPEG = true
            let carteiro = carteiro
            filaJPEG.async {
                if let d = UIImage(cgImage: imagem).jpegData(compressionQuality: 0.75) { carteiro.entrega(4, tempo, d, fluxo: 0) }
                Task { @MainActor in Transmissao.shared.fazendoJPEG = false }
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
        for c in clientes.values where c.ok { c.envia(texto: ["t": "m", "cap": (ms * 10).rounded() / 10, "fps": novo, "taxa": taxa, "rapido": rapido, "teste": comparacao]) }
        quadrosSeg = 0
        capturasSeg = 0
        somaSeg = 0
        inicioSeg = agora
        // rede folgada há 5 s: devolve a qualidade aos poucos
        if taxa < Codificador.taxaMaxima, agora - mexeuTaxa > 5 {
            taxa = min(Codificador.taxaMaxima, taxa * 5 / 4)
            mexeuTaxa = agora
            for c in codificadores { c.mudaTaxa(taxa) }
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
        let w = CVPixelBufferGetWidth(a), h = CVPixelBufferGetHeight(a)
        guard w == CVPixelBufferGetWidth(b), h == CVPixelBufferGetHeight(b) else { return false }
        for y in stride(from: 0, to: h, by: 4) where memcmp(pa + y * la, pb + y * lb, w * 4) != 0 { return false }
        return true
    }

    /// Rede lenta: o carteiro largou quadros. Pede um quadro inteiro e baixa a qualidade um pouco.
    fileprivate func engasgou(_ fluxo: Int) {
        repete = true
        guard codificadores.indices.contains(fluxo) else { return }
        codificadores[fluxo].pedeChave()
        let agora = CACurrentMediaTime()
        guard agora - mexeuTaxa > 1 else { return }
        mexeuTaxa = agora
        taxa = max(Codificador.taxaMinima, taxa * 7 / 10)
        for c in codificadores { c.mudaTaxa(taxa) }
    }

    // MARK: ajudantes

    nonisolated static func agoraMs() -> Double { CACurrentMediaTime() * 1000 }

    nonisolated static func pacote(_ tipo: UInt8, _ tempo: Double, _ dados: Data) -> Data {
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

/// Um navegador (ou o DeskOS para PC) conectado. Usado pela linha principal e pela fila da rede.
final class Cliente: @unchecked Sendable {
    let conexao: NWConnection
    private let trava = NSLock()
    private var _ok = false, _jpeg = false, _duplo = false, _nitido = false
    private var _pendentes = 0
    private var ultimoMv: [String: Any]?
    private var rodaX = 0.0, rodaY = 0.0, temRoda = false, avisado = false
    /// Só a linha principal mexe.
    var tentativas = 0
    /// Só o carteiro mexe, com a trava dele.
    var precisa = [true, true]

    init(conexao: NWConnection) { self.conexao = conexao }

    var ok: Bool { get { trava.withLock { _ok } } set { trava.withLock { _ok = newValue } } }
    var jpeg: Bool { get { trava.withLock { _jpeg } } set { trava.withLock { _jpeg = newValue } } }
    /// Sabe receber os dois vídeos.
    var duplo: Bool { get { trava.withLock { _duplo } } set { trava.withLock { _duplo = newValue } } }
    /// Prefere 1080p sempre, mesmo com menos quadros.
    var nitido: Bool { get { trava.withLock { _nitido } } set { trava.withLock { _nitido = newValue } } }
    var pendentes: Int { trava.withLock { _pendentes } }

    /// Guarda o movimento ou a rolagem. Devolve true se é preciso avisar a linha principal.
    func junta(_ m: [String: Any]) -> Bool {
        trava.withLock {
            if m["t"] as? String == "wh" {
                guard let dx = m["dx"] as? Double, let dy = m["dy"] as? Double, dx.isFinite, dy.isFinite else { return false }
                rodaX += dx; rodaY += dy; temRoda = true
            } else {
                ultimoMv = m
            }
            defer { avisado = true }
            return !avisado
        }
    }

    func pegaJuntos() -> [[String: Any]] {
        trava.withLock {
            var r: [[String: Any]] = []
            if let m = ultimoMv { r.append(m) }
            if temRoda { r.append(["t": "wh", "dx": rodaX, "dy": rodaY]) }
            ultimoMv = nil
            rodaX = 0; rodaY = 0; temRoda = false; avisado = false
            return r
        }
    }

    func envia(texto obj: [String: Any]) {
        guard let d = try? JSONSerialization.data(withJSONObject: obj) else { return }
        manda(d, .text)
    }

    func envia(pacote d: Data) { manda(d, .binary) }

    private func manda(_ d: Data, _ op: NWProtocolWebSocket.Opcode) {
        let meta = NWProtocolWebSocket.Metadata(opcode: op)
        let contexto = NWConnection.ContentContext(identifier: "deskos", metadata: [meta])
        trava.withLock { _pendentes += 1 }
        conexao.send(content: d, contentContext: contexto, isComplete: true, completion: .contentProcessed { [weak self] _ in
            guard let self else { return }
            self.trava.withLock { self._pendentes -= 1 }
        })
    }
}

/// Leva cada quadro pronto direto do codificador para a rede, sem passar pela linha principal.
final class Carteiro: @unchecked Sendable {
    private let trava = NSLock()
    private var clientes: [Cliente] = []
    private var configs: [Data?] = [nil, nil]

    func lista(_ novos: [Cliente]) { trava.withLock { clientes = novos } }

    func precisaChave(_ c: Cliente, _ fluxo: Int? = nil) {
        trava.withLock {
            if let fluxo { c.precisa[fluxo] = true } else { c.precisa = [true, true] }
        }
    }

    func entrega(_ tipo: UInt8, _ tempo: Double, _ dados: Data, fluxo: Int) {
        var engasgou = false
        trava.lock()
        let base = UInt8(fluxo * 10)
        let p = Transmissao.pacote(base + tipo, tempo, dados)
        if tipo == 1 {
            configs[fluxo] = dados
            for c in clientes { c.precisa[fluxo] = true } // vai junto do próximo quadro-chave
        } else {
            for c in clientes {
                if tipo == 4 {
                    if c.jpeg && c.pendentes < 3 { c.envia(pacote: p) }
                    continue
                }
                if c.jpeg || (fluxo == 1 && !c.duplo) { continue }
                if tipo == 3 {
                    if c.precisa[fluxo] { continue }
                    // rede lenta: larga quadros até o próximo quadro-chave em vez de acumular atraso
                    if c.pendentes > 8 {
                        c.precisa[fluxo] = true
                        engasgou = true
                        continue
                    }
                } else if c.precisa[fluxo] {
                    if let config = configs[fluxo] { c.envia(pacote: Transmissao.pacote(base + 1, tempo, config)) }
                    c.precisa[fluxo] = false
                }
                c.envia(pacote: p)
            }
        }
        trava.unlock()
        if engasgou { DispatchQueue.main.async { MainActor.assumeIsolated { Transmissao.shared.engasgou(fluxo) } } }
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
        // as cores vão como a tela do iPhone usa (P3) e o computador converte: aqui essa conta atrasava cada quadro
        VTSessionSetProperty(s, key: kVTCompressionPropertyKey_ColorPrimaries, value: kCVImageBufferColorPrimaries_P3_D65)
        VTSessionSetProperty(s, key: kVTCompressionPropertyKey_TransferFunction, value: kCVImageBufferTransferFunction_sRGB)
        VTSessionSetProperty(s, key: kVTCompressionPropertyKey_YCbCrMatrix, value: kCVImageBufferYCbCrMatrix_ITU_R_709_2)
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
