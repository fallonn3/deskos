import SwiftUI
import UIKit

struct VistaJanela: View {
    let janela: Janela
    let mesa = Mesa.shared
    @Environment(\.colorScheme) var esquema

    var body: some View {
        let q = mesa.quadroEfetivo(janela)
        let ativa = mesa.frente === janela
        let cheia = mesa.telaCheia == janela.id
        let raio: CGFloat = cheia ? 0 : Metrica.raio
        let forma = RoundedRectangle(cornerRadius: raio, style: .continuous)
        ConteudoJanela(janela: janela, ativa: ativa)
            .frame(width: max(q.width, 1), height: max(q.height, 1))
            .clipShape(forma)
            .vidro(forma, tom: Color(uiColor: .systemBackground).opacity(esquema == .dark ? 0.35 : 0.45), grosso: true)
            .overlay { forma.strokeBorder(Color.primary.opacity(esquema == .dark ? 0.2 : 0.1), lineWidth: 0.7) }
            .overlay(alignment: .bottomTrailing) {
                if janela.app.tamanhoFixo == nil && !janela.maximizada && !cheia {
                    AlcaRedimensionar(janela: janela)
                }
            }
            .alvo("\(janela.id)-janela", janela: janela.id, nivel: 10, mantemFoco: true)
            .shadow(color: .black.opacity(ativa ? 0.4 : 0.2), radius: ativa ? 30 : 14, x: 0, y: ativa ? 16 : 6)
            .scaleEffect(janela.minimizada ? 0.1 : 1)
            .opacity(janela.minimizada ? 0 : 1)
            .position(janela.minimizada ? mesa.pontoDoDock(janela.chaveDock) : CGPoint(x: q.midX, y: q.midY))
            .transition(.scale(scale: 0.9).combined(with: .opacity))
            .allowsHitTesting(!janela.minimizada)
    }
}

struct ConteudoJanela: View {
    let janela: Janela
    let ativa: Bool

    var body: some View {
        switch janela.app {
        case .navegador:
            if let n = janela.navegador { VistaNavegador(janela: janela, nav: n, ativa: ativa) }
        case .arquivos:
            if let e = janela.explorador { VistaArquivos(janela: janela, exp: e, ativa: ativa) }
        case .notas:
            VistaNotas(janela: janela, ativa: ativa)
        case .calculadora:
            if let c = janela.calculadora { VistaCalculadora(janela: janela, calc: c, ativa: ativa) }
        case .loja:
            VistaLoja(janela: janela, ativa: ativa)
        case .web:
            if let n = janela.navegador { VistaAppWeb(janela: janela, nav: n, ativa: ativa) }
        case .ajustes:
            VistaAjustes(janela: janela, ativa: ativa)
        }
    }
}

struct AlcaRedimensionar: View {
    let janela: Janela
    let mesa = Mesa.shared

    var body: some View {
        Color.clear
            .frame(width: 22, height: 22)
            .contentShape(Rectangle())
            .alvo("\(janela.id)-alca", janela: janela.id, nivel: 45, cursor: .redimensiona, mantemFoco: true,
                  arrasto: mesa.redimensiona(janela))
    }
}

/// Os três botões de janela: fechar, minimizar e zoom.
struct Semaforo: View {
    let janela: Janela
    let ativa: Bool
    let mesa = Mesa.shared

    var body: some View {
        let sobre = mesa.hover?.hasPrefix("\(janela.id)-sem") ?? false
        HStack(spacing: 0) {
            luz("fechar", cor: Color(hex: 0xFF5F57), simbolo: "xmark", sobre: sobre) { mesa.fecha(janela) }
            luz("minimizar", cor: Color(hex: 0xFEBC2E), simbolo: "minus", sobre: sobre) { mesa.minimiza(janela) }
            luz("zoom", cor: Color(hex: 0x28C840), simbolo: "arrow.up.left.and.arrow.down.right", sobre: sobre) { mesa.zoom(janela) }
        }
    }

    func luz(_ nome: String, cor: Color, simbolo: String, sobre: Bool, acao: @escaping () -> Void) -> some View {
        Circle()
            .fill(ativa || sobre ? cor : Color.gray.opacity(0.38))
            .overlay { Circle().strokeBorder(Color.black.opacity(0.12), lineWidth: 0.5) }
            .overlay {
                Image(systemName: simbolo)
                    .font(.system(size: 6.5, weight: .black))
                    .foregroundStyle(Color.black.opacity(0.55))
                    .opacity(sobre ? 1 : 0)
            }
            .frame(width: 12.5, height: 12.5)
            .frame(width: 20, height: 28)
            .contentShape(Rectangle())
            .alvo("\(janela.id)-sem-\(nome)", janela: janela.id, nivel: 40, mantemFoco: true, teste: "\(nome)-\(janela.app.rawValue)", toque: acao)
    }
}

/// Barra de título comum: arrasta a janela, dois cliques dão zoom.
struct BarraTitulo<Extra: View>: View {
    let janela: Janela
    let ativa: Bool
    let titulo: String
    let extra: Extra
    let mesa = Mesa.shared

