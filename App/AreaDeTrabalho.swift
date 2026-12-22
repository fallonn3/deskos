import SwiftUI
import UIKit

struct AreaDeTrabalho: View {
    @Environment(\.mesaTransmitida) private var transmitida
    let mesa = Mesa.shared

    var body: some View {
        GeometryReader { g in
            ZStack(alignment: .topLeading) {
                PapelDeParede(indice: mesa.fundo)
                    .frame(width: g.size.width, height: g.size.height)
                    .alvo("fundo", nivel: 0, toque: { mesa.cliqueNoFundo() }, direito: { p in mesa.menuDeContexto(em: p) })
                IconesMesa()
                ForEach(mesa.janelas) { j in
                    VistaJanela(janela: j)
                }
                if mesa.telaCheia == nil {
                    BarraDeMenus()
                        .transition(.move(edge: .top).combined(with: .opacity))
                    Dock()
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                }
                CamadaMenus()
                if mesa.buscaAberta {
                    PainelBusca()
                        .transition(.scale(scale: 0.96).combined(with: .opacity))
                }
                Avisos()
                if mesa.modo == .cursor && !transmitida {
                    Cursor()
                }
            }
            .frame(width: g.size.width, height: g.size.height, alignment: .topLeading)
            .coordinateSpace(.named("mesa"))
            .onAppear { mesa.mudouTamanho(g.size) }
            .onChange(of: g.size) { _, novo in mesa.mudouTamanho(novo) }
        }
        .ignoresSafeArea()
        .environment(\.colorScheme, mesa.esquema)
        .tint(.blue)
        .statusBarHidden(mesa.modo == .toque)
        .persistentSystemOverlays(.hidden)
    }
}

// MARK: - Papel de parede

struct Mancha {
    let cor: Color
    let x: CGFloat, y: CGFloat, r: CGFloat
    var o: Double = 1
}

struct Fundo {
    let nome: String
    let base: [Color]
    let manchas: [Mancha]

    static let todos: [Fundo] = [
        Fundo(nome: "Aurora", base: [Color(hex: 0x0A0F2C), Color(hex: 0x1B2370)], manchas: [
            Mancha(cor: Color(hex: 0x3F6BFF), x: 0.22, y: 0.32, r: 0.55),
            Mancha(cor: Color(hex: 0xA64DFF), x: 0.78, y: 0.22, r: 0.5, o: 0.85),
            Mancha(cor: Color(hex: 0x00C9C0), x: 0.62, y: 0.9, r: 0.45, o: 0.7),
            Mancha(cor: Color(hex: 0xFF5CA8), x: 0.05, y: 0.95, r: 0.3, o: 0.45),
        ]),
        Fundo(nome: "Duna", base: [Color(hex: 0x3A1030), Color(hex: 0xF07A4A)], manchas: [
            Mancha(cor: Color(hex: 0xFFB45E), x: 0.7, y: 0.75, r: 0.6),
            Mancha(cor: Color(hex: 0xFF4F7B), x: 0.2, y: 0.3, r: 0.5, o: 0.8),
            Mancha(cor: Color(hex: 0x6B2DFF), x: 0.9, y: 0.1, r: 0.35, o: 0.6),
        ]),
        Fundo(nome: "Lagoa", base: [Color(hex: 0x022428), Color(hex: 0x09616C)], manchas: [
            Mancha(cor: Color(hex: 0x2FE0C0), x: 0.3, y: 0.7, r: 0.55, o: 0.8),
            Mancha(cor: Color(hex: 0x1E7BFF), x: 0.8, y: 0.3, r: 0.5, o: 0.8),
            Mancha(cor: Color(hex: 0x9BF08F), x: 0.95, y: 0.95, r: 0.3, o: 0.5),
        ]),
        Fundo(nome: "Grafite", base: [Color(hex: 0x0E0F12), Color(hex: 0x24262C)], manchas: [
            Mancha(cor: Color(hex: 0x3C4250), x: 0.25, y: 0.25, r: 0.6, o: 0.8),
            Mancha(cor: Color(hex: 0x5B6375), x: 0.8, y: 0.85, r: 0.5, o: 0.55),
            Mancha(cor: Color(hex: 0x2A3A5C), x: 0.85, y: 0.15, r: 0.35, o: 0.6),
        ]),
        Fundo(nome: "Névoa", base: [Color(hex: 0xE8EDF8), Color(hex: 0xC6D4F0)], manchas: [
            Mancha(cor: Color(hex: 0x9FBEFF), x: 0.2, y: 0.8, r: 0.55, o: 0.9),
            Mancha(cor: Color(hex: 0xF4C2E6), x: 0.8, y: 0.25, r: 0.5, o: 0.9),
            Mancha(cor: Color(hex: 0xBEEFE3), x: 0.55, y: 0.55, r: 0.35, o: 0.8),
        ]),
    ]
}

