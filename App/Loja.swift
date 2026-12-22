import SwiftUI

/// Um site instalado como app: ícone na mesa e na Dock, janela própria sem barra de endereço.
/// O iOS não deixa um app instalar apps nativos; por isso a Loja trabalha com apps da web.
struct AppWeb: Codable, Identifiable, Hashable {
    let id: String
    let nome: String
    let endereco: String
    var detalhe = ""
    var categoria = "Meus sites"
    var simbolo: String?
    var cor1: UInt32 = 0x6B8CFF
    var cor2: UInt32 = 0x3A4FE0

    var url: URL? { URL(string: endereco) }
    var letra: String { String(nome.prefix(1)).uppercased() }
    var cores: [Color] { [Color(hex: cor1), Color(hex: cor2)] }
    /// Chave na Dock, igual para o ícone, o pulo e a animação de minimizar.
    var chave: String { "web-\(id)" }
}

@MainActor
@Observable
final class Loja {
    static let shared = Loja()

    var instalados: [AppWeb] = []
    var texto = ""
    var categoria = "Tudo"

    private static let guardado = "appsWeb"

    init() {
        if ProcessInfo.processInfo.environment["DESK_TESTE"] == nil,
           let d = UserDefaults.standard.data(forKey: Self.guardado), let l = try? JSONDecoder().decode([AppWeb].self, from: d) {
            instalados = l
        }
    }

    func tem(_ a: AppWeb) -> Bool { instalados.contains { $0.id == a.id } }

    func instala(_ a: AppWeb) {
        guard !tem(a) else { return }
        withAnimation(.spring(response: 0.4, dampingFraction: 0.8)) { instalados.append(a) }
        salva()
        Codificador.anota("instalou \(a.id)")
        Haptica.sucesso()
        Mesa.shared.avisa("\(a.nome) instalado", "O ícone está na mesa e na Dock.", simbolo: "checkmark.circle.fill")
    }

    func remove(_ a: AppWeb) {
        for j in Mesa.shared.janelas where j.appWeb?.id == a.id { Mesa.shared.fecha(j) }
        withAnimation(.spring(response: 0.35, dampingFraction: 0.86)) { instalados.removeAll { $0.id == a.id } }
        salva()
        Haptica.leve()
    }

    private func salva() {
        if let d = try? JSONEncoder().encode(instalados) { UserDefaults.standard.set(d, forKey: Self.guardado) }
    }

    /// O que foi digitado parece um endereço? Então dá para instalar.
    var siteDigitado: AppWeb? {
        let t = texto.trimmingCharacters(in: .whitespaces)
        guard t.contains("."), !t.contains(" ") else { return nil }
        let completo = t.lowercased().hasPrefix("http") ? t : "https://" + t
        guard let u = URL(string: completo), ["http", "https"].contains(u.scheme?.lowercased() ?? ""),
              let host = u.host?.lowercased(), host.contains(".") else { return nil }
        let curto = host.hasPrefix("www.") ? String(host.dropFirst(4)) : host
        let nome = curto.split(separator: ".").first.map { $0.prefix(1).uppercased() + $0.dropFirst() } ?? curto
        let paleta: [(UInt32, UInt32)] = [(0x5A9BFF, 0x2563EB), (0x2BC4A0, 0x0E8C6E), (0xFFA94D, 0xE8710A), (0xFF7A8A, 0xD9304F), (0x6BC5E8, 0x1F7FA8)]
        let n = curto.unicodeScalars.reduce(0) { ($0 &* 31 &+ Int($1.value)) & 0xFFFF }
        let par = paleta[n % paleta.count]
        return AppWeb(id: "site-" + curto + u.path, nome: String(nome), endereco: completo, detalhe: curto, cor1: par.0, cor2: par.1)
    }

    var visiveis: [AppWeb] {
        let q = Mesa.normaliza(texto.trimmingCharacters(in: .whitespaces))
        let base = categoria == "Instalados" ? instalados : categoria == "Tudo" ? Self.catalogo : Self.catalogo.filter { $0.categoria == categoria }
        guard !q.isEmpty else { return base }
        return (Self.catalogo + instalados.filter { i in !Self.catalogo.contains { $0.id == i.id } })
            .filter { Mesa.normaliza($0.nome + " " + $0.detalhe).contains(q) }
    }