    init(janela: Janela, ativa: Bool, titulo: String, @ViewBuilder extra: () -> Extra) {
        self.janela = janela
        self.ativa = ativa
        self.titulo = titulo
        self.extra = extra()
    }

    var body: some View {
        ZStack {
            Text(titulo)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(ativa ? Color.primary : Color.secondary)
                .lineLimit(1)
                .padding(.horizontal, 90)
                .accessibilityIdentifier("titulo-\(janela.app.rawValue)")
            HStack(spacing: 6) {
                Semaforo(janela: janela, ativa: ativa)
                Spacer(minLength: 0)
                extra
            }
            .padding(.horizontal, 10)
        }
        .frame(height: 40)
        .frame(maxWidth: .infinity)
        .overlay(alignment: .bottom) { Rectangle().fill(Color.primary.opacity(0.1)).frame(height: 0.5) }
        .alvo("\(janela.id)-titulo", janela: janela.id, nivel: 20, mantemFoco: true,
              duplo: { mesa.zoom(janela) }, arrasto: mesa.arrastoJanela(janela))
    }
}

struct BotaoBarra: View {
    let simbolo: String
    let id: String
    let janela: UUID
    var ativo = true
    var teste: String? = nil
    var acao: () -> Void
    let mesa = Mesa.shared

    var body: some View {
        let sobre = mesa.hover == id && ativo
        Image(systemName: simbolo)
            .font(.system(size: 14, weight: .semibold))
            .foregroundStyle(ativo ? Color.primary.opacity(0.72) : Color.secondary.opacity(0.35))
            .frame(width: 30, height: 28)
            .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(Color.primary.opacity(sobre ? 0.09 : 0)))
            .contentShape(Rectangle())
            .alvo(id, janela: janela, nivel: 30, mantemFoco: true, teste: teste, toque: { if ativo { acao() } })
    }
}

// MARK: - Navegador

struct VistaNavegador: View {
    let janela: Janela
    let nav: Navegador
    let ativa: Bool

    var body: some View {
        let aba = nav.atual
        VStack(spacing: 0) {
            BarraNavegador(janela: janela, nav: nav, ativa: ativa)
            if nav.abas.count > 1 {
                FaixaAbas(janela: janela, nav: nav)
                    .transition(.move(edge: .top).combined(with: .opacity))
            }
            Rectangle().fill(Color.primary.opacity(0.12)).frame(height: 0.5)
            ZStack {
                if aba.inicio {
                    PaginaInicial(janela: janela, nav: nav)
                } else {
                    HospedeWeb(aba: aba)
                        .id(aba.id)
                        .alvo("\(janela.id)-web", janela: janela.id, nivel: 15, web: aba)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }
}

struct BarraNavegador: View {
    let janela: Janela
    let nav: Navegador
    let ativa: Bool
    let mesa = Mesa.shared

    var body: some View {
        let aba = nav.atual
        HStack(spacing: 4) {
            Semaforo(janela: janela, ativa: ativa)
            Spacer().frame(width: 6)
            BotaoBarra(simbolo: "chevron.left", id: "\(janela.id)-voltar", janela: janela.id, ativo: aba.podeVoltar) { aba.web.goBack() }
            BotaoBarra(simbolo: "chevron.right", id: "\(janela.id)-avancar", janela: janela.id, ativo: aba.podeAvancar) { aba.web.goForward() }
            Spacer(minLength: 8)
            CampoEndereco(janela: janela, nav: nav)
                .frame(maxWidth: 620)
            Spacer(minLength: 8)
            BotaoBarra(simbolo: "plus", id: "\(janela.id)-novaaba", janela: janela.id, teste: "nova-aba") {
                withAnimation(.spring(response: 0.3, dampingFraction: 0.86)) { nav.novaAba() }
                mesa.focaEndereco(janela)
            }
        }
        .padding(.horizontal, 10)
        .frame(height: 46)
        .frame(maxWidth: .infinity)
        .alvo("\(janela.id)-titulo", janela: janela.id, nivel: 20, mantemFoco: true,
              duplo: { mesa.zoom(janela) }, arrasto: mesa.arrastoJanela(janela))
    }
}

struct CampoEndereco: View {
    let janela: Janela
    let nav: Navegador
    let mesa = Mesa.shared

    var body: some View {
        let editando = mesa.foco == .endereco(janela.id)
        let aba = nav.atual
        HStack(spacing: 6) {
            if editando {
                Image(systemName: "magnifyingglass").font(.system(size: 12, weight: .semibold)).foregroundStyle(.secondary)
                TextoComCursor(texto: nav.endereco, dica: "Pesquise ou digite um endereço", selecionado: nav.selecionado)
                Spacer(minLength: 0)
            } else {
                Spacer(minLength: 0)
                if aba.url?.scheme == "https" {
                    Image(systemName: "lock.fill").font(.system(size: 10)).foregroundStyle(.secondary)
                }
                Text(aba.inicio ? "Pesquise ou digite um endereço" : aba.host)
                    .font(.system(size: 13))
                    .foregroundStyle(aba.inicio ? Color.secondary : Color.primary)
                    .lineLimit(1)
                Spacer(minLength: 0)
                if !aba.inicio {
                    Image(systemName: aba.carregando ? "xmark" : "arrow.clockwise")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(.secondary)
                        .frame(width: 22, height: 22)
                        .contentShape(Rectangle())
                        .alvo("\(janela.id)-recarregar", janela: janela.id, nivel: 40, mantemFoco: true, toque: {
                            if aba.carregando { aba.web.stopLoading() } else { aba.web.reload() }
                        })
                }
            }
        }
        .padding(.horizontal, 10)
        .frame(height: 30)
        .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Color.primary.opacity(editando ? 0.03 : 0.07)))
        .overlay {
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .strokeBorder(Color.accentColor.opacity(editando ? 0.75 : 0), lineWidth: 2.5)
        }
        .overlay(alignment: .bottom) {
            if aba.carregando && !editando {
                GeometryReader { g in
                    Capsule().fill(Color.accentColor).frame(width: g.size.width * max(0.05, aba.progresso), height: 2)
                }
                .frame(height: 2)
                .padding(.horizontal, 6)
                .animation(.easeOut(duration: 0.2), value: aba.progresso)
            }
        }
        .alvo("\(janela.id)-endereco", janela: janela.id, nivel: 30, cursor: .texto, campo: true, teste: "endereco",
              toque: { if !editando { mesa.focaEndereco(janela) } else if nav.selecionado { nav.selecionado = false } })
    }
}

struct FaixaAbas: View {
    let janela: Janela
    let nav: Navegador
    let mesa = Mesa.shared