struct PapelDeParede: View {
    let indice: Int

    var body: some View {
        let f = Fundo.todos[abs(indice) % Fundo.todos.count]
        GeometryReader { g in
            let w = g.size.width, h = g.size.height, m = max(w, h)
            ZStack {
                LinearGradient(colors: f.base, startPoint: .topLeading, endPoint: .bottomTrailing)
                ForEach(0..<f.manchas.count, id: \.self) { i in
                    let k = f.manchas[i]
                    Circle()
                        .fill(k.cor)
                        .frame(width: m * k.r, height: m * k.r)
                        .position(x: w * k.x, y: h * k.y)
                        .opacity(k.o)
                        .blur(radius: m * 0.1)
                }
            }
            .frame(width: w, height: h)
        }
        .drawingGroup()
        .clipped()
    }
}

// MARK: - Barra de menus

struct BarraDeMenus: View {
    let mesa = Mesa.shared

    var body: some View {
        HStack(spacing: 0) {
            ItemBarra(id: "barra-logo") { MarcaMini().frame(width: 15, height: 13) }
            ItemBarra(id: "barra-app") { Text(mesa.frente?.nome ?? "DeskOS").fontWeight(.bold) }
            ItemBarra(id: "barra-arquivo") { Text("Arquivo") }
            ItemBarra(id: "barra-janela") { Text("Janela") }
            if mesa.tamanho.width > 720 {
                ItemBarra(id: "barra-ajuda") { Text("Ajuda") }
            }
            Spacer(minLength: 8)
            HStack(spacing: 14) {
                Bateria()
                Image(systemName: "wifi").font(.system(size: 13, weight: .semibold))
            }
            .padding(.trailing, 6)
            ItemBarra(id: "barra-busca", rotulo: {
                Image(systemName: "magnifyingglass").font(.system(size: 13, weight: .semibold))
            }, acao: { mesa.alternaBusca() })
            Relogio()
                .padding(.leading, 6)
        }
        .font(.system(size: 13))
        .foregroundStyle(.primary)
        .padding(.leading, mesa.recuoEsquerdo + 8)
        .padding(.trailing, mesa.recuoDireito + 12)
        .frame(width: mesa.tamanho.width, height: Metrica.barra)
        .vidro(Rectangle())
        .alvo("barra", nivel: 50, mantemFoco: true)
    }
}

struct ItemBarra<Rotulo: View>: View {
    let id: String
    let rotulo: Rotulo
    let acao: (() -> Void)?
    let mesa = Mesa.shared

    init(id: String, @ViewBuilder rotulo: () -> Rotulo, acao: (() -> Void)? = nil) {
        self.id = id
        self.rotulo = rotulo()
        self.acao = acao
    }

    var body: some View {
        rotulo
            .padding(.horizontal, 9)
            .frame(height: 22)
            .background(
                RoundedRectangle(cornerRadius: 5, style: .continuous)
                    .fill(Color.primary.opacity(mesa.menu?.id == id ? 0.16 : (mesa.hover == id ? 0.07 : 0)))
            )
            .alvo(id, nivel: 55, mantemFoco: true, teste: id, toque: {
                if let acao { acao() } else { mesa.alternaMenu(id) }
            })
    }
}

struct Bateria: View {
    var body: some View {
        TimelineView(.periodic(from: .now, by: 60)) { _ in
            let nivel = UIDevice.current.batteryLevel
            HStack(spacing: 5) {
                if nivel >= 0 {
                    Text("\(Int((nivel * 100).rounded()))%").font(.system(size: 12, weight: .medium)).monospacedDigit()
                }
                Image(systemName: simbolo(nivel)).font(.system(size: 15))
            }
        }
    }

