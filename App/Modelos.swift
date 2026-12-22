import SwiftUI
import UIKit

enum AppID: String, CaseIterable, Identifiable {
    case navegador, arquivos, notas, calculadora, loja, ajustes, web

    /// Os que vêm com o DeskOS (`web` é a janela de um app instalado pela Loja).
    static let doSistema: [AppID] = [.navegador, .arquivos, .notas, .calculadora, .loja, .ajustes]

    var id: String { rawValue }

    var nome: String {
        switch self {
        case .navegador: return "Navegador"
        case .arquivos: return "Arquivos"
        case .notas: return "Notas"
        case .calculadora: return "Calculadora"
        case .loja: return "Loja"
        case .ajustes: return "Ajustes"
        case .web: return "App"
        }
    }

    var simbolo: String {
        switch self {
        case .navegador: return "globe"
        case .arquivos: return "folder.fill"
        case .notas: return "square.and.pencil"
        case .calculadora: return "plus.forwardslash.minus"
        case .loja: return "bag.fill"
        case .ajustes: return "gearshape.fill"
        case .web: return "app.fill"
        }
    }

    var cores: [Color] {
        switch self {
        case .navegador: return [Color(hex: 0x48B4FF), Color(hex: 0x1463F3)]
        case .arquivos: return [Color(hex: 0x7CCBFF), Color(hex: 0x2B8BEF)]
        case .notas: return [Color(hex: 0xFFE680), Color(hex: 0xFFC22E)]
        case .calculadora: return [Color(hex: 0x505056), Color(hex: 0x1D1D20)]
        case .loja: return [Color(hex: 0xFFB35C), Color(hex: 0xF0641E)]
        case .ajustes: return [Color(hex: 0xB4B9C3), Color(hex: 0x6C727D)]
        case .web: return [Color(hex: 0x6B8CFF), Color(hex: 0x3A4FE0)]
        }
    }

    var corSimbolo: Color {
        switch self {
        case .notas: return Color(hex: 0x6B4E00)
        case .calculadora: return Color(hex: 0xFF9F0A)
        default: return .white
        }
    }

    func tamanhoIdeal(cursor: Bool) -> CGSize {
        switch self {
        case .navegador: return cursor ? CGSize(width: 1180, height: 760) : CGSize(width: 660, height: 300)
        case .arquivos: return cursor ? CGSize(width: 860, height: 540) : CGSize(width: 560, height: 280)
        case .notas: return cursor ? CGSize(width: 820, height: 560) : CGSize(width: 560, height: 280)
        case .calculadora: return CGSize(width: 240, height: 360)
        case .loja: return cursor ? CGSize(width: 860, height: 620) : CGSize(width: 580, height: 300)
        case .web: return cursor ? CGSize(width: 1080, height: 680) : CGSize(width: 640, height: 300)
        case .ajustes: return cursor ? CGSize(width: 640, height: 620) : CGSize(width: 480, height: 300)
        }
    }

    var tamanhoFixo: CGSize? { self == .calculadora ? CGSize(width: 240, height: 360) : nil }

    var tamanhoMinimo: CGSize {
        switch self {
        case .navegador: return CGSize(width: 380, height: 240)
        case .arquivos, .notas: return CGSize(width: 380, height: 220)
        case .calculadora: return CGSize(width: 240, height: 300)
        case .loja, .web: return CGSize(width: 360, height: 240)
        case .ajustes: return CGSize(width: 360, height: 240)
        }
    }
}

@MainActor
@Observable
final class Janela: Identifiable {
    let id = UUID()
    let app: AppID
    let appWeb: AppWeb?
    var quadro: CGRect
    var minimizada = false
    var maximizada = false
    var notaAtual: UUID?
    @ObservationIgnored var quadroNormal: CGRect?
    @ObservationIgnored var inicioArrasto: CGRect = .zero
    @ObservationIgnored var navegador: Navegador?
    @ObservationIgnored var calculadora: Calculadora?
    @ObservationIgnored var explorador: Explorador?

    var nome: String { appWeb?.nome ?? app.nome }
    /// Ícone da Dock a que esta janela pertence.
    var chaveDock: String { appWeb?.chave ?? app.rawValue }