    var body: some View {
        HStack(spacing: 1) {
            ForEach(nav.abas) { aba in
                let atual = aba.id == nav.atualID
                let idAba = "\(janela.id)-aba-\(aba.id)"
                HStack(spacing: 6) {
                    Image(systemName: "xmark")
                        .font(.system(size: 9, weight: .bold))
                        .foregroundStyle(.secondary)
                        .frame(width: 18, height: 18)
                        .background(Circle().fill(Color.primary.opacity(mesa.hover == idAba + "-x" ? 0.12 : 0)))
                        .opacity(atual || mesa.hover?.hasPrefix(idAba) == true ? 1 : 0)
                        .alvo(idAba + "-x", janela: janela.id, nivel: 40, mantemFoco: true, toque: {
                            withAnimation(.spring(response: 0.3, dampingFraction: 0.86)) { nav.fecha(aba) }
                        })
                    Text(aba.inicio ? "Nova aba" : aba.titulo)
                        .font(.system(size: 12, weight: atual ? .medium : .regular))
                        .foregroundStyle(atual ? Color.primary : Color.secondary)
                        .lineLimit(1)
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, 6)
                .frame(maxWidth: .infinity)
                .frame(height: 28)
                .background(atual ? Color(uiColor: .systemBackground) : Color.primary.opacity(0.04))
                .alvo(idAba, janela: janela.id, nivel: 30, mantemFoco: true, toque: { nav.escolhe(aba) })
            }
        }
        .background(Color.primary.opacity(0.08))
    }
}

struct Favorito: Identifiable {
    let nome: String
    let endereco: String
    let simbolo: String?
    let letra: String
    let cores: [Color]
    var id: String { nome }

    static let todos: [Favorito] = [
        Favorito(nome: "Google", endereco: "https://www.google.com", simbolo: nil, letra: "G", cores: [Color(hex: 0x5A9BFF), Color(hex: 0x2563EB)]),
        Favorito(nome: "YouTube", endereco: "https://www.youtube.com", simbolo: "play.fill", letra: "", cores: [Color(hex: 0xFF5A5A), Color(hex: 0xD71920)]),
        Favorito(nome: "Wikipédia", endereco: "https://pt.wikipedia.org", simbolo: nil, letra: "W", cores: [Color(hex: 0x8D939E), Color(hex: 0x4B515C)]),
        Favorito(nome: "GitHub", endereco: "https://github.com", simbolo: "chevron.left.forwardslash.chevron.right", letra: "", cores: [Color(hex: 0x3A3F47), Color(hex: 0x15181C)]),
        Favorito(nome: "ChatGPT", endereco: "https://chatgpt.com", simbolo: "sparkles", letra: "", cores: [Color(hex: 0x2BC4A0), Color(hex: 0x0E8C6E)]),
        Favorito(nome: "Gmail", endereco: "https://mail.google.com", simbolo: "envelope.fill", letra: "", cores: [Color(hex: 0xFF7A6B), Color(hex: 0xE2453C)]),
        Favorito(nome: "Netflix", endereco: "https://www.netflix.com", simbolo: nil, letra: "N", cores: [Color(hex: 0x3A0A0D), Color(hex: 0x141414)]),
        Favorito(nome: "Mapas", endereco: "https://www.google.com/maps", simbolo: "map.fill", letra: "", cores: [Color(hex: 0x5AD67D), Color(hex: 0x23A455)]),
    ]
}

struct PaginaInicial: View {
    let janela: Janela
    let nav: Navegador
    let mesa = Mesa.shared

