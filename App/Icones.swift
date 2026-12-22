import SwiftUI

/// Ícones dos apps do DeskOS: desenho próprio, vetorial, no formato squircle com
/// degradê, brilho no topo, borda de luz e sombra suave.
struct IconeApp: View {
    let app: AppID
    let tamanho: CGFloat

    var body: some View {
        let s = tamanho
        let forma = RoundedRectangle(cornerRadius: s * 0.225, style: .continuous)
        ZStack {
            forma.fill(LinearGradient(colors: app.cores, startPoint: .top, endPoint: .bottom))
            arte(s)
            // brilho do topo, como vidro
            forma.fill(LinearGradient(colors: [.white.opacity(0.26), .white.opacity(0)], startPoint: .top, endPoint: UnitPoint(x: 0.5, y: 0.5)))
                .allowsHitTesting(false)
            // borda interna de vidro: luz que entra pela beirada de cima
            forma.stroke(.white.opacity(0.5), lineWidth: s * 0.045)
                .blur(radius: s * 0.012)
                .mask(LinearGradient(colors: [.white, .clear], startPoint: .top, endPoint: UnitPoint(x: 0.5, y: 0.35)))
                .allowsHitTesting(false)
            forma.strokeBorder(LinearGradient(colors: [.white.opacity(0.5), .white.opacity(0.06), .black.opacity(0.12)],
                                              startPoint: .top, endPoint: .bottom),
                               lineWidth: max(0.5, s * 0.012))
        }
        .frame(width: s, height: s)
        .clipShape(forma)
        .drawingGroup()
        .shadow(color: .black.opacity(0.12), radius: s * 0.012, y: s * 0.01)
        .shadow(color: .black.opacity(0.24), radius: s * 0.07, y: s * 0.05)
    }

    @ViewBuilder
    private func arte(_ s: CGFloat) -> some View {
        switch app {
        case .navegador: ArteOrbe(s: s)
        case .arquivos: ArtePasta(s: s)
        case .notas: ArteNotas(s: s)
        case .calculadora: ArteCalculadora(s: s)
        case .loja: ArteLoja(s: s)
        case .ajustes: ArteAjustes(s: s)
        case .web: EmptyView()
        }
    }
}

// MARK: Navegador — esfera de vidro com um anel em órbita

private struct ArteOrbe: View {
    let s: CGFloat

    var body: some View {
        let d = s * 0.6
        let anel = LinearGradient(colors: [Color(hex: 0xFFC24A), Color(hex: 0xFF5E8A)], startPoint: .leading, endPoint: .trailing)
        ZStack {
            // brilho atrás da esfera
            Circle()
                .fill(RadialGradient(colors: [Color(hex: 0x4FC3FF).opacity(0.55), .clear], center: .center, startRadius: 0, endRadius: s * 0.48))
                .frame(width: s, height: s)
            // metade de trás do anel
            Ellipse()
                .trim(from: 0.5, to: 1)
                .stroke(anel, style: StrokeStyle(lineWidth: s * 0.032, lineCap: .round))
                .opacity(0.7)
                .frame(width: s * 0.86, height: s * 0.28)
                .rotationEffect(.degrees(-22))
            // esfera
            ZStack {
                Circle()
                    .fill(RadialGradient(colors: [Color(hex: 0x9BF0FF), Color(hex: 0x3A9BFF), Color(hex: 0x1640C4)],
                                         center: UnitPoint(x: 0.34, y: 0.28), startRadius: 0, endRadius: d * 0.78))
                Group {
                    Ellipse().stroke(.white.opacity(0.38), lineWidth: s * 0.014)
                        .frame(width: d * 0.46, height: d)
                    Ellipse().stroke(.white.opacity(0.3), lineWidth: s * 0.014)
                        .frame(width: d, height: d * 0.4)
                    Rectangle().fill(.white.opacity(0.3))
                        .frame(width: s * 0.014, height: d)
                }
                // reflexo
                Ellipse()
                    .fill(LinearGradient(colors: [.white.opacity(0.75), .white.opacity(0)], startPoint: .top, endPoint: .bottom))
                    .frame(width: d * 0.5, height: d * 0.28)
                    .offset(x: -d * 0.12, y: -d * 0.26)
            }
            .frame(width: d, height: d)
            .clipShape(Circle())
            .shadow(color: .black.opacity(0.35), radius: s * 0.04, y: s * 0.03)
            // metade da frente do anel
            Ellipse()
                .trim(from: 0, to: 0.5)
                .stroke(anel, style: StrokeStyle(lineWidth: s * 0.032, lineCap: .round))
                .frame(width: s * 0.86, height: s * 0.28)
                .rotationEffect(.degrees(-22))
            // uma estrela pequena
            Circle().fill(.white)
                .frame(width: s * 0.045, height: s * 0.045)
                .offset(x: s * 0.31, y: -s * 0.3)
                .shadow(color: .white, radius: s * 0.02)
        }
    }
}