    func simbolo(_ n: Float) -> String {
        if n < 0 { return "battery.100percent" }
        if UIDevice.current.batteryState == .charging { return "battery.100percent.bolt" }
        switch n {
        case ..<0.15: return "battery.0percent"
        case ..<0.4: return "battery.25percent"
        case ..<0.65: return "battery.50percent"
        case ..<0.9: return "battery.75percent"
        default: return "battery.100percent"
        }
    }
}

struct Relogio: View {
    static let formato: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "pt_BR")
        f.dateFormat = "EEE d 'de' MMM  HH:mm"
        return f
    }()

    var body: some View {
        TimelineView(.everyMinute) { c in
            Text(Relogio.formato.string(from: c.date).replacingOccurrences(of: ".", with: ""))
                .monospacedDigit()
                .lineLimit(1)
        }
    }
}

// MARK: - Dock

struct Dock: View {
    let mesa = Mesa.shared

    var body: some View {
        let tam = mesa.tamanhoIcone
        let itens = ItemDock.visiveis(largura: mesa.tamanho.width, icone: tam)
        VStack(spacing: 0) {
            Spacer(minLength: 0)
            HStack(alignment: .bottom, spacing: 8) {
                ForEach(Array(itens.enumerated()), id: \.element.id) { i, item in
                    IconeDock(item: item, tamanho: tam * mesa.escalaDock(i, de: itens.count))
                }
            }
            .padding(.horizontal, 9)
            .padding(.top, 7)
            .padding(.bottom, 4)
            .background(alignment: .bottom) {
                Color.clear
                    .frame(height: tam + 18)
                    .vidro(RoundedRectangle(cornerRadius: tam * 0.42, style: .continuous))
                    .shadow(color: .black.opacity(0.2), radius: 18, y: 6)
            }
            .padding(.bottom, 5)
        }
        .frame(width: mesa.tamanho.width, height: mesa.tamanho.height)
    }
}

enum ItemDock: Identifiable {
    case sistema(AppID), web(AppWeb)

    var id: String {
        switch self {
        case .sistema(let a): return a.rawValue
        case .web(let a): return a.chave
        }
    }

    var nome: String {
        switch self {
        case .sistema(let a): return a.nome
        case .web(let a): return a.nome
        }
    }

    /// Os do sistema e quantos instalados couberem; o resto fica nos ícones da mesa e na busca.
    @MainActor
    static func visiveis(largura: CGFloat, icone: CGFloat) -> [ItemDock] {
        let cabem = max(AppID.doSistema.count, Int((largura * 0.86) / (icone + 8)))
        return AppID.doSistema.map { .sistema($0) } + Loja.shared.instalados.prefix(cabem - AppID.doSistema.count).map { .web($0) }
    }
}

struct IconeDock: View {
    let item: ItemDock
    let tamanho: CGFloat
    let mesa = Mesa.shared

    var body: some View {
        let aberto = mesa.janelas.contains { $0.chaveDock == item.id }
        VStack(spacing: 3) {
            Group {
                switch item {
                case .sistema(let a): IconeApp(app: a, tamanho: tamanho)
                case .web(let a): IconeWeb(app: a, tamanho: tamanho)
                }
            }
                .offset(y: mesa.pulando == item.id ? -tamanho * 0.4 : 0)
            Circle()
                .fill(Color.primary.opacity(aberto ? 0.7 : 0))
                .frame(width: 4, height: 4)
        }
        .overlay(alignment: .top) {
            if mesa.modo == .cursor && mesa.hover == "dock-\(item.id)" {
                Text(item.nome)
                    .font(.system(size: 12, weight: .medium))
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4)
                    .vidro(Capsule(), grosso: true)
                    .fixedSize()
                    .offset(y: -32)
                    .transition(.opacity)
            }
        }
        .alvo("dock-\(item.id)", nivel: 60, mantemFoco: true, teste: "dock-\(item.id)", toque: {
            switch item {
            case .sistema(let a): mesa.clicaDock(a)
            case .web(let a): mesa.abreWeb(a)
            }
        }, direito: { p in
            if case .web(let a) = item { mesa.menuDoAppWeb(a, em: CGPoint(x: p.x, y: p.y - 130)) }
        })
    }
}

// MARK: - Marca

/// Monitor com uma janela e a Dock: a marca do DeskOS (mesmo desenho do ícone).
struct MarcaDeskOS: View {
    let tamanho: CGFloat

