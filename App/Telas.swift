import AVFoundation
import SwiftUI
import UIKit

/// Qual iPhone é este, para dizer a verdade sobre o cabo.
enum Aparelho {
    static let modelo: String = {
        if let simulado = ProcessInfo.processInfo.environment["SIMULATOR_MODEL_IDENTIFIER"] { return simulado }
        var u = utsname()
        uname(&u)
        return withUnsafeBytes(of: &u.machine) { String(decoding: $0.prefix { $0 != 0 }, as: UTF8.self) }
    }()

    /// iPhone16e: USB‑C, mas sem vídeo pelo cabo.
    static var e16: Bool { modelo == "iPhone17,5" }

    /// nil quando não dá para saber (modelo novo ou desconhecido).
    static var usbC: Bool? {
        guard modelo.hasPrefix("iPhone"), let virgula = modelo.firstIndex(of: ","),
              let maior = Int(modelo.dropFirst(6).prefix(upTo: virgula)) else { return nil }
        if maior >= 16 { return true }
        if modelo == "iPhone15,4" || modelo == "iPhone15,5" { return true } // iPhone 15 e 15 Plus
        return false
    }

    /// O que dizer sobre ligar por cabo neste iPhone.
    static var textoCabo: String {
        if e16 { return "Este iPhone 16e não passa vídeo pelo cabo USB‑C. Use o Espelhar Tela (AirPlay) ou o modo Sem fio." }
        switch usbC {
        case true?: return "Com cabo: use um adaptador USB‑C para HDMI (ou um cabo USB‑C com vídeo) ligado no monitor ou na TV."
        case false?: return "Com cabo: use o adaptador Lightning Digital AV da Apple, com um cabo HDMI até o monitor ou a TV."
        case nil: return "Com cabo: a maioria dos iPhones com USB‑C (15 em diante) passa vídeo por um adaptador USB‑C para HDMI, mas o 16e não. Com Lightning, use o adaptador Lightning Digital AV da Apple."
        }
    }

    /// Cabo serve neste iPhone?
    static var caboFunciona: Bool { !e16 }
}

/// Registro do que acontece com telas e som, para entender quando o monitor não aparece.
@MainActor
@Observable
final class DiagnosticoTelas {
    static let shared = DiagnosticoTelas()

    var linhas: [String] = []
    var telas = 1
    var cenaExterna = false
    var somAirPlay = false
    var som = ""
    @ObservationIgnored private var observando = false
    @ObservationIgnored private let hora: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "HH:mm:ss"
        return f
    }()

    func comeca() {
        guard !observando else { return }
        observando = true
        let nomes: [(Notification.Name, String)] = [
            (UIScreen.didConnectNotification, "tela ligada"),
            (UIScreen.didDisconnectNotification, "tela desligada"),
            (UIScene.willConnectNotification, "cena nasceu"),
            (UIScene.didDisconnectNotification, "cena acabou"),
            (AVAudioSession.routeChangeNotification, "som mudou"),
            (UIApplication.didBecomeActiveNotification, "app voltou"),
        ]
        for (nome, texto) in nomes {
            NotificationCenter.default.addObserver(forName: nome, object: nil, queue: .main) { nota in
                MainActor.assumeIsolated {
                    let papel = (nota.object as? UIScene)?.session.role
                    let d = DiagnosticoTelas.shared
                    if let papel { d.registra("\(texto): \(papel == .windowExternalDisplayNonInteractive ? "monitor" : "iPhone")") }
                    else { d.registra(texto) }
                    d.verifica()
                    // o iOS às vezes cria a cena do monitor um instante depois da tela
                    DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) { DiagnosticoTelas.shared.verifica() }
                }
            }
        }
        verifica()
    }

    func registra(_ texto: String) {
        linhas.insert("\(hora.string(from: Date()))  \(texto)", at: 0)
        if linhas.count > 14 { linhas.removeLast(linhas.count - 14) }
    }

    /// Confere o estado real: se há cena de monitor, a mesa tem que estar nela.
    func verifica() {
        let app = UIApplication.shared
        let externas = app.connectedScenes.compactMap { $0 as? UIWindowScene }
            .filter { $0.session.role == .windowExternalDisplayNonInteractive }
        let sessoes = app.openSessions.filter { $0.role == .windowExternalDisplayNonInteractive }.count
        telas = UIScreen.screens.count
        cenaExterna = !externas.isEmpty
        let saidas = AVAudioSession.sharedInstance().currentRoute.outputs
        somAirPlay = saidas.contains { $0.portType == .airPlay } || ProcessInfo.processInfo.environment["DESK_SOM_AIRPLAY"] != nil
        som = saidas.map(\.portName).joined(separator: ", ")

        let mesa = Mesa.shared
        if let cena = externas.first {
            // a cena existe: garante janela e mesa nela (vale para quando o espelhamento começou com o app fechado)
            if let delegado = cena.delegate as? CenaExterna {
                if delegado.window == nil { delegado.monta(cena); registra("mesa montada no monitor") }
                else if mesa.telaExterna == nil || mesa.telaVirtual { mesa.conecta(cena.screen); registra("mesa religada no monitor") }
            }
        } else if mesa.telaExterna != nil && !mesa.telaVirtual && mesa.modoFixo == nil {
            mesa.desconecta()
            registra("monitor sumiu, mesa voltou ao iPhone")
        }
        if telas > 1 && externas.isEmpty {
            registra("há \(telas) telas mas o iOS não criou a cena do monitor (sessões: \(sessoes))")
        }
    }
}