    static let categorias = ["Tudo", "Conversar", "Trabalho", "Criar", "Vídeo e mapas", "Aprender", "Instalados"]

    static let catalogo: [AppWeb] = [
        AppWeb(id: "whatsapp", nome: "WhatsApp", endereco: "https://web.whatsapp.com", detalhe: "Mensagens", categoria: "Conversar", simbolo: "phone.fill", cor1: 0x4BE07B, cor2: 0x18A84A),
        AppWeb(id: "telegram", nome: "Telegram", endereco: "https://web.telegram.org", detalhe: "Mensagens", categoria: "Conversar", simbolo: "paperplane.fill", cor1: 0x5CC4F5, cor2: 0x1E88C9),
        AppWeb(id: "discord", nome: "Discord", endereco: "https://discord.com/app", detalhe: "Grupos e voz", categoria: "Conversar", simbolo: "headphones", cor1: 0x7C8CFF, cor2: 0x4454D8),
        AppWeb(id: "instagram", nome: "Instagram", endereco: "https://www.instagram.com", detalhe: "Fotos e vídeos", categoria: "Conversar", simbolo: "camera.fill", cor1: 0xFF9A5A, cor2: 0xD93A78),
        AppWeb(id: "gmail", nome: "Gmail", endereco: "https://mail.google.com", detalhe: "E-mail", categoria: "Trabalho", simbolo: "envelope.fill", cor1: 0xFF7A6B, cor2: 0xE2453C),
        AppWeb(id: "docs", nome: "Google Docs", endereco: "https://docs.google.com/document", detalhe: "Documentos", categoria: "Trabalho", simbolo: "doc.text.fill", cor1: 0x6BA6FF, cor2: 0x2A66DB),
        AppWeb(id: "planilhas", nome: "Planilhas Google", endereco: "https://docs.google.com/spreadsheets", detalhe: "Planilhas", categoria: "Trabalho", simbolo: "tablecells.fill", cor1: 0x55CC83, cor2: 0x188A47),
        AppWeb(id: "agenda", nome: "Google Agenda", endereco: "https://calendar.google.com", detalhe: "Compromissos", categoria: "Trabalho", simbolo: "calendar", cor1: 0x72B1FF, cor2: 0x2F6FE4),
        AppWeb(id: "drive", nome: "Google Drive", endereco: "https://drive.google.com", detalhe: "Arquivos na nuvem", categoria: "Trabalho", simbolo: "externaldrive.fill.badge.icloud", cor1: 0xFFD05A, cor2: 0xE79A12),
        AppWeb(id: "notion", nome: "Notion", endereco: "https://www.notion.so", detalhe: "Notas e projetos", categoria: "Trabalho", cor1: 0x5A5D63, cor2: 0x1D1F22),
        AppWeb(id: "trello", nome: "Trello", endereco: "https://trello.com", detalhe: "Quadros de tarefas", categoria: "Trabalho", simbolo: "rectangle.split.3x1.fill", cor1: 0x4F9BFF, cor2: 0x0F5BD0),
        AppWeb(id: "chatgpt", nome: "ChatGPT", endereco: "https://chatgpt.com", detalhe: "Assistente de IA", categoria: "Trabalho", simbolo: "sparkles", cor1: 0x2BC4A0, cor2: 0x0E8C6E),
        AppWeb(id: "claude", nome: "Claude", endereco: "https://claude.ai", detalhe: "Assistente de IA", categoria: "Trabalho", simbolo: "sun.max.fill", cor1: 0xF0A27E, cor2: 0xC8623B),
        AppWeb(id: "canva", nome: "Canva", endereco: "https://www.canva.com", detalhe: "Artes e posts", categoria: "Criar", simbolo: "paintbrush.pointed.fill", cor1: 0x35D0D8, cor2: 0x2A74DC),
        AppWeb(id: "photopea", nome: "Photopea", endereco: "https://www.photopea.com", detalhe: "Editor de fotos", categoria: "Criar", simbolo: "photo.fill", cor1: 0x3FC9A8, cor2: 0x127D68),
        AppWeb(id: "excalidraw", nome: "Excalidraw", endereco: "https://excalidraw.com", detalhe: "Quadro para rabiscar", categoria: "Criar", simbolo: "scribble.variable", cor1: 0xFFC46B, cor2: 0xE8871E),
        AppWeb(id: "github", nome: "GitHub", endereco: "https://github.com", detalhe: "Código", categoria: "Criar", simbolo: "chevron.left.forwardslash.chevron.right", cor1: 0x3A3F47, cor2: 0x15181C),
        AppWeb(id: "youtube", nome: "YouTube", endereco: "https://www.youtube.com", detalhe: "Vídeos", categoria: "Vídeo e mapas", simbolo: "play.fill", cor1: 0xFF5A5A, cor2: 0xD71920),
        AppWeb(id: "twitch", nome: "Twitch", endereco: "https://www.twitch.tv", detalhe: "Ao vivo", categoria: "Vídeo e mapas", simbolo: "dot.radiowaves.left.and.right", cor1: 0x8E7BFF, cor2: 0x5233C4),
        AppWeb(id: "mapas", nome: "Google Maps", endereco: "https://www.google.com/maps", detalhe: "Mapas e rotas", categoria: "Vídeo e mapas", simbolo: "map.fill", cor1: 0x5AD67D, cor2: 0x23A455),
        AppWeb(id: "wikipedia", nome: "Wikipédia", endereco: "https://pt.wikipedia.org", detalhe: "Enciclopédia", categoria: "Aprender", simbolo: "book.fill", cor1: 0x8D939E, cor2: 0x4B515C),
        AppWeb(id: "tradutor", nome: "Google Tradutor", endereco: "https://translate.google.com", detalhe: "Traduções", categoria: "Aprender", simbolo: "character.bubble.fill", cor1: 0x6FA8FF, cor2: 0x2B62D9),
        AppWeb(id: "duolingo", nome: "Duolingo", endereco: "https://www.duolingo.com", detalhe: "Idiomas", categoria: "Aprender", simbolo: "bubble.left.and.text.bubble.right.fill", cor1: 0x86DB3B, cor2: 0x46A302),
        AppWeb(id: "xadrez", nome: "Lichess", endereco: "https://lichess.org", detalhe: "Xadrez grátis", categoria: "Aprender", simbolo: "crown.fill", cor1: 0xA88B6A, cor2: 0x5E4630),
    ]
}