    var body: some View {
        let colunas = Array(repeating: GridItem(.flexible(), spacing: 14), count: 4)
        Rolavel(id: "\(janela.id)-inicio", janela: janela.id) {
            VStack(spacing: 22) {
                HStack(spacing: 10) {
                    Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                    Text("Pesquise ou digite um endereço").foregroundStyle(.secondary)
                    Spacer()
                }
                .font(.system(size: 15))
                .padding(.horizontal, 16)
                .frame(height: 44)
                .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color.primary.opacity(0.06)))
                .frame(maxWidth: 560)
                .alvo("\(janela.id)-busca-inicio", janela: janela.id, nivel: 30, cursor: .texto, campo: true, teste: "busca-inicio",
                      toque: { mesa.focaEndereco(janela) })
                Text("Favoritos")
                    .font(.system(size: 20, weight: .bold))
                    .frame(maxWidth: 560, alignment: .leading)
                LazyVGrid(columns: colunas, spacing: 18) {
                    ForEach(Favorito.todos) { f in
                        BlocoFavorito(favorito: f, janela: janela, nav: nav)
                    }
                }
                .frame(maxWidth: 560)
                Text("⌘L foca o endereço · ⌘T abre uma aba nova")
                    .font(.system(size: 12))
                    .foregroundStyle(.tertiary)
            }
            .padding(.horizontal, 24)
            .padding(.vertical, 26)
            .frame(maxWidth: .infinity)
        }
        .background(Color(uiColor: .systemBackground))
    }
}

struct BlocoFavorito: View {
    let favorito: Favorito
    let janela: Janela
    let nav: Navegador
    let mesa = Mesa.shared

    var body: some View {
        let id = "\(janela.id)-fav-\(favorito.nome)"
        let sobre = mesa.hover == id
        VStack(spacing: 7) {
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(LinearGradient(colors: favorito.cores, startPoint: .top, endPoint: .bottom))
                .overlay {
                    if let s = favorito.simbolo {
                        Image(systemName: s).font(.system(size: 22, weight: .semibold))
                    } else {
                        Text(favorito.letra).font(.system(size: 26, weight: .bold, design: .rounded))
                    }
                }
                .foregroundStyle(.white)
                .frame(width: 58, height: 58)
                .shadow(color: .black.opacity(0.15), radius: 4, y: 2)
                .scaleEffect(sobre ? 1.06 : 1)
                .animation(.spring(response: 0.25, dampingFraction: 0.7), value: sobre)
            Text(favorito.nome)
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity)
        .alvo(id, janela: janela.id, nivel: 30, mantemFoco: true, teste: "favorito-\(favorito.nome)", toque: {
            if let u = URL(string: favorito.endereco) { nav.atual.carrega(u) }
        })
    }
}

// MARK: - Arquivos

struct VistaArquivos: View {
    let janela: Janela
    let exp: Explorador
    let ativa: Bool
    let mesa = Mesa.shared

    var body: some View {
        HStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 2) {
                HStack {
                    Semaforo(janela: janela, ativa: ativa)
                    Spacer()
                }
                .padding(.horizontal, 10)
                .frame(height: 46)
                .alvo("\(janela.id)-titulo-lateral", janela: janela.id, nivel: 20, mantemFoco: true,
                      duplo: { mesa.zoom(janela) }, arrasto: mesa.arrastoJanela(janela))
                Text("Locais")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 16)
                    .padding(.bottom, 2)
                ForEach(Local.allCases) { l in
                    LinhaLateral(id: "\(janela.id)-local-\(l.rawValue)", janela: janela.id, titulo: l.rawValue, simbolo: l.simbolo,
                                 escolhido: exp.local == l && exp.pasta == nil) { exp.escolhe(l) }
                }
                Spacer(minLength: 0)
                LinhaLateral(id: "\(janela.id)-importar", janela: janela.id, titulo: "Importar do iPhone", simbolo: "square.and.arrow.down",
                             escolhido: false) { mesa.importar() }
                    .padding(.bottom, 10)
            }
            .frame(width: 176)
            .frame(maxHeight: .infinity)
            Rectangle().fill(Color.primary.opacity(0.1)).frame(width: 0.5)
            VStack(spacing: 0) {
                HStack(spacing: 6) {
                    BotaoBarra(simbolo: "chevron.left", id: "\(janela.id)-subir", janela: janela.id, ativo: exp.pasta != nil) { exp.sobe() }
                    Text(exp.titulo)
                        .font(.system(size: 14, weight: .semibold))
                        .lineLimit(1)
                        .accessibilityIdentifier("titulo-arquivos")
                    Spacer(minLength: 0)
                    BotaoBarra(simbolo: "arrow.clockwise", id: "\(janela.id)-recarregar", janela: janela.id) { exp.recarrega() }
                }
                .padding(.horizontal, 10)
                .frame(height: 46)
                .background(.bar)
                .alvo("\(janela.id)-titulo", janela: janela.id, nivel: 20, mantemFoco: true,
                      duplo: { mesa.zoom(janela) }, arrasto: mesa.arrastoJanela(janela))
                Rectangle().fill(Color.primary.opacity(0.1)).frame(height: 0.5)
                if exp.itens.isEmpty {
                    VStack(spacing: 8) {
                        Image(systemName: "folder").font(.system(size: 34, weight: .light)).foregroundStyle(.tertiary)
                        Text("Pasta vazia").font(.system(size: 13)).foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    Rolavel(id: "\(janela.id)-grade", janela: janela.id, toque: { exp.selecionado = nil }) {
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 96), spacing: 8)], spacing: 12) {
                            ForEach(exp.itens) { item in
                                IconeArquivo(item: item, janela: janela, exp: exp)
                            }
                        }
                        .padding(14)
                    }
                }
                Rectangle().fill(Color.primary.opacity(0.1)).frame(height: 0.5)
                Text(exp.itens.count == 1 ? "1 item" : "\(exp.itens.count) itens")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity)
                    .frame(height: 24)
            }
            .background(Color(uiColor: .systemBackground))
        }
        .onChange(of: mesa.versaoArquivos) { exp.recarrega() }
    }
}