    init(app: AppID, quadro: CGRect, url: URL? = nil, web: AppWeb? = nil) {
        self.app = app
        appWeb = web
        self.quadro = quadro
        switch app {
        case .navegador, .web: navegador = Navegador(janela: id, url: url)
        case .calculadora: calculadora = Calculadora()
        case .arquivos: explorador = Explorador()
        default: break
        }
    }
}

// MARK: - Calculadora

@MainActor
@Observable
final class Calculadora {
    var visor = "0"
    var operacao: String?
    var digitando = false
    var ultimaTecla: String?
    @ObservationIgnored var acumulado: Double?

    static let formato: NumberFormatter = {
        let f = NumberFormatter()
        f.locale = Locale(identifier: "pt_BR")
        f.numberStyle = .decimal
        f.maximumFractionDigits = 8
        f.usesGroupingSeparator = true
        return f
    }()

    var valor: Double {
        Double(visor.replacingOccurrences(of: ".", with: "").replacingOccurrences(of: ",", with: ".")) ?? 0
    }

    func teclaDoTeclado(_ t: String) {
        switch t {
        case "*", "x", "X": tecla("×")
        case "/": tecla("÷")
        case "-": tecla("−")
        case ".", ",": tecla(",")
        case "c", "C": tecla("AC")
        case "=", "+", "%", "0", "1", "2", "3", "4", "5", "6", "7", "8", "9": tecla(t)
        default: break
        }
    }

    func tecla(_ t: String) {
        ultimaTecla = t
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.14) { [weak self] in
            if self?.ultimaTecla == t { self?.ultimaTecla = nil }
        }
        switch t {
        case "0"..."9" where t.count == 1:
            if !digitando || visor == "0" { visor = t } else if visor.filter(\.isNumber).count < 12 { visor += t }
            digitando = true
        case ",":
            if !digitando { visor = "0,"; digitando = true } else if !visor.contains(",") { visor += "," }
        case "AC", "C":
            if digitando && t == "C" { visor = "0"; digitando = false } else { visor = "0"; acumulado = nil; operacao = nil; digitando = false }
        case "±":
            if visor != "0" { visor = visor.hasPrefix("-") ? String(visor.dropFirst()) : "-" + visor }
        case "%":
            visor = formata(valor / 100)
            digitando = false
        case "+", "−", "×", "÷":
            if let op = operacao, let a = acumulado, digitando {
                let r = calcula(a, op, valor)
                visor = formata(r)
                acumulado = r
            } else {
                acumulado = valor
            }
            operacao = t
            digitando = false
        case "=":
            guard let op = operacao, let a = acumulado else { return }
            visor = formata(calcula(a, op, valor))
            acumulado = nil
            operacao = nil
            digitando = false
        default:
            break
        }
    }

    func apaga() {
        guard digitando else { return }
        visor.removeLast()
        if visor.isEmpty || visor == "-" { visor = "0"; digitando = false }
    }

    func calcula(_ a: Double, _ op: String, _ b: Double) -> Double {
        switch op {
        case "+": return a + b
        case "−": return a - b
        case "×": return a * b
        case "÷": return b == 0 ? .nan : a / b
        default: return b
        }
    }

    func formata(_ v: Double) -> String {
        guard v.isFinite else { return "Erro" }
        return Calculadora.formato.string(from: NSNumber(value: v)) ?? "0"
    }
}

// MARK: - Notas

@MainActor
@Observable
final class Notas {
    struct Nota: Codable, Identifiable, Equatable {
        var id = UUID()
        var texto: String
        var data = Date()

        var titulo: String {
            let linha = texto.split(separator: "\n", omittingEmptySubsequences: true).first.map(String.init) ?? ""
            return linha.trimmingCharacters(in: .whitespaces).isEmpty ? "Nova nota" : linha
        }

        var resumo: String {
            let linhas = texto.split(separator: "\n", omittingEmptySubsequences: true).dropFirst()
            return linhas.first.map(String.init) ?? "Sem texto"
        }
    }

    var lista: [Nota] = []
    let arquivo = Arquivos.raiz.appendingPathComponent(".notas.json")