// MARK: - Ícone

struct IconeWeb: View {
    let app: AppWeb
    let tamanho: CGFloat

    var body: some View {
        let s = tamanho
        let forma = RoundedRectangle(cornerRadius: s * 0.225, style: .continuous)
        ZStack {
            forma.fill(LinearGradient(colors: app.cores, startPoint: .top, endPoint: .bottom))
            Group {
                if let simbolo = app.simbolo {
                    Image(systemName: simbolo).font(.system(size: s * 0.42, weight: .semibold))
                } else {
                    Text(app.letra).font(.system(size: s * 0.52, weight: .bold, design: .rounded))
                }
            }
            .foregroundStyle(.white)
            .shadow(color: .black.opacity(0.2), radius: s * 0.02, y: s * 0.015)
            forma.fill(LinearGradient(colors: [.white.opacity(0.24), .clear], startPoint: .top, endPoint: .center))
            forma.strokeBorder(LinearGradient(colors: [.white.opacity(0.5), .white.opacity(0.06), .black.opacity(0.12)], startPoint: .top, endPoint: .bottom),
                               lineWidth: max(0.5, s * 0.012))
        }
        .frame(width: s, height: s)
        .shadow(color: .black.opacity(0.24), radius: s * 0.07, y: s * 0.05)
    }
}

/// Ícone da própria Loja: sacola com um raio de luz.
struct ArteLoja: View {
    let s: CGFloat

