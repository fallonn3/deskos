import SwiftUI

/// Liquid Glass: no iOS 26 usa o vidro do sistema; antes disso, material
/// com borda clara e reflexo no topo, para ficar com a mesma cara.
extension View {
    @ViewBuilder
    func vidro<S: InsettableShape>(_ forma: S, tom: Color? = nil, grosso: Bool = false) -> some View {
        if #available(iOS 26.0, *) {
            self.glassEffect(tom.map { Glass.regular.tint($0) } ?? Glass.regular, in: forma)
        } else {
            self.background { VidroAntigo(forma: forma, tom: tom, grosso: grosso) }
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