    var body: some View {
        let s = tamanho
        RoundedRectangle(cornerRadius: s * 0.225, style: .continuous)
            .fill(LinearGradient(colors: [Color(hex: 0x5684FF), Color(hex: 0x5C34E2)], startPoint: .top, endPoint: .bottom))
            .overlay {
                VStack(spacing: 0) {
                    RoundedRectangle(cornerRadius: s * 0.06, style: .continuous)
                        .fill(.white)
                        .frame(width: s * 0.62, height: s * 0.42)
                        .overlay {
                            RoundedRectangle(cornerRadius: s * 0.035, style: .continuous)
                                .fill(LinearGradient(colors: [Color(hex: 0x28388C), Color(hex: 0x7846D2)], startPoint: .top, endPoint: .bottom))
                                .padding(s * 0.03)
                                .overlay(alignment: .topLeading) {
                                    RoundedRectangle(cornerRadius: s * 0.02).fill(.white.opacity(0.92))
                                        .frame(width: s * 0.3, height: s * 0.17)
                                        .offset(x: s * 0.09, y: s * 0.09)
                                }
                                .overlay(alignment: .bottom) {
                                    Capsule().fill(.white.opacity(0.5)).frame(width: s * 0.22, height: s * 0.04).offset(y: -s * 0.05)
                                }
                        }
                    Rectangle().fill(.white.opacity(0.92)).frame(width: s * 0.1, height: s * 0.07)
                    Capsule().fill(.white).frame(width: s * 0.24, height: s * 0.03)
                }
                .offset(y: s * 0.02)
            }
            .frame(width: s, height: s)
    }
}

struct MarcaMini: View {
    var body: some View {
        VStack(spacing: 1.2) {
            RoundedRectangle(cornerRadius: 2.2, style: .continuous)
                .strokeBorder(lineWidth: 1.6)
                .overlay(alignment: .bottom) { Capsule().frame(width: 5, height: 1.6).padding(.bottom, 2.4) }
            Capsule().frame(width: 6, height: 1.6)
        }
    }
}

// MARK: - Cursor

struct Cursor: View {
    let mesa = Mesa.shared

    var body: some View {
        Group {
            switch mesa.formaCursor {
            case .seta:
                Seta()
            case .texto:
                Image(systemName: "character.cursor.ibeam")
                    .font(.system(size: 20, weight: .regular))
                    .foregroundStyle(mesa.esquema == .dark ? Color.white : Color.black)
                    .shadow(color: .black.opacity(0.4), radius: 1)
                    .offset(x: -8, y: -11)
            case .redimensiona:
                Image(systemName: "arrow.up.left.and.arrow.down.right")
                    .font(.system(size: 16, weight: .bold))
                    .foregroundStyle(.black)
                    .shadow(color: .white, radius: 1.2)
                    .offset(x: -9, y: -9)
            }
        }
        .scaleEffect(mesa.pressionado ? 0.86 : 1, anchor: .topLeading)
        .animation(.spring(response: 0.18, dampingFraction: 0.7), value: mesa.pressionado)
        .offset(x: mesa.cursor.x, y: mesa.cursor.y)
        .allowsHitTesting(false)
    }
}

struct Seta: View {
    var body: some View {
        let forma = FormaSeta()
        forma
            .fill(Color.black)
            .overlay { forma.stroke(Color.white, style: StrokeStyle(lineWidth: 1.4, lineJoin: .round)) }
            .frame(width: 15, height: 23)
            .shadow(color: .black.opacity(0.35), radius: 2, y: 1.5)
    }
}

struct FormaSeta: Shape {
    func path(in r: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: 1, y: 1))
        p.addLine(to: CGPoint(x: 1, y: 18.5))
        p.addLine(to: CGPoint(x: 5.2, y: 14.6))
        p.addLine(to: CGPoint(x: 8.2, y: 21.4))
        p.addLine(to: CGPoint(x: 11.2, y: 20.1))
        p.addLine(to: CGPoint(x: 8.3, y: 13.5))
        p.addLine(to: CGPoint(x: 14, y: 13.5))
        p.closeSubpath()
        return p
    }
}

// MARK: - Menus

struct CamadaMenus: View {
    let mesa = Mesa.shared