struct LinhaLateral: View {
    let id: String
    let janela: UUID
    let titulo: String
    let simbolo: String
    let escolhido: Bool
    var acao: () -> Void
    let mesa = Mesa.shared

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: simbolo)
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(Color.accentColor)
                .frame(width: 18)
            Text(titulo).font(.system(size: 13)).lineLimit(1)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 8)
        .frame(height: 28)
        .background(RoundedRectangle(cornerRadius: 6, style: .continuous)
            .fill(Color.primary.opacity(escolhido ? 0.12 : (mesa.hover == id ? 0.05 : 0))))
        .padding(.horizontal, 8)
        .alvo(id, janela: janela, nivel: 30, mantemFoco: true, teste: titulo, toque: acao)
    }
}

struct IconeArquivo: View {
    let item: ItemArquivo
    let janela: Janela
    let exp: Explorador

    var body: some View {
        let escolhido = exp.selecionado == item.url
        let icone = Arquivos.icone(item)
        VStack(spacing: 5) {
            ZStack {
                if let img = exp.miniaturas[item.url] {
                    Image(uiImage: img)
                        .resizable()
                        .scaledToFit()
                        .frame(maxWidth: 58, maxHeight: 50)
                        .clipShape(RoundedRectangle(cornerRadius: 4))
                        .shadow(color: .black.opacity(0.2), radius: 2, y: 1)
                } else {
                    Image(systemName: icone.0)
                        .font(.system(size: 40))
                        .foregroundStyle(icone.1)
                }
            }
            .frame(width: 68, height: 56)
            .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Color.primary.opacity(escolhido ? 0.1 : 0)))
            Text(item.nome)
                .font(.system(size: 11))
                .multilineTextAlignment(.center)
                .lineLimit(2)
                .foregroundStyle(escolhido ? Color.white : Color.primary)
                .padding(.horizontal, 5)
                .padding(.vertical, 1)
                .background(RoundedRectangle(cornerRadius: 4).fill(Color.accentColor.opacity(escolhido ? 1 : 0)))
        }
        .frame(width: 96)
        .alvo("\(janela.id)-item-\(item.nome)", janela: janela.id, nivel: 30, mantemFoco: true, teste: "arquivo-\(item.nome)",
              toque: { exp.selecionado = item.url }, duplo: { exp.abre(item) })
    }
}

// MARK: - Notas

struct VistaNotas: View {
    let janela: Janela
    let ativa: Bool
    let mesa = Mesa.shared

    var body: some View {
        let notas = mesa.notas
        let atual = notas.nota(janela.notaAtual)
        let focado = mesa.foco == .nota(janela.id)
        HStack(spacing: 0) {
            VStack(spacing: 0) {
                HStack(spacing: 4) {
                    Semaforo(janela: janela, ativa: ativa)
                    Spacer(minLength: 0)
                    BotaoBarra(simbolo: "square.and.pencil", id: "\(janela.id)-nova", janela: janela.id, teste: "nova-nota") {
                        mesa.novaNota(em: janela)
                        mesa.foco = .nota(janela.id)
                    }
                }
                .padding(.horizontal, 10)
                .frame(height: 46)
                .alvo("\(janela.id)-titulo-lateral", janela: janela.id, nivel: 20, mantemFoco: true,
                      duplo: { mesa.zoom(janela) }, arrasto: mesa.arrastoJanela(janela))
                Rolavel(id: "\(janela.id)-lista", janela: janela.id) {
                    VStack(spacing: 2) {
                        ForEach(notas.lista) { n in
                            LinhaNota(nota: n, janela: janela, escolhida: n.id == janela.notaAtual)
                        }
                    }
                    .padding(.horizontal, 8)
                    .padding(.bottom, 8)
                }
            }
            .frame(width: 214)
            Rectangle().fill(Color.primary.opacity(0.1)).frame(width: 0.5)
            VStack(spacing: 0) {
                HStack(spacing: 6) {
                    Spacer(minLength: 0)
                    Text(atual.map { $0.data.formatted(date: .abbreviated, time: .shortened) } ?? "")
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                    Spacer(minLength: 0)
                    BotaoBarra(simbolo: "trash", id: "\(janela.id)-apagar", janela: janela.id, ativo: atual != nil) {
                        if let id = janela.notaAtual {
                            if mesa.foco == .nota(janela.id) { mesa.foco = nil }
                            notas.apaga(id)
                            janela.notaAtual = notas.lista.first?.id
                        }
                    }
                }
                .padding(.horizontal, 10)
                .frame(height: 46)
                .alvo("\(janela.id)-titulo", janela: janela.id, nivel: 20, mantemFoco: true,
                      duplo: { mesa.zoom(janela) }, arrasto: mesa.arrastoJanela(janela))
                Rolavel(id: "\(janela.id)-editor", janela: janela.id, campo: true, segueFim: focado, toque: {
                    if janela.notaAtual == nil { mesa.novaNota(em: janela) }
                    mesa.foco = .nota(janela.id)
                }) {
                    TextoNota(texto: atual?.texto ?? "", focado: focado)
                        .padding(.horizontal, 22)
                        .padding(.vertical, 14)
                }
            }
            .background(Color(uiColor: .systemBackground))
        }
    }
}

