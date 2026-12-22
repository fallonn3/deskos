import UIKit
import XCTest

/// Usa o app como uma pessoa e fotografa cada tela em /tmp/deskos-fotos.
final class TestesTela: XCTestCase {
    static let pasta = URL(fileURLWithPath: "/tmp/deskos-fotos")

    override func setUp() {
        continueAfterFailure = true
        try? FileManager.default.createDirectory(at: Self.pasta, withIntermediateDirectories: true)
    }

    func foto(_ nome: String) {
        try? XCUIScreen.main.screenshot().pngRepresentation.write(to: Self.pasta.appendingPathComponent(nome + ".png"))
    }

    func abre(_ env: [String: String] = [:], deitado: Bool = true) -> XCUIApplication {
        XCUIDevice.shared.orientation = deitado ? .landscapeLeft : .portrait
        let app = XCUIApplication()
        app.launchEnvironment = ["DESK_TESTE": "1"].merging(env) { $1 }
        app.launch()
        return app
    }

    func elemento(_ app: XCUIApplication, _ id: String) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: id).firstMatch
    }

    func toca(_ app: XCUIApplication, _ id: String, espera: Double = 8, _ linha: UInt = #line) {
        let e = elemento(app, id)
        guard e.waitForExistence(timeout: espera) else {
            foto("erro-linha-\(linha)")
            print("TELA não achei \(id)")
            return XCTFail("não achei \(id)", line: linha)
        }
        e.tap()
    }

    func test1BoasVindas() {
        let app = abre(["DESK_BOASVINDAS": "1"], deitado: false)
        sleep(2)
        foto("01-boas-vindas")
        toca(app, "Continuar")
        sleep(2)
        foto("02a-inicio")
        toca(app, "aba-Ajustes")
        sleep(1)
        foto("02b-inicio-ajustes")
        toca(app, "aba-Início")
        sleep(1)
        XCUIDevice.shared.orientation = .landscapeLeft
        toca(app, "entrar-mesa")
        sleep(3)
        foto("02-mesa-navegador")
    }

    func test2Apps() {
        let app = abre()
        sleep(3)
        toca(app, "dock-arquivos")
        sleep(2)
        foto("03-arquivos")
        toca(app, "dock-notas")
        sleep(2)
        foto("04-notas")
        toca(app, "nota-editor")
        sleep(2)
        for letra in ["o", "i"] {
            let k = app.keys[letra]
            if k.waitForExistence(timeout: 3) { k.tap() } else { print("TELA sem tecla \(letra)") }
        }
        sleep(1)
        foto("05-notas-digitando")
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.55, dy: 0.035)).tap()
        sleep(1)
        toca(app, "dock-calculadora")
        sleep(1)
        for t in ["calc-7", "calc-×", "calc-8", "calc-="] { toca(app, t) }
        sleep(1)
        let visor = elemento(app, "calc-visor")
        print("TELA visor: \(visor.label)")
        XCTAssertTrue(visor.label.contains("56"), "a conta não deu 56: \(visor.label)")
        foto("06-calculadora")
        toca(app, "dock-ajustes")
        sleep(2)
        foto("07-ajustes")
        toca(app, "ajuste-escuro")
        toca(app, "fundo-0")
        sleep(2)
        foto("08-ajustes-escuro")
        toca(app, "barra-logo")
        sleep(1)
        foto("09-menu")
        toca(app, "menu-Organizar janelas")
        sleep(2)
        foto("10-organizadas")
        toca(app, "barra-busca")
        sleep(2)
        foto("11-busca")
    }

    func test3Navegador() {
        let app = abre(["DESK_APARENCIA": "1"])
        sleep(3)
        toca(app, "favorito-Wikipédia")
        sleep(9)
        foto("12-wikipedia")
        toca(app, "dock-ajustes")
        sleep(2)
        let titulo = elemento(app, "titulo-ajustes")
        if titulo.waitForExistence(timeout: 4) {
            let alvo = app.coordinate(withNormalizedOffset: CGVector(dx: 0.35, dy: 0.62))
            titulo.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).press(forDuration: 0.15, thenDragTo: alvo)
            sleep(1)
            foto("13-janela-arrastada")
        }
        toca(app, "nova-aba")
        sleep(2)
        foto("14-nova-aba-teclado")
    }

    func test4Controle() {
        let app = abre(["DESK_TESTE": "controle"], deitado: false)
        sleep(3)
        foto("15-controle")
        toca(app, "Teclado")
        sleep(2)
        foto("16-controle-teclado")
    }

    /// Cada gesto do trackpad vira o que deve: toque é clique mesmo se o dedo escorregar, deslizar só move.
    func test8Trackpad() {
        let app = abre(["DESK_TESTE": "controle"], deitado: false)
        let pad = elemento(app, "trackpad-area")
        XCTAssertTrue(pad.waitForExistence(timeout: 8))
        func valor() -> String { (pad.value as? String) ?? "" }
        let meio = pad.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        meio.tap()
        XCTAssertEqual(valor(), "cliques=1 direitos=0 arrastos=0")
        sleep(1)
        meio.press(forDuration: 0.02, thenDragTo: meio.withOffset(CGVector(dx: 9, dy: 0)), withVelocity: 400, thenHoldForDuration: 0)
        print("TELA toque escorregado:", valor())
        sleep(1)
        let antes = valor()
        meio.press(forDuration: 0.05, thenDragTo: meio.withOffset(CGVector(dx: 90, dy: 60)))
        XCTAssertEqual(valor(), antes, "deslizar não pode clicar")
        sleep(1)
        pad.twoFingerTap()
        XCTAssertTrue(valor().contains("direitos=1"), valor())
        print("TELA trackpad:", valor())
    }

    func test5Vidro() {
        for (aparencia, nome) in [("1", "claro"), ("2", "escuro")] {
            let app = abre(["DESK_FUNDO": "4", "DESK_APARENCIA": aparencia, "DESK_ABRE": "arquivos,notas"])
            sleep(3)
            toca(app, "barra-logo")
            sleep(1)
            foto("17-vidro-\(nome)")
            app.terminate()
        }
    }

    /// AirPlay levando só o som: o cartão Monitor ensina o Espelhar Tela; Ajustes mostra o diagnóstico.
    func test7SoSom() {
        let app = abre(["DESK_SOM_AIRPLAY": "1", "DESK_INICIO": "1"], deitado: false)
        sleep(3)
        XCTAssertTrue(elemento(app, "aviso-so-som").waitForExistence(timeout: 5))
        foto("21-so-som")
        toca(app, "aba-Ajustes")
        sleep(1)
        let diag = elemento(app, "diagnostico")
        for _ in 0..<6 where !diag.isHittable { app.swipeUp() }
        sleep(1)
        foto("22-diagnostico")
        XCTAssertTrue(diag.exists)
    }

    // MARK: transmissão sem fio: o teste faz o papel do navegador

    func test6SemFio() {
        let app = abre(["DESK_TRANSMITE": "1", "DESK_CODIGO": "1234", "DESK_INICIO": "1"], deitado: false)
        sleep(4)
        foto("19-sem-fio-inicio")
        XCTAssertTrue(elemento(app, "codigo-transmissao").waitForExistence(timeout: 5))

        let pagina = roda {
            String(decoding: try await URLSession.shared.data(from: URL(string: "http://127.0.0.1:8080/")!).0, as: UTF8.self)
        }
        print("TELA página:", pagina.map { "\($0.count) bytes, receptor=\($0.contains("ViaMSE"))" } ?? "nada")
        XCTAssertTrue(pagina?.contains("ViaMSE") == true)

        let errado = roda {
            let t = URLSession.shared.webSocketTask(with: URL(string: "ws://127.0.0.1:8081")!)
            t.resume()
            try await t.send(.string(#"{"t":"ola","codigo":"9999","modo":"h264"}"#))
            var resposta = ""
            for _ in 0..<3 {
                if case .string(let s) = try await t.receive(), s.contains("erro") { resposta = s; break }
            }
            t.cancel(with: .goingAway, reason: nil)
            return resposta
        }
        print("TELA código errado:", errado ?? "nada")
        XCTAssertTrue(errado?.contains("erro") == true)

        let e = expectation(description: "h264")
        let caixa = Caixa<String>()
        Task.detached {
            caixa.valor = try? await Self.cliente(modo: "h264", segundos: 8)
            e.fulfill()
        }
        sleep(5)
        foto("20-sem-fio-controle")
        wait(for: [e], timeout: 40)
        print("TELA h264:", caixa.valor ?? "nada")
        XCTAssertTrue(caixa.valor?.contains("chave=") == true && caixa.valor?.contains("config=1") == true)

        let jpeg = roda(40) { try await Self.cliente(modo: "jpeg", segundos: 4) }
        print("TELA jpeg:", jpeg ?? "nada")
        let notas = (try? String(contentsOfFile: "/tmp/deskos-fotos/codificador.txt", encoding: .utf8)) ?? "sem notas"
        for l in notas.split(separator: "\n").prefix(14) { print("TELA codificador:", l) }
    }

    /// Loja no próprio iPhone: instalar põe o ícone na mesa e na Dock; abrir cria a janela.
    func test9Loja() {
        let app = abre(["DESK_APARENCIA": "1", "DESK_ABRE": "loja"])
        sleep(3)
        foto("23-loja")
        toca(app, "loja-whatsapp")
        sleep(2)
        XCTAssertTrue(elemento(app, "dock-web-whatsapp").waitForExistence(timeout: 5), "não entrou na Dock")
        XCTAssertTrue(elemento(app, "mesa-web-whatsapp").exists, "não entrou na mesa")
        foto("24-loja-instalado")
        toca(app, "dock-web-whatsapp")
        sleep(6)
        XCTAssertTrue(elemento(app, "titulo-web").exists, "a janela não abriu")
        foto("25-app-web")
    }

    /// O teste faz o papel do PC: clica na Loja pela Dock e instala um app digitando na busca.
    func testAComandoPC() {
        let app = abre(["DESK_TRANSMITE": "1", "DESK_CODIGO": "1234", "DESK_INICIO": "1", "DESK_APARENCIA": "1"], deitado: false)
        sleep(4)
        let feito = roda(60) { try await Self.comandaPeloPC() }
        XCTAssertTrue(feito == true, "a conexão caiu")
        let notas = (try? String(contentsOfFile: "/tmp/deskos-fotos/codificador.txt", encoding: .utf8)) ?? ""
        for l in notas.split(separator: "\n") where l.contains("compara") || l.contains("captura") { print("TELA", l) }
        // imagem inteira: nada de pedaço preto onde devia ter papel de parede ou janela
        for nome in ["30-captura-srgb.png", "30-captura-direto.png", "30-captura-rapido.png", "26-pc-loja.jpg", "28-pc-app-web.jpg"] {
            let preto = Self.fracaoPreta("/tmp/deskos-fotos/" + nome)
            print("TELA preto em \(nome): \(Int(preto * 100))%")
            XCTAssertLessThan(preto, 0.05, "\(nome) tem pedaço preto")
        }
        XCTAssertTrue(notas.contains("abriu janela loja"), "o clique do PC não chegou na Dock")
        XCTAssertTrue(notas.contains("instalou excalidraw"), "o teclado do PC não instalou")
        XCTAssertTrue(notas.contains("abriu janela web"), "o app instalado não abriu")
        _ = app
    }

    /// Mesa parada, sem site carregando: senão a imagem nunca para e o vídeo menor continua, com razão.
    func testBDoisVideos() {
        let app = abre(["DESK_TRANSMITE": "1", "DESK_CODIGO": "1234", "DESK_INICIO": "1", "DESK_APARENCIA": "1"], deitado: false)
        sleep(4)
        // arrastando uma janela: entra o vídeo menor; parou: volta o de 1080p
        let duplo = roda(70) { try await Self.arrastaComDoisVideos() } ?? [:]
        print("TELA dois vídeos: \(duplo.sorted { $0.key < $1.key }.map { "\($0.key)=\($0.value)" }.joined(separator: " "))")
        XCTAssertGreaterThan(duplo["menor", default: 0], 3, "o vídeo menor não entrou no arrasto")
        XCTAssertGreaterThan(duplo["menorChave", default: 0], 0, "o vídeo menor começou sem quadro-chave")
        XCTAssertGreaterThan(duplo["cheioDepois", default: 0], 0, "não voltou para 1080p quando parou")
        XCTAssertEqual(duplo["ultimoFluxo"], 0, "terminou no vídeo menor")
        _ = app
    }

    static func fracaoPreta(_ arquivo: String) -> Double {
        guard let img = UIImage(contentsOfFile: arquivo)?.cgImage else { return 1 }
        let w = 192, h = 108
        var px = [UInt8](repeating: 0, count: w * h * 4)
        let ok = px.withUnsafeMutableBytes { b -> Bool in
            guard let c = CGContext(data: b.baseAddress, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                                    space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return false }
            c.draw(img, in: CGRect(x: 0, y: 0, width: w, height: h))
            return true
        }
        guard ok else { return 1 }
        let pretos = stride(from: 0, to: px.count, by: 4).filter { px[$0] < 6 && px[$0 + 1] < 6 && px[$0 + 2] < 6 }.count
        return Double(pretos) / Double(w * h)
    }

    nonisolated static func comandaPeloPC() async throws -> Bool {
        let t = URLSession.shared.webSocketTask(with: URL(string: "ws://127.0.0.1:8081")!)
        t.maximumMessageSize = 8 << 20
        t.resume()
        // sem código, nada passa
        try await t.send(.string(#"{"t":"at","k":"k"}"#))
        try await t.send(.string(#"{"t":"ola","codigo":"1234","modo":"jpeg","medir":true}"#))
        let ultimo = Caixa<Data>()
        let leitor = Task { while let m = try? await t.receive() { if case .data(let d) = m, d.first == 4 { ultimo.valor = Data(d.dropFirst(9)) } } }
        defer { leitor.cancel(); t.cancel(with: .goingAway, reason: nil) }
        func manda(_ s: String, espera: Double = 0.25) async throws {
            try await t.send(.string(s))
            try await Task.sleep(for: .seconds(espera))
        }
        func guarda(_ nome: String) { try? ultimo.valor?.write(to: URL(fileURLWithPath: "/tmp/deskos-fotos/\(nome).jpg")) }
        try await Task.sleep(for: .seconds(9)) // a comparação de captura roda antes
        // quinto ícone da Dock, numa mesa de 1440×810
        try await manda(#"{"t":"mv","x":0.5646,"y":0.90}"#)
        try await manda(#"{"t":"mv","x":0.5646,"y":0.95}"#)
        try await manda(#"{"t":"dn","x":0.5646,"y":0.95}"#, espera: 0.1)
        try await manda(#"{"t":"up","x":0.5646,"y":0.95}"#, espera: 2)
        guarda("26-pc-loja")
        for passo in 0..<2 {
            try await manda(#"{"t":"at","k":"k"}"#, espera: 0.6)
            for letra in "excali" { try await manda("{\"t\":\"tx\",\"s\":\"\(letra)\"}", espera: 0.05) }
            try await Task.sleep(for: .seconds(1))
            if passo == 0 { guarda("27-pc-busca") }
            try await manda(#"{"t":"kb","k":"Enter"}"#, espera: passo == 0 ? 1.5 : 8)
        }
        guarda("28-pc-app-web")
        return true
    }

    nonisolated static func arrastaComDoisVideos() async throws -> [String: Int] {
        let t = URLSession.shared.webSocketTask(with: URL(string: "ws://127.0.0.1:8081")!)
        t.maximumMessageSize = 8 << 20
        t.resume()
        try await t.send(.string(#"{"t":"ola","codigo":"1234","modo":"webcodecs","duplo":true}"#))
        let pacotes = Caixa<[Data]>()
        pacotes.valor = []
        let leitor = Task { while let m = try? await t.receive() { if case .data(let d) = m { pacotes.valor?.append(d) } } }
        defer { leitor.cancel(); t.cancel(with: .goingAway, reason: nil) }
        // Macs de teste lentos levam segundos para o primeiro quadro: espera o fato, não um tempo fixo
        func espera(_ limite: Int, _ pronto: ([Data]) -> Bool) async throws {
            for _ in 0..<(limite * 5) {
                if pronto(pacotes.valor ?? []) { return }
                try await Task.sleep(for: .milliseconds(200))
            }
        }
        try await espera(20) { $0.contains { $0.first == 2 } }
        try await Task.sleep(for: .seconds(2))
        try await t.send(.string(#"{"t":"dn","x":0.22,"y":0.068}"#))
        for i in 0..<200 {
            let x = 0.22 + 0.08 * sin(Double(i) / 12), y = 0.09 + 0.02 * cos(Double(i) / 12)
            try await t.send(.string("{\"t\":\"mv\",\"x\":\(x),\"y\":\(y)}"))
            try await Task.sleep(for: .milliseconds(20))
        }
        try await t.send(.string(#"{"t":"up","x":0.22,"y":0.11}"#))
        let noFim = pacotes.valor?.count ?? 0
        try await espera(20) { p in p.count > noFim && (p.last?.first ?? 99) < 10 }
        try await Task.sleep(for: .seconds(2))
        let todos = pacotes.valor ?? []
        // guarda para conferir a imagem num decodificador de verdade: [u32 tamanho][pacote]...
        var arquivo = Data()
        for p in todos {
            var n = UInt32(p.count).bigEndian
            withUnsafeBytes(of: &n) { arquivo.append(contentsOf: $0) }
            arquivo.append(p)
        }
        try? arquivo.write(to: URL(fileURLWithPath: "/tmp/deskos-fotos/dois-videos.bin"))
        let tipos = todos.compactMap(\.first)
        return ["cheio": tipos.filter { $0 == 2 || $0 == 3 }.count, "menor": tipos.filter { $0 == 12 || $0 == 13 }.count,
                "menorChave": tipos.filter { $0 == 12 }.count, "cheioDepois": tipos.dropFirst(noFim).filter { $0 == 2 || $0 == 3 }.count,
                "ultimoFluxo": (tipos.last ?? 99) > 10 ? 1 : 0]
    }

    /// Conecta como navegador, conta os pacotes por tipo e guarda um JPEG.
    nonisolated static func cliente(modo: String, segundos: Double) async throws -> String {
        let t = URLSession.shared.webSocketTask(with: URL(string: "ws://127.0.0.1:8081")!)
        t.resume()
        try await t.send(.string("{\"t\":\"ola\",\"codigo\":\"1234\",\"modo\":\"\(modo)\"}"))
        var tipos: [UInt8: Int] = [:]
        var bytes = 0
        var entrou = false
        let inicio = Date()
        // fecha sozinho no fim do prazo, mesmo se nada chegar (receive não tem prazo)
        let prazo = Task { try? await Task.sleep(for: .seconds(segundos)); t.cancel(with: .goingAway, reason: nil) }
        defer { prazo.cancel() }
        while Date().timeIntervalSince(inicio) < segundos {
            let msg: URLSessionWebSocketTask.Message
            do { msg = try await t.receive() } catch { break }
            switch msg {
            case .string(let s):
                if s.contains("\"ok\"") { entrou = true }
            case .data(let d):
                guard let tipo = d.first else { continue }
                tipos[tipo, default: 0] += 1
                bytes += d.count
                if tipo == 4, tipos[4] == 3 {
                    try? d.dropFirst(9).write(to: URL(fileURLWithPath: "/tmp/deskos-fotos/18b-quadro-jpeg.jpg"))
                }
            @unknown default:
                break
            }
        }
        t.cancel(with: .goingAway, reason: nil)
        let tempo = Date().timeIntervalSince(inicio)
        let quadros = (tipos[2] ?? 0) + (tipos[3] ?? 0) + (tipos[4] ?? 0)
        return "entrou=\(entrou) config=\(tipos[1] ?? 0) chave=\(tipos[2] ?? 0) quadros=\(quadros) fps=\(Int(Double(quadros) / tempo)) kbps=\(Int(Double(bytes) * 8 / 1000 / tempo))"
    }

    func roda<T>(_ segundos: Double = 20, _ f: @escaping @Sendable () async throws -> T) -> T? {
        let caixa = Caixa<T>()
        let e = expectation(description: "rede")
        Task.detached {
            caixa.valor = try? await f()
            e.fulfill()
        }
        wait(for: [e], timeout: segundos)
        return caixa.valor
    }
}

final class Caixa<T>: @unchecked Sendable {
    var valor: T?
}