    var body: some View {
        if let m = mesa.menu {
            ZStack(alignment: .topLeading) {
                Color.clear
                    .frame(width: mesa.tamanho.width, height: mesa.tamanho.height)
                    .alvo("menu-fora", nivel: 100, mantemFoco: true, toque: { mesa.menu = nil }, direito: { _ in mesa.menu = nil })
                PainelMenu(menu: m)
                    .fixedSize()
                    .offset(x: min(m.origem.x, max(0, mesa.tamanho.width - 270)),
                            y: min(m.origem.y, max(Metrica.barra, mesa.tamanho.height - CGFloat(m.itens.count) * 25 - 20)))
                    .transition(.opacity)
                    .id(m.id + "\(m.origem.x)")
            }
        }
    }
}

struct PainelMenu: View {
    let menu: MenuAberto

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(menu.itens) { item in
                if item.separador {
                    Rectangle().fill(Color.primary.opacity(0.12)).frame(height: 1).padding(.vertical, 4).padding(.horizontal, 10)
                } else {
                    LinhaMenu(item: item)
                }
            }
        }
        .padding(5)
        .frame(minWidth: 230, alignment: .leading)
        .vidro(RoundedRectangle(cornerRadius: 14, style: .continuous), grosso: true)
        .shadow(color: .black.opacity(0.22), radius: 22, y: 10)
    }
}

struct LinhaMenu: View {
    let item: ItemMenu
    let mesa = Mesa.shared

    var body: some View {
        let id = "menu-\(item.id)"
        let sobre = mesa.hover == id && item.ativo
        HStack(spacing: 6) {
            if item.marcado {
                Image(systemName: "checkmark")
                    .font(.system(size: 11, weight: .bold))
                    .frame(width: 16)
            } else {
                Image(systemName: item.simboloMenu ?? "circle")
                    .font(.system(size: 12, weight: .regular))
                    .symbolRenderingMode(.hierarchical)
                    .frame(width: 16)
                    .opacity(item.simboloMenu == nil ? 0 : 1)
            }
            Text(item.titulo)
            Spacer(minLength: 28)
            if let atalho = item.atalho {
                Text(atalho).foregroundStyle(sobre ? Color.white.opacity(0.85) : Color.secondary)
            }
        }
        .font(.system(size: 13))
        .foregroundStyle(sobre ? Color.white : (item.ativo ? Color.primary : Color.secondary))
        .padding(.horizontal, 8)
        .frame(height: 24)
        .background(RoundedRectangle(cornerRadius: 5, style: .continuous).fill(Color.accentColor.opacity(sobre ? 1 : 0)))
        .alvo(id, nivel: 110, mantemFoco: true, teste: "menu-\(item.titulo)", toque: { mesa.executa(item) })
    }
}

// MARK: - Busca

struct PainelBusca: View {
    let mesa = Mesa.shared

    var body: some View {
        let lista = mesa.resultados
        ZStack(alignment: .top) {
            Color.black.opacity(0.12)
                .frame(width: mesa.tamanho.width, height: mesa.tamanho.height)
                .alvo("busca-fora", nivel: 200, mantemFoco: true, toque: { mesa.fechaBusca() })
            VStack(spacing: 0) {
                HStack(spacing: 12) {
                    Image(systemName: "magnifyingglass")
                        .font(.system(size: 21, weight: .medium))
                        .foregroundStyle(.secondary)
                    TextoComCursor(texto: mesa.busca, dica: "Buscar apps, notas ou na web", tamanho: 21, focado: mesa.foco == .busca)
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, 18)
                .frame(height: 54)
                if !lista.isEmpty {
                    Rectangle().fill(Color.primary.opacity(0.1)).frame(height: 1)
                    VStack(spacing: 2) {
                        ForEach(Array(lista.prefix(7).enumerated()), id: \.element.id) { i, r in
                            LinhaResultado(resultado: r, escolhido: i == mesa.buscaIndice)
                        }
                    }
                    .padding(7)
                }
            }
            .frame(width: min(620, mesa.tamanho.width * 0.8))
            .vidro(RoundedRectangle(cornerRadius: 22, style: .continuous), grosso: true)
            .shadow(color: .black.opacity(0.3), radius: 40, y: 18)
            .alvo("busca-painel", nivel: 205, cursor: .texto, campo: true, toque: { mesa.foco = .busca })
            .padding(.top, mesa.modo == .cursor ? mesa.tamanho.height * 0.18 : Metrica.barra + 10)
        }
        .frame(width: mesa.tamanho.width, height: mesa.tamanho.height, alignment: .top)
    }
}