struct LinhaNota: View {
    let nota: Notas.Nota
    let janela: Janela
    let escolhida: Bool
    let mesa = Mesa.shared

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(nota.titulo).font(.system(size: 13, weight: .semibold)).lineLimit(1)
            HStack(spacing: 6) {
                Text(nota.data.formatted(date: .numeric, time: .omitted))
                Text(nota.resumo).lineLimit(1)
            }
            .font(.system(size: 11))
            .foregroundStyle(escolhida ? Color.primary.opacity(0.7) : Color.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(escolhida ? Color(hex: 0xFFC22E).opacity(0.45) : Color.clear))
        .alvo("\(janela.id)-nota-\(nota.id)", janela: janela.id, nivel: 30, mantemFoco: true, toque: {
            janela.notaAtual = nota.id
            if case .nota? = mesa.foco { mesa.foco = nil }
        })
    }
}

struct TextoNota: View {
    let texto: String
    let focado: Bool

    var body: some View {
        TimelineView(.periodic(from: .now, by: 0.5)) { c in
            let aceso = focado && Int(c.date.timeIntervalSinceReferenceDate * 2) % 2 == 0
            Text(conteudo(aceso: aceso))
                .font(.system(size: 15))
                .lineSpacing(3)
                .frame(maxWidth: .infinity, alignment: .topLeading)
                .accessibilityIdentifier("nota-editor")
        }
    }

    func conteudo(aceso: Bool) -> AttributedString {
        var s = AttributedString(texto.isEmpty && !focado ? "Clique para escrever" : texto)
        if texto.isEmpty && !focado { s.foregroundColor = .secondary }
        var cursor = AttributedString("|")
        cursor.foregroundColor = aceso ? .accentColor : .clear
        s.append(cursor)
        return s
    }
}

// MARK: - Calculadora

struct VistaCalculadora: View {
    let janela: Janela
    let calc: Calculadora
    let ativa: Bool
    let mesa = Mesa.shared

    static let linhas: [[String]] = [
        ["AC", "±", "%", "÷"],
        ["7", "8", "9", "×"],
        ["4", "5", "6", "−"],
        ["1", "2", "3", "+"],
        ["0", ",", "="],
    ]

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Semaforo(janela: janela, ativa: ativa)
                Spacer()
            }
            .padding(.horizontal, 10)
            .frame(height: 32)
            .alvo("\(janela.id)-titulo", janela: janela.id, nivel: 20, mantemFoco: true, arrasto: mesa.arrastoJanela(janela))
            Spacer(minLength: 0)
            Text(calc.visor)
                .font(.system(size: 46, weight: .light))
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.35)
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity, alignment: .trailing)
                .padding(.horizontal, 16)
                .contentTransition(.numericText())
                .animation(.snappy(duration: 0.15), value: calc.visor)
                .accessibilityIdentifier("calc-visor")
            GeometryReader { g in
                let espaco: CGFloat = 7
                let w = (g.size.width - espaco * 3) / 4
                let h = (g.size.height - espaco * 4) / 5
                VStack(spacing: espaco) {
                    ForEach(VistaCalculadora.linhas, id: \.self) { linha in
                        HStack(spacing: espaco) {
                            ForEach(linha, id: \.self) { t in
                                TeclaCalc(t: t, calc: calc, janela: janela.id)
                                    .frame(width: t == "0" ? w * 2 + espaco : w, height: h)
                            }
                        }
                    }
                }
            }
            .padding(10)
            .frame(height: 252)
        }
        .background(Color(hex: 0x1E1E21))
        .environment(\.colorScheme, .dark)
    }
}

struct TeclaCalc: View {
    let t: String
    let calc: Calculadora
    let janela: UUID