    init() {
        if let d = try? Data(contentsOf: arquivo), let l = try? JSONDecoder().decode([Nota].self, from: d) {
            lista = l
        } else {
            lista = [Nota(texto: "Bem-vindo ao DeskOS\nEsta é a sua primeira nota. Clique aqui e comece a escrever.\n\nNo monitor, o iPhone vira trackpad e teclado. Sem monitor, tudo funciona direto na tela.")]
            salva()
        }
    }

    func nota(_ id: UUID?) -> Nota? {
        guard let id else { return nil }
        return lista.first { $0.id == id }
    }

    func nova() -> UUID {
        let n = Nota(texto: "")
        withAnimation(.spring(response: 0.3, dampingFraction: 0.86)) { lista.insert(n, at: 0) }
        salva()
        return n.id
    }

    func apaga(_ id: UUID) {
        withAnimation(.spring(response: 0.3, dampingFraction: 0.86)) { lista.removeAll { $0.id == id } }
        salva()
    }

    func edita(_ id: UUID, _ muda: (inout String) -> Void) {
        guard let i = lista.firstIndex(where: { $0.id == id }) else { return }
        muda(&lista[i].texto)
        lista[i].data = Date()
        salva()
    }

    func salva() {
        try? JSONEncoder().encode(lista).write(to: arquivo, options: .atomic)
    }
}

// MARK: - Arquivos

enum Local: String, CaseIterable, Identifiable {
    case mesa = "Mesa", documentos = "Documentos", downloads = "Downloads", imagens = "Imagens"
    var id: String { rawValue }
    var simbolo: String {
        switch self {
        case .mesa: return "menubar.dock.rectangle"
        case .documentos: return "doc"
        case .downloads: return "arrow.down.circle"
        case .imagens: return "photo"
        }
    }
}

struct ItemArquivo: Identifiable, Equatable {
    let url: URL
    let nome: String
    let pasta: Bool
    let tamanho: Int64
    var id: URL { url }
}

@MainActor
@Observable
final class Explorador {
    var local: Local = .documentos
    var pasta: URL?
    var selecionado: URL?
    var itens: [ItemArquivo] = []
    var miniaturas: [URL: UIImage] = [:]

    var atual: URL { pasta ?? Arquivos.pasta(local) }
    var titulo: String { pasta?.lastPathComponent ?? local.rawValue }

    init() { recarrega() }

    func escolhe(_ l: Local) {
        local = l
        pasta = nil
        selecionado = nil
        recarrega()
    }

    func recarrega() {
        itens = Arquivos.itens(em: atual)
        var m: [URL: UIImage] = [:]
        for i in itens where Arquivos.ehImagem(i.url) {
            if let img = Arquivos.miniatura(i.url) { m[i.url] = img }
        }
        miniaturas = m
    }

    func abre(_ item: ItemArquivo) {
        if item.pasta {
            pasta = item.url
            selecionado = nil
            recarrega()
        } else {
            Mesa.shared.abreArquivo(item.url)
        }
    }

    func sobe() {
        guard let p = pasta else { return }
        let pai = p.deletingLastPathComponent()
        pasta = pai.standardizedFileURL.path == Arquivos.pasta(local).standardizedFileURL.path ? nil : pai
        selecionado = nil
        recarrega()
    }
}