    var body: some View {
        ZStack {
            Circle()
                .fill(RadialGradient(colors: [.white.opacity(0.4), .clear], center: .center, startRadius: 0, endRadius: s * 0.45))
            Image(systemName: "bag.fill")
                .font(.system(size: s * 0.5, weight: .semibold))
                .foregroundStyle(LinearGradient(colors: [.white, Color(hex: 0xFFE9D6)], startPoint: .top, endPoint: .bottom))
                .shadow(color: .black.opacity(0.25), radius: s * 0.03, y: s * 0.025)
            Image(systemName: "arrow.down")
                .font(.system(size: s * 0.17, weight: .heavy))
                .foregroundStyle(Color(hex: 0xE8590C))
                .offset(y: s * 0.07)
        }
    }
}

// MARK: - Ícones soltos na mesa

struct IconesMesa: View {
    let mesa = Mesa.shared
    let loja = Loja.shared

    var body: some View {
        let util = mesa.areaUtil
        let largura: CGFloat = 92, altura: CGFloat = 88
        let porColuna = max(1, Int((util.height - 16) / altura))
        ZStack(alignment: .topLeading) {
            ForEach(Array(loja.instalados.enumerated()), id: \.element.id) { i, a in
                let id = "mesa-\(a.chave)"
                VStack(spacing: 5) {
                    IconeWeb(app: a, tamanho: 50)
                    Text(a.nome)
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(.white)
                        .shadow(color: .black.opacity(0.7), radius: 2, y: 1)
                        .lineLimit(1)
                }
                .padding(6)
                .frame(width: largura - 6, height: altura - 4)
                .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color.white.opacity(mesa.hover == id ? 0.16 : 0)))
                .alvo(id, nivel: 5, teste: id, toque: { mesa.abreWeb(a) }, direito: { p in mesa.menuDoAppWeb(a, em: p) })
                .offset(x: mesa.tamanho.width - mesa.recuoDireito - 12 - largura * CGFloat(i / porColuna + 1),
                        y: util.minY + 10 + altura * CGFloat(i % porColuna))
                .transition(.scale(scale: 0.6).combined(with: .opacity))
            }
        }
        .frame(width: mesa.tamanho.width, height: mesa.tamanho.height, alignment: .topLeading)
    }
}

// MARK: - Janela de um app da web

struct VistaAppWeb: View {
    let janela: Janela
    let nav: Navegador
    let ativa: Bool

    var body: some View {
        let aba = nav.atual
        VStack(spacing: 0) {
            BarraTitulo(janela: janela, ativa: ativa, titulo: janela.nome) {
                if aba.carregando { ProgressView().controlSize(.mini) }
                BotaoBarra(simbolo: "chevron.left", id: "\(janela.id)-voltar", janela: janela.id, ativo: aba.podeVoltar) { aba.web.goBack() }
                BotaoBarra(simbolo: "arrow.clockwise", id: "\(janela.id)-recarregar", janela: janela.id) { aba.web.reload() }
            }
            HospedeWeb(aba: aba)
                .id(aba.id)
                .alvo("\(janela.id)-web", janela: janela.id, nivel: 15, web: aba)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }
}

// MARK: - Janela da Loja

struct VistaLoja: View {
    let janela: Janela
    let ativa: Bool
    let mesa = Mesa.shared
    let loja = Loja.shared