struct LinhaResultado: View {
    let resultado: ResultadoBusca
    let escolhido: Bool
    let mesa = Mesa.shared

    var body: some View {
        let id = "busca-\(resultado.id)"
        let marcado = escolhido || mesa.hover == id
        HStack(spacing: 12) {
            if let web = resultado.web {
                IconeWeb(app: web, tamanho: 28)
            } else if let app = resultado.app {
                IconeApp(app: app, tamanho: 28)
            } else {
                Image(systemName: resultado.simbolo)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(marcado ? Color.white : Color.accentColor)
                    .frame(width: 28, height: 28)
            }
            Text(resultado.titulo).font(.system(size: 15, weight: .medium)).lineLimit(1)
            Spacer(minLength: 8)
            Text(resultado.detalhe).font(.system(size: 12)).foregroundStyle(marcado ? Color.white.opacity(0.8) : Color.secondary)
        }
        .foregroundStyle(marcado ? Color.white : Color.primary)
        .padding(.horizontal, 10)
        .frame(height: 40)
        .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(Color.accentColor.opacity(marcado ? 1 : 0)))
        .alvo(id, nivel: 210, mantemFoco: true, teste: id, toque: { mesa.executa(resultado) })
    }
}

// MARK: - Avisos

struct Avisos: View {
    let mesa = Mesa.shared

    var body: some View {
        VStack(alignment: .trailing, spacing: 10) {
            ForEach(mesa.avisos) { a in
                CartaoAviso(aviso: a)
                    .transition(.move(edge: .trailing).combined(with: .opacity))
            }
        }
        .padding(.top, Metrica.barra + 10)
        .padding(.trailing, 12 + mesa.recuoDireito)
        .frame(width: mesa.tamanho.width, height: mesa.tamanho.height, alignment: .topTrailing)
    }
}

struct CartaoAviso: View {
    let aviso: Aviso
    let mesa = Mesa.shared

    var body: some View {
        HStack(alignment: .top, spacing: 11) {
            MarcaDeskOS(tamanho: 34)
            VStack(alignment: .leading, spacing: 2) {
                HStack {
                    Text(aviso.titulo).font(.system(size: 13, weight: .semibold))
                    Spacer(minLength: 6)
                    Image(systemName: aviso.simbolo).font(.system(size: 12)).foregroundStyle(.secondary)
                }
                Text(aviso.texto).font(.system(size: 12)).foregroundStyle(.secondary).lineLimit(2)
            }
        }
        .padding(11)
        .frame(width: 320, alignment: .leading)
        .vidro(RoundedRectangle(cornerRadius: 20, style: .continuous), grosso: true)
        .shadow(color: .black.opacity(0.22), radius: 18, y: 8)
        .alvo("aviso-\(aviso.id)", nivel: 150, mantemFoco: true, toque: {
            withAnimation(.easeOut(duration: 0.25)) { mesa.avisos.removeAll { $0.id == aviso.id } }
        })
    }
}

// MARK: - Texto com cursor piscando

struct TextoComCursor: View {
    let texto: String
    let dica: String
    var selecionado = false
    var tamanho: CGFloat = 13
    var focado = true
    var centro = false

    var body: some View {
        HStack(spacing: 1) {
            if texto.isEmpty {
                if focado { Caret(altura: tamanho + 4) }
                Text(dica).foregroundStyle(.secondary).lineLimit(1)
            } else {
                Text(texto)
                    .lineLimit(1)
                    .truncationMode(.head)
                    .padding(.horizontal, selecionado ? 2 : 0)
                    .background(RoundedRectangle(cornerRadius: 3).fill(Color.accentColor.opacity(selecionado && focado ? 0.32 : 0)))
                if focado && !selecionado { Caret(altura: tamanho + 4) }
            }
        }
        .font(.system(size: tamanho))
    }
}

struct Caret: View {
    var altura: CGFloat = 17

    var body: some View {
        TimelineView(.periodic(from: .now, by: 0.5)) { c in
            let aceso = Int(c.date.timeIntervalSinceReferenceDate * 2) % 2 == 0
            RoundedRectangle(cornerRadius: 1)
                .fill(Color.accentColor)
                .frame(width: 2, height: altura)
                .opacity(aceso ? 1 : 0)
        }
    }
}