enum Arquivos {
    static let raiz = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]

    static func pasta(_ l: Local) -> URL { raiz.appendingPathComponent(l.rawValue, isDirectory: true) }

    static func prepara() {
        let fm = FileManager.default
        for l in Local.allCases { try? fm.createDirectory(at: pasta(l), withIntermediateDirectories: true) }
        let guia = pasta(.documentos).appendingPathComponent("Guia rápido do DeskOS.pdf")
        if !fm.fileExists(atPath: guia.path) { criaGuia(guia) }
    }

    static func itens(em url: URL) -> [ItemArquivo] {
        let chaves: [URLResourceKey] = [.isDirectoryKey, .fileSizeKey]
        let lista = (try? FileManager.default.contentsOfDirectory(at: url, includingPropertiesForKeys: chaves, options: [.skipsHiddenFiles])) ?? []
        return lista.map { u in
            let v = try? u.resourceValues(forKeys: Set(chaves))
            return ItemArquivo(url: u, nome: u.lastPathComponent, pasta: v?.isDirectory ?? false, tamanho: Int64(v?.fileSize ?? 0))
        }
        .sorted { a, b in
            if a.pasta != b.pasta { return a.pasta }
            return a.nome.localizedStandardCompare(b.nome) == .orderedAscending
        }
    }

    static func ehImagem(_ u: URL) -> Bool { ["png", "jpg", "jpeg", "heic", "gif", "webp"].contains(u.pathExtension.lowercased()) }

    static func miniatura(_ u: URL) -> UIImage? {
        guard let img = UIImage(contentsOfFile: u.path) else { return nil }
        let lado: CGFloat = 120
        let escala = min(lado / img.size.width, lado / img.size.height, 1)
        let t = CGSize(width: img.size.width * escala, height: img.size.height * escala)
        return UIGraphicsImageRenderer(size: t).image { _ in img.draw(in: CGRect(origin: .zero, size: t)) }
    }

    static func icone(_ i: ItemArquivo) -> (String, Color) {
        if i.pasta { return ("folder.fill", Color(hex: 0x56A9F4)) }
        switch i.url.pathExtension.lowercased() {
        case "pdf": return ("doc.richtext.fill", Color(hex: 0xE5484D))
        case "png", "jpg", "jpeg", "heic", "gif", "webp": return ("photo.fill", Color(hex: 0x34C759))
        case "mp4", "mov", "m4v": return ("film.fill", Color(hex: 0xAF52DE))
        case "mp3", "m4a", "wav", "aac": return ("music.note", Color(hex: 0xFF2D55))
        case "txt", "md", "rtf", "html": return ("doc.text.fill", Color(hex: 0x8E8E93))
        case "zip": return ("doc.zipper", Color(hex: 0x8E8E93))
        default: return ("doc.fill", Color(hex: 0x8E8E93))
        }
    }

    static func destino(nome: String, em l: Local) -> URL {
        let base = pasta(l)
        var url = base.appendingPathComponent(nome)
        let ext = url.pathExtension
        let raizNome = url.deletingPathExtension().lastPathComponent
        var n = 2
        while FileManager.default.fileExists(atPath: url.path) {
            url = base.appendingPathComponent(ext.isEmpty ? "\(raizNome) (\(n))" : "\(raizNome) (\(n)).\(ext)")
            n += 1
        }
        return url
    }

    static func importa(_ urls: [URL]) -> Int {
        var n = 0
        for u in urls {
            let l: Local = ehImagem(u) ? .imagens : .documentos
            if (try? FileManager.default.copyItem(at: u, to: destino(nome: u.lastPathComponent, em: l))) != nil { n += 1 }
        }
        return n
    }

    static func criaGuia(_ url: URL) {
        let pagina = CGRect(x: 0, y: 0, width: 595, height: 842)
        let dados = UIGraphicsPDFRenderer(bounds: pagina).pdfData { ctx in
            ctx.beginPage()
            let titulo = NSAttributedString(string: "Guia rápido do DeskOS", attributes: [
                .font: UIFont.systemFont(ofSize: 30, weight: .bold), .foregroundColor: UIColor.black,
            ])
            titulo.draw(at: CGPoint(x: 56, y: 64))
            let estilo = NSMutableParagraphStyle()
            estilo.lineSpacing = 5
            estilo.paragraphSpacing = 14
            let corpo = """
            Ligar num monitor
            A maioria dos iPhones com USB‑C (15 em diante) passa vídeo por um adaptador USB‑C para HDMI; o iPhone 16e não. Com Lightning, use o adaptador Lightning Digital AV da Apple. Sem cabo, use o AirPlay: Central de Controle, Espelhar Tela (o botão de AirPlay do som só leva o áudio). O DeskOS aparece no monitor e o iPhone vira o controle.

            Trackpad
            Deslize um dedo para mover o cursor. Toque para clicar. Toque com dois dedos para o clique direito. Deslize dois dedos para rolar. Toque duas vezes e segure para arrastar janelas.

            Teclado
            Toque em Teclado no iPhone, ou ligue um teclado Bluetooth. Atalhos: ⌘T nova aba, ⌘L endereço, ⌘W fecha, ⌘K busca, ⌘M minimiza, ⌃⌘F tela cheia.

            Sem monitor
            Gire o iPhone: a área de trabalho funciona direto na tela, com o dedo.

            Arquivos
            Os seus arquivos ficam na pasta DeskOS do app Arquivos do iPhone. Abra PDFs e imagens no Navegador com dois cliques.
            """
            NSAttributedString(string: corpo, attributes: [
                .font: UIFont.systemFont(ofSize: 14), .foregroundColor: UIColor.darkGray, .paragraphStyle: estilo,
            ]).draw(in: CGRect(x: 56, y: 124, width: 483, height: 680))
        }
        try? dados.write(to: url)
    }
}