    var body: some View {
        VStack(spacing: 0) {
            BarraTitulo(janela: janela, ativa: ativa, titulo: "Loja") { EmptyView() }
            Rolavel(id: "\(janela.id)-loja", janela: janela.id) {
                VStack(alignment: .leading, spacing: 16) {
                    campo
                    if let site = loja.siteDigitado { CartaoLoja(app: site, janela: janela, largo: true) }
                    categorias
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 230), spacing: 12)], spacing: 12) {
                        ForEach(loja.visiveis) { a in CartaoLoja(app: a, janela: janela) }
                    }
                    if loja.visiveis.isEmpty && loja.siteDigitado == nil {
                        Text(loja.categoria == "Instalados" && loja.texto.isEmpty ? "Nada instalado ainda. Toque em Instalar em qualquer app."
                             : "Nada com esse nome. Digite o endereço do site (exemplo.com) para instalar.")
                            .font(.system(size: 14))
                            .foregroundStyle(.secondary)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 30)
                    }
                    Text("São apps da web, abertos em janela própria. Cada um usa a conta que você tem no site.")
                        .font(.system(size: 12))
                        .foregroundStyle(.tertiary)
                }
                .padding(20)
            }
        }
        .background(Color(uiColor: .systemBackground).opacity(0.6))
    }

    private var campo: some View {
        let focado = mesa.foco == .loja(janela.id)
        return HStack(spacing: 10) {
            Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
            TextoComCursor(texto: loja.texto, dica: "Buscar um app ou digitar um site para instalar", tamanho: 15, focado: focado)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 14)
        .frame(height: 42)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color.primary.opacity(0.07)))
        .overlay { RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Color.accentColor.opacity(focado ? 0.7 : 0), lineWidth: 2) }
        .alvo("\(janela.id)-loja-campo", janela: janela.id, nivel: 30, cursor: .texto, campo: true, teste: "loja-campo", toque: { mesa.foco = .loja(janela.id) })
    }

    private var categorias: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 104), spacing: 8)], alignment: .leading, spacing: 8) {
            ForEach(Loja.categorias, id: \.self) { c in
                let id = "\(janela.id)-cat-\(c)"
                let escolhida = loja.categoria == c
                Text(c)
                    .font(.system(size: 13, weight: .medium))
                    .lineLimit(1)
                    .foregroundStyle(escolhida ? Color.white : Color.primary)
                    .frame(maxWidth: .infinity)
                    .frame(height: 30)
                    .background(Capsule().fill(escolhida ? Color.accentColor : Color.primary.opacity(mesa.hover == id ? 0.13 : 0.07)))
                    .alvo(id, janela: janela.id, nivel: 30, teste: "loja-cat-\(c)", toque: { loja.categoria = c })
            }
        }
    }
}

struct CartaoLoja: View {
    let app: AppWeb
    let janela: Janela
    var largo = false
    let mesa = Mesa.shared
    let loja = Loja.shared

    var body: some View {
        let tem = loja.tem(app)
        let id = "\(janela.id)-loja-\(app.id)"
        HStack(spacing: 12) {
            IconeWeb(app: app, tamanho: 46)
            VStack(alignment: .leading, spacing: 2) {
                Text(app.nome).font(.system(size: 14, weight: .semibold)).lineLimit(1)
                Text(app.detalhe).font(.system(size: 12)).foregroundStyle(.secondary).lineLimit(1)
            }
            Spacer(minLength: 4)
            Text(tem ? "Abrir" : "Instalar")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(tem ? Color.white : Color.accentColor)
                .padding(.horizontal, 13)
                .frame(height: 28)
                .background(Capsule().fill(tem ? Color.accentColor : Color.accentColor.opacity(mesa.hover == id ? 0.28 : 0.15)))
                .alvo(id, janela: janela.id, nivel: 35, teste: "loja-\(app.id)", toque: { tem ? mesa.abreWeb(app) : loja.instala(app) })
        }
        .padding(11)
        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Color.primary.opacity(0.05)))
        .alvo(id + "-cartao", janela: janela.id, nivel: 25, direito: { p in if tem { mesa.menuDoAppWeb(app, em: p) } })
        .frame(maxWidth: largo ? .infinity : nil)
    }
}

extension Mesa {
    func abreWeb(_ a: AppWeb) {
        menu = nil
        if let j = janelas.last(where: { $0.appWeb?.id == a.id }) {
            mostra(j)
        } else {
            pula(a.chave)
            novaJanela(.web, url: a.url, web: a)
        }
    }

    func menuDoAppWeb(_ a: AppWeb, em p: CGPoint) {
        let itens = [
            ItemMenu(titulo: "Abrir \(a.nome)", acao: { Mesa.shared.abreWeb(a) }),
            ItemMenu(titulo: "Abrir no Navegador", acao: { if let u = a.url { Mesa.shared.abreURL(u) } }),
            .linha,
            ItemMenu(titulo: "Desinstalar", acao: { Loja.shared.remove(a) }),
        ]
        withAnimation(.easeOut(duration: 0.12)) { menu = MenuAberto(id: "app-\(a.id)", origem: p, itens: itens) }
        Haptica.selecao()
    }
}
