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
}