@MainActor
final class SeletorArquivos: NSObject, UIDocumentPickerDelegate {
    static let shared = SeletorArquivos()

    func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
        let n = Arquivos.importa(urls)
        Task { @MainActor in
            let m = Mesa.shared
            m.versaoArquivos += 1
            m.avisa(n == 1 ? "1 arquivo importado" : "\(n) arquivos importados", "Está em Arquivos, no DeskOS.", simbolo: "square.and.arrow.down.fill")
        }
    }
}

// MARK: - Bloqueio de anúncios

enum Bloqueio {
    static let dominios = [
        "doubleclick.net", "googlesyndication.com", "googleadservices.com", "adservice.google.com", "amazon-adsystem.com",
        "adnxs.com", "taboola.com", "outbrain.com", "criteo.com", "criteo.net", "scorecardresearch.com", "pubmatic.com",
        "rubiconproject.com", "openx.net", "moatads.com", "adsrvr.org", "quantserve.com", "advertising.com", "media.net",
        "3lift.com", "smartadserver.com", "teads.tv", "bidswitch.net", "casalemedia.com", "sharethrough.com", "adform.net",
        "hotjar.com", "yieldmo.com", "zedo.com", "popads.net",
    ]

    static let regras: String = {
        var lista: [[String: Any]] = dominios.map { d -> [String: Any] in
            let filtro = "^https?://([^/]+\\.)?" + d.replacingOccurrences(of: ".", with: "\\.") + "[:/]"
            let gatilho: [String: Any] = ["url-filter": filtro, "load-type": ["third-party"]]
            return ["trigger": gatilho, "action": ["type": "block"]]
        }
        lista.append([
            "trigger": ["url-filter": ".*"],
            "action": ["type": "css-display-none", "selector": "ins.adsbygoogle, .adsbygoogle, [id^='google_ads_iframe'], [id^='div-gpt-ad']"],
        ])
        let dados = (try? JSONSerialization.data(withJSONObject: lista)) ?? Data("[]".utf8)
        return String(data: dados, encoding: .utf8) ?? "[]"
    }()
}

// MARK: - Vibração

@MainActor
enum Haptica {
    static let leveG = UIImpactFeedbackGenerator(style: .light)
    static let suaveG = UIImpactFeedbackGenerator(style: .soft)
    static let rigidoG = UIImpactFeedbackGenerator(style: .rigid)
    static let selecaoG = UISelectionFeedbackGenerator()
    static let avisoG = UINotificationFeedbackGenerator()

    /// Clique de trackpad: seco e curto.
    static func clique() { rigidoG.impactOccurred(intensity: 0.6) }
    static func leve() { leveG.impactOccurred(intensity: 0.55) }
    static func suave() { suaveG.impactOccurred(intensity: 0.75) }
    /// Segurou uma janela para arrastar.
    static func pega() { rigidoG.impactOccurred(intensity: 0.85) }
    static func selecao() { selecaoG.selectionChanged() }
    static func sucesso() { avisoG.notificationOccurred(.success) }
    static func erro() { avisoG.notificationOccurred(.error) }
}

extension Color {
    init(hex: UInt32, alpha: Double = 1) {
        self.init(.sRGB,
                  red: Double((hex >> 16) & 0xFF) / 255,
                  green: Double((hex >> 8) & 0xFF) / 255,
                  blue: Double(hex & 0xFF) / 255,
                  opacity: alpha)
    }
}