// MARK: Arquivos — pasta com uma folha saindo

private struct ArtePasta: View {
    let s: CGFloat

    var body: some View {
        let azulFundo = Color(hex: 0x1D63D6)
        ZStack {
            RoundedRectangle(cornerRadius: s * 0.045, style: .continuous)
                .fill(azulFundo)
                .frame(width: s * 0.3, height: s * 0.14)
                .offset(x: -s * 0.2, y: -s * 0.2)
            RoundedRectangle(cornerRadius: s * 0.06, style: .continuous)
                .fill(azulFundo)
                .frame(width: s * 0.72, height: s * 0.5)
                .offset(y: s * 0.05)
            // folha
            RoundedRectangle(cornerRadius: s * 0.035, style: .continuous)
                .fill(LinearGradient(colors: [.white, Color(hex: 0xE9EEF6)], startPoint: .top, endPoint: .bottom))
                .frame(width: s * 0.58, height: s * 0.44)
                .overlay(alignment: .topLeading) {
                    VStack(alignment: .leading, spacing: s * 0.035) {
                        Capsule().fill(Color(hex: 0xB9C4D6)).frame(width: s * 0.34, height: s * 0.028)
                        Capsule().fill(Color(hex: 0xCFD7E4)).frame(width: s * 0.24, height: s * 0.028)
                    }
                    .padding(.leading, s * 0.07)
                    .padding(.top, s * 0.07)
                }
                .rotationEffect(.degrees(-4))
                .offset(y: -s * 0.05)
                .shadow(color: .black.opacity(0.15), radius: s * 0.015, y: s * 0.01)
            // frente da pasta
            RoundedRectangle(cornerRadius: s * 0.06, style: .continuous)
                .fill(LinearGradient(colors: [Color(hex: 0x66B8FF), Color(hex: 0x2A7FEF)], startPoint: .top, endPoint: .bottom))
                .overlay {
                    RoundedRectangle(cornerRadius: s * 0.06, style: .continuous)
                        .strokeBorder(LinearGradient(colors: [.white.opacity(0.6), .clear], startPoint: .top, endPoint: .center), lineWidth: s * 0.01)
                }
                .frame(width: s * 0.76, height: s * 0.36)
                .offset(y: s * 0.13)
                .shadow(color: Color(hex: 0x0B3C8C).opacity(0.35), radius: s * 0.03, y: -s * 0.005)
        }
    }
}

// MARK: Notas — cartão inclinado com um lápis