    var body: some View {
        let operador = ["÷", "×", "−", "+", "="].contains(t)
        let funcao = ["AC", "±", "%"].contains(t)
        let pendente = calc.operacao == t && !calc.digitando
        let apertada = calc.ultimaTecla == t
        let rotulo = t == "AC" && calc.digitando ? "C" : t
        let fundo: Color = pendente ? .white : operador ? Color(hex: 0xFF9F0A) : funcao ? Color(hex: 0x5B5B60) : Color(hex: 0x37373B)
        RoundedRectangle(cornerRadius: 11, style: .continuous)
            .fill(fundo)
            .overlay { RoundedRectangle(cornerRadius: 11, style: .continuous).fill(Color.white.opacity(apertada ? 0.28 : 0)) }
            .overlay {
                Text(rotulo)
                    .font(.system(size: operador ? 23 : 19, weight: operador ? .medium : .regular))
                    .foregroundStyle(pendente ? Color(hex: 0xFF9F0A) : .white)
            }
            .scaleEffect(apertada ? 0.94 : 1)
            .animation(.spring(response: 0.18, dampingFraction: 0.6), value: apertada)
            .alvo("\(janela)-calc-\(t)", janela: janela, nivel: 30, mantemFoco: true, teste: "calc-\(t)", toque: {
                calc.tecla(rotulo)
                Haptica.leve()
            })
    }
}

// MARK: - Ajustes

struct VistaAjustes: View {
    let janela: Janela
    let ativa: Bool
    let mesa = Mesa.shared

    var body: some View {
        VStack(spacing: 0) {
            BarraTitulo(janela: janela, ativa: ativa, titulo: "Ajustes") { EmptyView() }
            Rolavel(id: "\(janela.id)-ajustes", janela: janela.id) {
                VStack(alignment: .leading, spacing: 22) {
                    HStack(spacing: 14) {
                        MarcaDeskOS(tamanho: 58)
                        VStack(alignment: .leading, spacing: 3) {
                            Text("DeskOS").font(.system(size: 20, weight: .bold))
                            Text("Versão 1.0 · \(mesa.telaExterna ?? "Tela do iPhone")")
                                .font(.system(size: 12))
                                .foregroundStyle(.secondary)
                        }
                    }
                    SecaoAjuste(titulo: "Aparência") {
                        Segmentado(janela: janela.id, opcoes: ["Automático", "Claro", "Escuro"], ids: ["auto", "claro", "escuro"], escolhido: mesa.aparencia) { i in
                            withAnimation(.easeInOut(duration: 0.3)) { mesa.aparencia = i }
                        }
                    }
                    SecaoAjuste(titulo: "Papel de parede") {
                        HStack(spacing: 12) {
                            ForEach(0..<Fundo.todos.count, id: \.self) { i in
                                MiniFundo(indice: i, janela: janela.id)
                            }
                        }
                    }
                    SecaoAjuste(titulo: "Trackpad e mouse") {
                        Deslizante(janela: janela.id, valor: mesa.velocidade, faixa: 0.5...2.5) { mesa.velocidade = $0 }
                    }
                    SecaoAjuste(titulo: "Navegador") {
                        LinhaChave(janela: janela.id, id: "bloqueio", titulo: "Bloquear anúncios e rastreadores", ligado: mesa.bloqueio) {
                            mesa.bloqueio.toggle()
                        }
                    }
                    SecaoAjuste(titulo: "Arquivos") {
                        HStack {
                            Text("Seus arquivos ficam na pasta DeskOS do app Arquivos do iPhone.")
                                .font(.system(size: 13))
                                .foregroundStyle(.secondary)
                            Spacer(minLength: 8)
                            BotaoTexto(janela: janela.id, id: "importar", titulo: "Importar…") { mesa.importar() }
                        }
                    }
                    SecaoAjuste(titulo: "Ajuda") {
                        HStack {
                            Text("Rever a apresentação do DeskOS.").font(.system(size: 13)).foregroundStyle(.secondary)
                            Spacer(minLength: 8)
                            BotaoTexto(janela: janela.id, id: "boasvindas", titulo: "Abrir") {
                                withAnimation(.easeInOut(duration: 0.35)) { mesa.viuBoasVindas = false }
                                mesa.atualizaOrientacao()
                            }
                        }
                    }
                }
                .padding(22)
            }
        }
        .background(Color(uiColor: .systemGroupedBackground))
    }
}

struct SecaoAjuste<Conteudo: View>: View {
    let titulo: String
    let conteudo: Conteudo

    init(titulo: String, @ViewBuilder conteudo: () -> Conteudo) {
        self.titulo = titulo
        self.conteudo = conteudo()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(titulo)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(.secondary)
                .padding(.leading, 4)
            conteudo
                .padding(14)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color(uiColor: .secondarySystemGroupedBackground)))
        }
    }
}

struct Segmentado: View {
    let janela: UUID
    let opcoes: [String]
    let ids: [String]
    let escolhido: Int
    var muda: (Int) -> Void