/// Aviso quando o AirPlay leva só o som: a TV fica em "Conectado" sem imagem.
struct AvisoSoSom: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top, spacing: 10) {
                Image(systemName: "speaker.wave.2.fill")
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(.orange)
                VStack(alignment: .leading, spacing: 3) {
                    Text("A TV está recebendo só o som")
                        .font(.system(size: 16, weight: .semibold))
                    Text("O botão de AirPlay manda o áudio. Para a mesa aparecer, espelhe a tela:")
                        .font(.system(size: 14))
                        .foregroundStyle(.secondary)
                }
            }
            HStack(spacing: 8) {
                PassoGuia(numero: 1, simbolo: "arrow.down.backward", texto: "Desça do canto direito")
                PassoGuia(numero: 2, simbolo: "rectangle.on.rectangle", texto: "Espelhar Tela", destaque: true)
                PassoGuia(numero: 3, simbolo: "tv", texto: "Escolha a TV")
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.orange.opacity(0.12), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(Color.orange.opacity(0.35), lineWidth: 1))
        .accessibilityIdentifier("aviso-so-som")
    }
}

private struct PassoGuia: View {
    let numero: Int
    let simbolo: String
    let texto: String
    var destaque = false

    var body: some View {
        VStack(spacing: 7) {
            ZStack(alignment: .topLeading) {
                RoundedRectangle(cornerRadius: 13, style: .continuous)
                    .fill(destaque ? Color.white : Color.white.opacity(0.12))
                    .frame(width: 50, height: 50)
                    .overlay(
                        Image(systemName: simbolo)
                            .font(.system(size: 20, weight: .semibold))
                            .foregroundStyle(destaque ? Color.black : Color.white)
                    )
                Text("\(numero)")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(.white)
                    .frame(width: 18, height: 18)
                    .background(Color.orange, in: Circle())
                    .offset(x: -6, y: -6)
            }
            Text(texto)
                .font(.system(size: 12, weight: .medium))
                .multilineTextAlignment(.center)
                .lineLimit(2)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity)
    }
}

/// Seção de Ajustes do Início: o que o iPhone está vendo de telas e som.
struct CartaoDiagnostico: View {
    let d = DiagnosticoTelas.shared

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Telas: \(d.telas) · Monitor: \(d.cenaExterna ? "sim" : "não")")
                    .font(.system(size: 15, weight: .semibold))
                Spacer()
                Button("Verificar") {
                    Haptica.leve()
                    d.registra("verificação manual")
                    d.verifica()
                }
                .font(.system(size: 14, weight: .semibold))
            }
            Text("Som: \(d.som.isEmpty ? "—" : d.som)\(d.somAirPlay ? " (AirPlay)" : "")")
                .font(.system(size: 13))
                .foregroundStyle(.secondary)
            Text("Aparelho: \(Aparelho.modelo)")
                .font(.system(size: 13))
                .foregroundStyle(.secondary)
            if !d.linhas.isEmpty {
                VStack(alignment: .leading, spacing: 3) {
                    ForEach(Array(d.linhas.enumerated()), id: \.offset) { _, l in
                        Text(l).font(.system(size: 11.5, design: .monospaced)).foregroundStyle(.secondary)
                    }
                }
                .padding(.top, 2)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityIdentifier("diagnostico")
    }
}