private struct ArteNotas: View {
    let s: CGFloat

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: s * 0.07, style: .continuous)
                .fill(LinearGradient(colors: [.white, Color(hex: 0xFFF6E2)], startPoint: .top, endPoint: .bottom))
                .frame(width: s * 0.54, height: s * 0.64)
                .overlay(alignment: .topLeading) {
                    VStack(alignment: .leading, spacing: s * 0.06) {
                        Capsule().fill(Color(hex: 0xF2A93B)).frame(width: s * 0.26, height: s * 0.04)
                        ForEach(0..<4, id: \.self) { i in
                            Capsule().fill(Color(hex: 0xD8D2C4))
                                .frame(width: s * (i == 3 ? 0.2 : 0.36), height: s * 0.026)
                        }
                    }
                    .padding(.leading, s * 0.075)
                    .padding(.top, s * 0.09)
                }
                .rotationEffect(.degrees(-7))
                .offset(x: -s * 0.06, y: s * 0.01)
                .shadow(color: Color(hex: 0x8A4B00).opacity(0.3), radius: s * 0.04, y: s * 0.025)
            Lapis(s: s)
                .rotationEffect(.degrees(32))
                .offset(x: s * 0.22, y: s * 0.02)
        }
    }
}

private struct Lapis: View {
    let s: CGFloat

    var body: some View {
        VStack(spacing: 0) {
            UnevenRoundedRectangle(topLeadingRadius: s * 0.035, topTrailingRadius: s * 0.035, style: .continuous)
                .fill(Color(hex: 0xFF8FA8))
                .frame(width: s * 0.11, height: s * 0.07)
            Rectangle()
                .fill(Color(hex: 0xC9CDD6))
                .frame(width: s * 0.11, height: s * 0.03)
            Rectangle()
                .fill(LinearGradient(colors: [Color(hex: 0x4D7CFF), Color(hex: 0x2F55E0), Color(hex: 0x2244C0)], startPoint: .leading, endPoint: .trailing))
                .frame(width: s * 0.11, height: s * 0.4)
            Triangulo()
                .fill(Color(hex: 0xF5D3A6))
                .frame(width: s * 0.11, height: s * 0.1)
                .overlay(alignment: .bottom) {
                    Triangulo().fill(Color(hex: 0x3A3A44)).frame(width: s * 0.036, height: s * 0.033)
                }
        }
        .shadow(color: .black.opacity(0.28), radius: s * 0.025, x: s * 0.01, y: s * 0.02)
    }
}

private struct Triangulo: Shape {
    func path(in r: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: r.minX, y: r.minY))
        p.addLine(to: CGPoint(x: r.maxX, y: r.minY))
        p.addLine(to: CGPoint(x: r.midX, y: r.maxY))
        p.closeSubpath()
        return p
    }
}

// MARK: Calculadora — quatro teclas

private struct ArteCalculadora: View {
    let s: CGFloat

    var body: some View {
        let k = s * 0.29, g = s * 0.055
        VStack(spacing: g) {
            HStack(spacing: g) {
                tecla(k, laranja: false) { Sinal(s: s, tipo: 0) }
                tecla(k, laranja: false) { Sinal(s: s, tipo: 1) }
            }
            HStack(spacing: g) {
                tecla(k, laranja: false) { Sinal(s: s, tipo: 2) }
                tecla(k, laranja: true) { Sinal(s: s, tipo: 3) }
            }
        }
    }

    private func tecla<C: View>(_ k: CGFloat, laranja: Bool, @ViewBuilder _ c: () -> C) -> some View {
        RoundedRectangle(cornerRadius: k * 0.3, style: .continuous)
            .fill(LinearGradient(colors: laranja ? [Color(hex: 0xFFBE4D), Color(hex: 0xFF8A00)] : [Color(hex: 0x76767F), Color(hex: 0x4A4A52)],
                                 startPoint: .top, endPoint: .bottom))
            .overlay {
                RoundedRectangle(cornerRadius: k * 0.3, style: .continuous)
                    .strokeBorder(LinearGradient(colors: [.white.opacity(0.35), .clear], startPoint: .top, endPoint: .center), lineWidth: s * 0.008)
            }
            .overlay { c() }
            .frame(width: k, height: k)
            .shadow(color: .black.opacity(0.4), radius: s * 0.015, y: s * 0.012)
    }
}

