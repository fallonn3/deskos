import SwiftUI

/// Apresentação na primeira vez, no jeito das telas de novidades da Apple.
struct BoasVindas: View {
    let mesa = Mesa.shared
    @State var apareceu = false

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(spacing: 0) {
                    MarcaDeskOS(tamanho: 96)
                        .shadow(color: Color(hex: 0x5C34E2).opacity(0.35), radius: 24, y: 12)
                        .scaleEffect(apareceu ? 1 : 0.6)
                        .opacity(apareceu ? 1 : 0)
                        .padding(.top, 52)
                    Text("Bem-vindo ao\nDeskOS")
                        .font(.system(size: 36, weight: .bold))
                        .multilineTextAlignment(.center)
                        .padding(.top, 24)
                        .opacity(apareceu ? 1 : 0)
                        .offset(y: apareceu ? 0 : 12)
                    VStack(alignment: .leading, spacing: 26) {
                        Recurso(simbolo: "display", cor: Color(hex: 0x3E7BFA), titulo: "Seu iPhone vira um computador",
                                texto: "Ligue num monitor, TV ou projetor e tenha janelas, Dock e um navegador de verdade.")
                        Recurso(simbolo: "cable.connector.horizontal", cor: Color(hex: 0x7A4DF0), titulo: "Com cabo ou sem fio",
                                texto: "Adaptador HDMI (na maioria dos iPhones) ou AirPlay, em Espelhar Tela. Ou pelo navegador, sem fio.")
                        Recurso(simbolo: "hand.point.up.left.fill", cor: Color(hex: 0xF0832B), titulo: "Trackpad e teclado na mão",
                                texto: "No monitor, o iPhone vira trackpad e teclado. Mouse e teclado Bluetooth também funcionam.")
                        Recurso(simbolo: "iphone.landscape", cor: Color(hex: 0x2BB673), titulo: "Sem monitor? Sem problema",
                                texto: "Gire o iPhone e use a área de trabalho direto na tela, com o dedo.")
                    }
                    .padding(.horizontal, 34)
                    .padding(.top, 40)
                    .opacity(apareceu ? 1 : 0)
                    .offset(y: apareceu ? 0 : 20)
                }
                .frame(maxWidth: .infinity)
            }
            .scrollBounceBehavior(.basedOnSize)
            Button {
                mesa.concluiBoasVindas()
            } label: {
                Text("Continuar")
                    .font(.system(size: 17, weight: .semibold))
                    .frame(maxWidth: .infinity)
                    .frame(height: 52)
            }
            .buttonStyle(.borderedProminent)
            .buttonBorderShape(.roundedRectangle(radius: 14))
            .tint(Color(hex: 0x4F6BFF))
            .padding(.horizontal, 24)
            .padding(.bottom, 12)
            .padding(.top, 8)
            .opacity(apareceu ? 1 : 0)
            .accessibilityIdentifier("Continuar")
        }
        .background(Color(uiColor: .systemBackground).ignoresSafeArea())
        .onAppear {
            withAnimation(.spring(response: 0.7, dampingFraction: 0.75).delay(0.1)) { apareceu = true }
        }
    }
}

struct Recurso: View {
    let simbolo: String
    let cor: Color
    let titulo: String
    let texto: String

    var body: some View {
        HStack(alignment: .top, spacing: 16) {
            Image(systemName: simbolo)
                .font(.system(size: 28, weight: .regular))
                .foregroundStyle(cor)
                .frame(width: 40)
            VStack(alignment: .leading, spacing: 3) {
                Text(titulo).font(.system(size: 16, weight: .semibold))
                Text(texto).font(.system(size: 15)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}
