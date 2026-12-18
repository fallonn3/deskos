import SwiftUI

/// Liquid Glass: no iOS 26 usa o vidro do sistema; antes disso, material
/// com borda clara e reflexo no topo, para ficar com a mesma cara.
/// Na mesa transmitida para o navegador o vidro fica "leve" (sem desfoque):
/// desfocar a tela toda a cada quadro é o que mais pesa na captura.
extension View {
    func vidro<S: InsettableShape>(_ forma: S, tom: Color? = nil, grosso: Bool = false) -> some View {
        modifier(ModificadorVidro(forma: forma, tom: tom, grosso: grosso))
    }
}

private struct ChaveVidroLeve: EnvironmentKey {
    static let defaultValue = false
}

extension EnvironmentValues {
    /// Mesa desenhada para transmissão: vidro sem desfoque e sem cursor (o navegador desenha o cursor).
    var mesaTransmitida: Bool {
        get { self[ChaveVidroLeve.self] }
        set { self[ChaveVidroLeve.self] = newValue }
    }
}

struct ModificadorVidro<S: InsettableShape>: ViewModifier {
    let forma: S
    let tom: Color?
    let grosso: Bool
    @Environment(\.mesaTransmitida) private var leve

    func body(content: Content) -> some View {
        if leve {
            content.background { VidroLeve(forma: forma, tom: tom, grosso: grosso) }
        } else if #available(iOS 26.0, *) {
            content.glassEffect(tom.map { Glass.regular.tint($0) } ?? Glass.regular, in: forma)
        } else {
            content.background { VidroAntigo(forma: forma, tom: tom, grosso: grosso) }
        }
    }
}

/// Mesma cara do vidro, sem desfoque: cor quase opaca, reflexo e borda clara.
struct VidroLeve<S: InsettableShape>: View {
    let forma: S
    let tom: Color?
    let grosso: Bool
    @Environment(\.colorScheme) private var esquema

    var body: some View {
        let escuro = esquema == .dark
        ZStack {
            forma.fill(escuro ? Color(white: 0.15).opacity(grosso ? 0.94 : 0.86)
                              : Color(white: 0.985).opacity(grosso ? 0.95 : 0.84))
            if let tom { forma.fill(tom) }
            forma.fill(LinearGradient(colors: [.white.opacity(escuro ? 0.07 : 0.3), .clear], startPoint: .top, endPoint: .center))
            forma.strokeBorder(LinearGradient(colors: [.white.opacity(escuro ? 0.3 : 0.7), .white.opacity(0.08), .white.opacity(escuro ? 0.14 : 0.3)],
                                              startPoint: .top, endPoint: .bottom), lineWidth: 0.8)
        }
    }
}

struct VidroAntigo<S: InsettableShape>: View {
    let forma: S
    let tom: Color?
    let grosso: Bool

    var body: some View {
        ZStack {
            if grosso {
                forma.fill(.regularMaterial)
            } else {
                forma.fill(.ultraThinMaterial)
            }
            if let tom { forma.fill(tom) }
            forma.fill(LinearGradient(colors: [.white.opacity(0.16), .clear], startPoint: .top, endPoint: .center))
            forma.strokeBorder(LinearGradient(colors: [.white.opacity(0.55), .white.opacity(0.08), .white.opacity(0.22)],
                                              startPoint: .top, endPoint: .bottom), lineWidth: 0.8)
        }
    }
}