    var body: some View {
        HStack(spacing: 2) {
            ForEach(opcoes.indices, id: \.self) { i in
                Text(opcoes[i])
                    .font(.system(size: 13, weight: escolhido == i ? .semibold : .regular))
                    .frame(maxWidth: .infinity)
                    .frame(height: 28)
                    .background {
                        if escolhido == i {
                            RoundedRectangle(cornerRadius: 7, style: .continuous)
                                .fill(Color(uiColor: .systemBackground))
                                .shadow(color: .black.opacity(0.12), radius: 2, y: 1)
                        }
                    }
                    .alvo("\(janela)-seg-\(ids[i])", janela: janela, nivel: 30, mantemFoco: true, teste: "ajuste-\(ids[i])", toque: {
                        Haptica.selecao()
                        muda(i)
                    })
            }
        }
        .padding(2)
        .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(Color.primary.opacity(0.08)))
    }
}

struct MiniFundo: View {
    let indice: Int
    let janela: UUID
    let mesa = Mesa.shared

    var body: some View {
        let escolhido = mesa.fundo == indice
        VStack(spacing: 5) {
            PapelDeParede(indice: indice)
                .frame(width: 78, height: 50)
                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                .overlay {
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .strokeBorder(Color.accentColor, lineWidth: escolhido ? 2.5 : 0)
                        .padding(-4)
                }
            Text(Fundo.todos[indice].nome)
                .font(.system(size: 11, weight: escolhido ? .semibold : .regular))
                .foregroundStyle(escolhido ? Color.primary : Color.secondary)
        }
        .padding(.top, 4)
        .alvo("\(janela)-fundo-\(indice)", janela: janela, nivel: 30, mantemFoco: true, teste: "fundo-\(indice)", toque: {
            Haptica.selecao()
            withAnimation(.easeInOut(duration: 0.5)) { mesa.fundo = indice }
        })
    }
}

struct Deslizante: View {
    let janela: UUID
    let valor: Double
    let faixa: ClosedRange<Double>
    var muda: (Double) -> Void
    let mesa = Mesa.shared

    var body: some View {
        let id = "\(janela)-velocidade"
        VStack(spacing: 6) {
            GeometryReader { g in
                let fracao = (valor - faixa.lowerBound) / (faixa.upperBound - faixa.lowerBound)
                let x = CGFloat(fracao) * (g.size.width - 22)
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.primary.opacity(0.12)).frame(height: 5)
                    Capsule().fill(Color.accentColor).frame(width: x + 11, height: 5)
                    Circle()
                        .fill(.white)
                        .shadow(color: .black.opacity(0.25), radius: 2.5, y: 1)
                        .frame(width: 22, height: 22)
                        .offset(x: x)
                }
                .frame(height: 24)
                .contentShape(Rectangle())
                .alvo(id, janela: janela, nivel: 30, mantemFoco: true, arrasto: { fase, t in
                    let largura = max(1, (mesa.alvos[id]?.quadro.width ?? g.size.width) - 22)
                    let escala = (faixa.upperBound - faixa.lowerBound) / Double(largura)
                    switch fase {
                    case .comeca:
                        mesa.valorInicialArrasto = valor - Double(t.width) * escala
                    case .muda:
                        let v = mesa.valorInicialArrasto + Double(t.width) * escala
                        muda(min(max(faixa.lowerBound, v), faixa.upperBound))
                    case .termina:
                        Haptica.selecao()
                    }
                })
            }
            .frame(height: 24)
            HStack {
                Text("Lento")
                Spacer()
                Text("Rápido")
            }
            .font(.system(size: 11))
            .foregroundStyle(.secondary)
        }
    }
}

struct LinhaChave: View {
    let janela: UUID
    let id: String
    let titulo: String
    let ligado: Bool
    var muda: () -> Void

    var body: some View {
        HStack {
            Text(titulo).font(.system(size: 13))
            Spacer(minLength: 8)
            Capsule()
                .fill(ligado ? Color(hex: 0x34C759) : Color.primary.opacity(0.16))
                .frame(width: 44, height: 26)
                .overlay(alignment: ligado ? .trailing : .leading) {
                    Circle().fill(.white).shadow(color: .black.opacity(0.2), radius: 2, y: 1).padding(2.5)
                }
                .animation(.spring(response: 0.3, dampingFraction: 0.75), value: ligado)
                .alvo("\(janela)-chave-\(id)", janela: janela, nivel: 30, mantemFoco: true, teste: "chave-\(id)", toque: {
                    Haptica.selecao()
                    muda()
                })
        }
    }
}

struct BotaoTexto: View {
    let janela: UUID
    let id: String
    let titulo: String
    var acao: () -> Void
    let mesa = Mesa.shared

    var body: some View {
        let chave = "\(janela)-botao-\(id)"
        Text(titulo)
            .font(.system(size: 13, weight: .medium))
            .padding(.horizontal, 12)
            .frame(height: 28)
            .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(Color.primary.opacity(mesa.hover == chave ? 0.14 : 0.09)))
            .alvo(chave, janela: janela, nivel: 30, mantemFoco: true, teste: "botao-\(id)", toque: acao)
    }
}