/// 0 mais, 1 menos, 2 vezes, 3 igual — feitos de traços, sem fonte.
private struct Sinal: View {
    let s: CGFloat
    let tipo: Int

    var body: some View {
        let w = s * 0.13, h = s * 0.03
        let traco = Capsule().fill(.white)
        switch tipo {
        case 0:
            ZStack {
                traco.frame(width: w, height: h)
                traco.frame(width: h, height: w)
            }
        case 1:
            traco.frame(width: w, height: h)
        case 2:
            ZStack {
                traco.frame(width: w, height: h)
                traco.frame(width: h, height: w)
            }
            .rotationEffect(.degrees(45))
        default:
            VStack(spacing: h * 1.1) {
                traco.frame(width: w, height: h)
                traco.frame(width: w, height: h)
            }
        }
    }
}

// MARK: Ajustes — três controles deslizantes

private struct ArteAjustes: View {
    let s: CGFloat

    var body: some View {
        let topo = -s * 0.27, base = s * 0.27
        let trilhos: [(x: CGFloat, y: CGFloat, cor: Color)] = [
            (-s * 0.2, -s * 0.08, Color(hex: 0x5FE3C3)),
            (0, s * 0.12, Color(hex: 0x7DB0FF)),
            (s * 0.2, -s * 0.15, Color(hex: 0xFF8FC0)),
        ]
        ZStack {
            ForEach(0..<trilhos.count, id: \.self) { i in
                let t = trilhos[i]
                Capsule().fill(.black.opacity(0.28))
                    .frame(width: s * 0.07, height: base - topo)
                    .offset(x: t.x)
                Capsule().fill(t.cor)
                    .frame(width: s * 0.07, height: base - t.y)
                    .offset(x: t.x, y: (t.y + base) / 2)
                Circle()
                    .fill(LinearGradient(colors: [.white, Color(hex: 0xDCE1EA)], startPoint: .top, endPoint: .bottom))
                    .frame(width: s * 0.17, height: s * 0.17)
                    .shadow(color: .black.opacity(0.35), radius: s * 0.02, y: s * 0.015)
                    .offset(x: t.x, y: t.y)
            }
        }
    }
}

// MARK: SF Symbols dos menus

extension ItemMenu {
    /// Símbolo ao lado do texto, escolhido pelo começo do título.
    var simboloMenu: String? {
        let t = titulo
        let mapa: [(String, String)] = [
            ("Sobre", "info.circle"),
            ("Voltar ao Início", "house"),
            ("Ajustes", "gearshape"),
            ("Buscar", "magnifyingglass"),
            ("Organizar", "rectangle.3.group"),
            ("Minimizar tudo", "dock.arrow.down.rectangle"),
            ("Minimizar", "minus.rectangle"),
            ("Fechar tudo", "xmark.square"),
            ("Fechar aba", "xmark"),
            ("Fechar janela", "xmark.rectangle"),
            ("Esconder", "eye.slash"),
            ("Encerrar", "power"),
            ("Nova aba", "plus.square.on.square"),
            ("Nova janela", "macwindow.badge.plus"),
            ("Nova nota", "square.and.pencil"),
            ("Abrir endereço", "link"),
            ("Recarregar", "arrow.clockwise"),
            ("Apagar", "trash"),
            ("Importar", "square.and.arrow.down"),
            ("Papel de parede", "photo"),
            ("Próxima janela", "macwindow.on.rectangle"),
            ("Tela cheia", "arrow.up.left.and.arrow.down.right"),
            ("Zoom", "plus.magnifyingglass"),
            ("Atalhos", "command"),
            ("Como ligar", "display"),
            ("Guia", "book"),
        ]
        return mapa.first { t.hasPrefix($0.0) }?.1
    }
}
