import AVFoundation
import GameController
import SwiftUI

/// O que está ligado ao iPhone agora: teclado, mouse, saída de som e controle de jogo.
@MainActor
@Observable
final class Perifericos {
    static let shared = Perifericos()

    var teclado = false
    var mouse = false
    var controle: String?
    var som = "Alto-falante do iPhone"
    var somExterno = false
    @ObservationIgnored private var observando = false

    func comeca() {
        atualiza()
        guard !observando else { return }
        observando = true
        let nomes: [Notification.Name] = [
            .GCKeyboardDidConnect, .GCKeyboardDidDisconnect,
            .GCMouseDidConnect, .GCMouseDidDisconnect,
            .GCControllerDidConnect, .GCControllerDidDisconnect,
            AVAudioSession.routeChangeNotification,
        ]
        for nome in nomes {
            NotificationCenter.default.addObserver(forName: nome, object: nil, queue: .main) { _ in
                MainActor.assumeIsolated { Perifericos.shared.atualiza() }
            }
        }
    }

    func atualiza() {
        let t = GCKeyboard.coalesced != nil
        let m = !GCMouse.mice().isEmpty
        let c = GCController.controllers().first { $0.extendedGamepad != nil || $0.microGamepad != nil }
        let saida = AVAudioSession.sharedInstance().currentRoute.outputs.first
        let externo = saida.map { $0.portType != .builtInSpeaker && $0.portType != .builtInReceiver } ?? false
        withAnimation(.easeInOut(duration: 0.25)) {
            teclado = t
            mouse = m
            controle = c.map { $0.vendorName ?? "Controle" }
            somExterno = externo
            som = externo ? (saida?.portName ?? "Saída externa") : "Alto-falante do iPhone"
        }
    }
}

/// Tela do iPhone quando a mesa não está aberta: estado do monitor, periféricos e ajustes.
struct Inicio: View {
    @State private var aba = 0
    let mesa = Mesa.shared

    var body: some View {
        ZStack(alignment: .bottom) {
            FundoInicio()
            Group {
                if aba == 0 {
                    PainelInicio()
                        .transition(.opacity)
                } else {
                    PainelAjustesInicio()
                        .transition(.opacity)
                }
            }
            BarraAbas(aba: $aba)
                .padding(.bottom, 6)
        }
        .preferredColorScheme(mesa.aparencia == 1 ? .light : mesa.aparencia == 2 ? .dark : nil)
        .onAppear { Perifericos.shared.comeca() }
    }
}

private struct FundoInicio: View {
    @Environment(\.colorScheme) var esquema

    var body: some View {
        ZStack {
            Color(uiColor: .systemBackground)
            RadialGradient(colors: [Color(hex: 0x3D5BFF).opacity(esquema == .dark ? 0.28 : 0.14), .clear],
                           center: .top, startRadius: 10, endRadius: 520)
        }
        .ignoresSafeArea()
    }
}

// MARK: Início

private struct PainelInicio: View {
    let mesa = Mesa.shared
    let p = Perifericos.shared

    var body: some View {
        ScrollView {
            VStack(spacing: 14) {
                HStack(spacing: 12) {
                    MarcaDeskOS(tamanho: 38)
                    Text("DeskOS")
                        .font(.system(size: 30, weight: .bold, design: .default))
                    Spacer()
                }
                .padding(.horizontal, 6)
                .padding(.bottom, 4)

                CartaoMonitor()

                Button { mesa.entraNaMesa() } label: {
                    HStack(spacing: 12) {
                        Image(systemName: "iphone.landscape")
                            .font(.system(size: 22, weight: .semibold))
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Usar a mesa no iPhone")
                                .font(.system(size: 17, weight: .semibold))
                            Text("A tela deita e vira um computador")
                                .font(.system(size: 13))
                                .opacity(0.8)
                        }
                        Spacer()
                        Image(systemName: "chevron.right")
                            .font(.system(size: 15, weight: .bold))
                            .opacity(0.8)
                    }
                    .foregroundStyle(.white)
                    .padding(.horizontal, 20)
                    .frame(height: 70)
                    .background(
                        LinearGradient(colors: [Color(hex: 0x4F7BFF), Color(hex: 0x3A4FE0)], startPoint: .topLeading, endPoint: .bottomTrailing),
                        in: RoundedRectangle(cornerRadius: 22, style: .continuous)
                    )
                    .shadow(color: Color(hex: 0x3A4FE0).opacity(0.35), radius: 16, y: 6)
                }
                .buttonStyle(EstiloAperto())
                .accessibilityIdentifier("entrar-mesa")

                LazyVGrid(columns: [GridItem(.flexible(), spacing: 14), GridItem(.flexible(), spacing: 14)], spacing: 14) {
                    CartaoPeriferico(simbolo: "keyboard", titulo: "Teclado", ligado: p.teclado,
                                     estado: p.teclado ? "Conectado" : "Não conectado",
                                     ajuda: "Ligue um teclado Bluetooth nos Ajustes do iPhone. Os atalhos ⌘T, ⌘W, ⌘L e ⌘K funcionam na mesa.")
                    CartaoPeriferico(simbolo: "computermouse", titulo: "Mouse", ligado: p.mouse,
                                     estado: p.mouse ? "Conectado" : "Não conectado",
                                     ajuda: "Ligue um mouse ou trackpad Bluetooth nos Ajustes do iPhone. O cursor aparece sozinho na mesa.")
                    CartaoPeriferico(simbolo: p.somExterno ? "airplayaudio" : "speaker.wave.2", titulo: "Som", ligado: p.somExterno,
                                     estado: p.som,
                                     ajuda: "O som sai pelo que estiver escolhido na Central de Controle: AirPods, caixa de som ou TV.")
                    CartaoPeriferico(simbolo: "gamecontroller", titulo: "Controle", ligado: p.controle != nil,
                                     estado: p.controle ?? "Não conectado",
                                     ajuda: "Controles de jogo Bluetooth funcionam nos jogos que você abrir no navegador.")
                }

                HStack(spacing: 10) {
                    ChipPermissao(tipo: .audio, simbolo: "mic.fill", titulo: "Microfone")
                    ChipPermissao(tipo: .video, simbolo: "camera.fill", titulo: "Câmera")
                    ChipBloqueio()
                }
            }
            .padding(.horizontal, 18)
            .padding(.top, 10)
            .padding(.bottom, 110)
        }
        .scrollIndicators(.hidden)
    }
}

private struct CartaoMonitor: View {
    let mesa = Mesa.shared
    let sem = Transmissao.shared
    @State private var pulsa = false
    @State private var ajuda = false

    var body: some View {
        let ligado = mesa.telaExterna != nil
        let soSom = !ligado && DiagnosticoTelas.shared.somAirPlay
        VStack(spacing: 0) {
            HStack(alignment: .top, spacing: 14) {
                Image(systemName: "display")
                    .font(.system(size: 30, weight: .medium))
                    .foregroundStyle(Color(hex: 0x5B8CFF))
                VStack(alignment: .leading, spacing: 4) {
                    Text("Monitor").font(.system(size: 20, weight: .semibold))
                    Estado(ligado: ligado, texto: mesa.telaExterna ?? (soSom ? "Só o som está na TV" : "Não conectado"))
                }
                Spacer()
                BotaoAjuda(aberto: $ajuda)
            }
            if sem.ativa {
                PainelSemFio()
                    .padding(.top, 16)
                    .transition(.opacity.combined(with: .scale(scale: 0.97)))
            } else {
                ZStack {
                    ForEach(0..<3) { i in
                        Circle()
                            .stroke(Color(hex: 0x5B8CFF).opacity(0.5), lineWidth: 1.5)
                            .frame(width: 112, height: 112)
                            .scaleEffect(pulsa ? 1.0 + 0.42 * CGFloat(i + 1) : 1)
                            .opacity(pulsa ? 0 : 0.9)
                            .animation(.easeOut(duration: 2.4).repeatForever(autoreverses: false).delay(Double(i) * 0.8), value: pulsa)
                    }
                    Circle()
                        .fill(.thinMaterial)
                        .overlay(Circle().stroke(.white.opacity(0.12), lineWidth: 1))
                        .frame(width: 112, height: 112)
                        .shadow(color: .black.opacity(0.25), radius: 14, y: 6)
                    Image(systemName: ligado ? "checkmark" : "display")
                        .font(.system(size: 38, weight: .medium))
                        .foregroundStyle(ligado ? Color.green : Color(hex: 0x5B8CFF))
                        .contentTransition(.symbolEffect(.replace))
                }
                .frame(height: 210)
                Text(ligado ? "Mesa no monitor" : "Esperando um monitor")
                    .font(.system(size: 20, weight: .semibold))
                Text(ligado ? "Use o iPhone como trackpad e teclado." : (Aparelho.caboFunciona ? "Ligue por cabo ou espelhe a tela por AirPlay (Espelhar Tela)." : "Espelhe a tela por AirPlay (Espelhar Tela) ou use o modo Sem fio."))
                    .font(.system(size: 15))
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .padding(.top, 4)
                    .padding(.horizontal, 12)
                if !ligado && !soSom {
                    Button {
                        Haptica.leve()
                        ajuda = true
                    } label: {
                        Label("Para ver na TV: Central de Controle → Espelhar Tela", systemImage: "rectangle.on.rectangle")
                            .font(.system(size: 13, weight: .medium))
                            .foregroundStyle(Color(hex: 0x5B8CFF))
                            .lineLimit(1)
                            .minimumScaleFactor(0.75)
                    }
                    .buttonStyle(EstiloAperto())
                    .padding(.top, 10)
                    .accessibilityIdentifier("dica-espelhar")
                }
                if soSom {
                    AvisoSoSom()
                        .padding(.top, 14)
                        .transition(.opacity)
                }
                HStack(spacing: 8) {
                    OpcaoLigacao(simbolo: "cable.connector", titulo: "Cabo") { ajuda = true }
                    OpcaoLigacao(simbolo: "airplayvideo", titulo: "AirPlay") { ajuda = true }
                    OpcaoLigacao(simbolo: "wifi", titulo: "Sem fio", destaque: true) { sem.liga() }
                        .accessibilityIdentifier("sem-fio")
                }
                .padding(.top, 16)
                if let erro = sem.erro {
                    Text(erro)
                        .font(.system(size: 13))
                        .foregroundStyle(.red)
                        .padding(.top, 8)
                }
            }
        }
        .padding(20)
        .padding(.bottom, 6)
        .background(FundoCartao(raio: 28))
        .onAppear { pulsa = !ligado }
        .onChange(of: ligado) { _, novo in pulsa = !novo }
        .alert("Como ligar um monitor", isPresented: $ajuda) {
            Button("Entendi", role: .cancel) {}
        } message: {
            Text("\(Aparelho.textoCabo)\n\nAirPlay: abra a Central de Controle, toque em Espelhar Tela (os dois retângulos) e escolha a Apple TV ou a TV com AirPlay. O botão de AirPlay do som só leva o áudio. A mesa abre sozinha na TV e o iPhone vira o trackpad.\n\nSem fio: toque em Sem fio e abra o DeskOS para PC no Windows, que acha o iPhone sozinho. Sem o app, abra o endereço que aparece no navegador de um computador ou TV da mesma rede Wi‑Fi. O mouse e o teclado do computador funcionam na mesa.")
        }
    }
}

private struct OpcaoLigacao: View {
    let simbolo: String
    let titulo: String
    var destaque = false
    let acao: () -> Void

    var body: some View {
        Button {
            Haptica.leve()
            acao()
        } label: {
            VStack(spacing: 6) {
                Image(systemName: simbolo).font(.system(size: 18, weight: .semibold))
                Text(titulo).font(.system(size: 12, weight: .semibold))
            }
            .foregroundStyle(destaque ? Color.white : Color.primary)
            .frame(maxWidth: .infinity)
            .frame(height: 60)
            .background {
                if destaque {
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .fill(LinearGradient(colors: [Color(hex: 0x4F7BFF), Color(hex: 0x3A4FE0)], startPoint: .topLeading, endPoint: .bottomTrailing))
                } else {
                    RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Color.primary.opacity(0.07))
                }
            }
        }
        .buttonStyle(EstiloAperto())
    }
}

/// Endereço, QR code e código de pareamento enquanto espera o navegador.
private struct PainelSemFio: View {
    let sem = Transmissao.shared

    var body: some View {
        VStack(spacing: 14) {
            if let url = sem.url {
                HStack(alignment: .center, spacing: 16) {
                    if let qr = Transmissao.qr(url) {
                        Image(uiImage: qr)
                            .interpolation(.none)
                            .resizable()
                            .frame(width: 112, height: 112)
                            .padding(8)
                            .background(Color.white, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    }
                    VStack(alignment: .leading, spacing: 6) {
                        Text("No computador ou TV, abra:")
                            .font(.system(size: 13))
                            .foregroundStyle(.secondary)
                        Text(url)
                            .font(.system(size: 17, weight: .semibold, design: .monospaced))
                            .minimumScaleFactor(0.6)
                            .lineLimit(1)
                            .textSelection(.enabled)
                        Text("Código")
                            .font(.system(size: 13))
                            .foregroundStyle(.secondary)
                            .padding(.top, 4)
                        Text(sem.codigo)
                            .font(.system(size: 34, weight: .bold, design: .rounded))
                            .tracking(6)
                            .accessibilityIdentifier("codigo-transmissao")
                    }
                    Spacer(minLength: 0)
                }
                HStack(spacing: 8) {
                    ProgressView().controlSize(.small)
                    Text("Esperando o computador entrar…")
                        .font(.system(size: 14))
                        .foregroundStyle(.secondary)
                }
            } else {
                Label("Ligue o Wi‑Fi do iPhone e conecte na mesma rede do computador ou TV.", systemImage: "wifi.exclamationmark")
                    .font(.system(size: 15))
                    .foregroundStyle(.secondary)
            }
            Label("Deixe o DeskOS aberto e a tela do iPhone ligada: fora do app o iOS pausa a transmissão.", systemImage: "exclamationmark.triangle")
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, alignment: .leading)
            Button {
                Haptica.leve()
                sem.desliga()
            } label: {
                Text("Parar transmissão")
                    .font(.system(size: 15, weight: .semibold))
                    .frame(maxWidth: .infinity)
                    .frame(height: 44)
                    .background(Color.primary.opacity(0.08), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            }
            .buttonStyle(EstiloAperto())
        }
    }
}

private struct CartaoPeriferico: View {
    let simbolo: String
    let titulo: String
    let ligado: Bool
    let estado: String
    let ajuda: String
    @State private var aberto = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .top) {
                Image(systemName: simbolo)
                    .font(.system(size: 28, weight: .medium))
                    .foregroundStyle(Color(hex: 0x5B8CFF))
                    .frame(height: 34)
                Spacer()
                BotaoAjuda(aberto: $aberto)
            }
            Spacer(minLength: 16)
            Text(titulo).font(.system(size: 19, weight: .semibold))
            Estado(ligado: ligado, texto: estado)
                .padding(.top, 3)
        }
        .padding(16)
        .frame(height: 150)
        .background(FundoCartao(raio: 24))
        .alert(titulo, isPresented: $aberto) {
            Button("Entendi", role: .cancel) {}
        } message: {
            Text(ajuda)
        }
    }
}

private struct Estado: View {
    let ligado: Bool
    let texto: String

    var body: some View {
        HStack(spacing: 7) {
            Circle()
                .fill(ligado ? Color.green : Color.secondary.opacity(0.6))
                .frame(width: 8, height: 8)
            Text(texto)
                .font(.system(size: 15))
                .foregroundStyle(ligado ? Color.green : Color.secondary)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
    }
}

private struct BotaoAjuda: View {
    @Binding var aberto: Bool

    var body: some View {
        Button { Haptica.leve(); aberto = true } label: {
            Image(systemName: "questionmark")
                .font(.system(size: 14, weight: .bold))
                .foregroundStyle(.secondary)
                .frame(width: 34, height: 34)
                .background(.quaternary, in: Circle())
        }
        .buttonStyle(EstiloAperto())
    }
}

private struct FundoCartao: View {
    let raio: CGFloat
    @Environment(\.colorScheme) var esquema

    var body: some View {
        RoundedRectangle(cornerRadius: raio, style: .continuous)
            .fill(esquema == .dark ? AnyShapeStyle(Color.white.opacity(0.07)) : AnyShapeStyle(Color(uiColor: .secondarySystemBackground)))
            .overlay(
                RoundedRectangle(cornerRadius: raio, style: .continuous)
                    .stroke(Color.white.opacity(esquema == .dark ? 0.09 : 0), lineWidth: 1)
            )
    }
}

private struct ChipPermissao: View {
    let tipo: AVMediaType
    let simbolo: String
    let titulo: String
    @State private var estado = AVAuthorizationStatus.notDetermined

    var body: some View {
        Button {
            Haptica.leve()
            switch estado {
            case .notDetermined:
                AVCaptureDevice.requestAccess(for: tipo) { _ in
                    Task { @MainActor in estado = AVCaptureDevice.authorizationStatus(for: tipo) }
                }
            default:
                if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
            }
        } label: {
            Chip(simbolo: simbolo, titulo: titulo, ok: estado == .authorized)
        }
        .buttonStyle(EstiloAperto())
        .onAppear { estado = AVCaptureDevice.authorizationStatus(for: tipo) }
    }
}

private struct ChipBloqueio: View {
    let mesa = Mesa.shared

    var body: some View {
        Button {
            Haptica.leve()
            mesa.bloqueio.toggle()
        } label: {
            Chip(simbolo: mesa.bloqueio ? "checkmark.shield.fill" : "shield.slash", titulo: "Anúncios", ok: mesa.bloqueio)
        }
        .buttonStyle(EstiloAperto())
    }
}

private struct Chip: View {
    let simbolo: String
    let titulo: String
    let ok: Bool

    var body: some View {
        VStack(spacing: 8) {
            Image(systemName: simbolo)
                .font(.system(size: 22, weight: .medium))
                .frame(height: 26)
            HStack(spacing: 4) {
                Text(titulo).font(.system(size: 13, weight: .medium))
                Image(systemName: ok ? "checkmark.circle.fill" : "questionmark.circle.fill")
                    .font(.system(size: 12))
                    .foregroundStyle(ok ? Color(hex: 0x5B8CFF) : Color.secondary)
            }
            .lineLimit(1)
            .minimumScaleFactor(0.8)
        }
        .foregroundStyle(.primary)
        .frame(maxWidth: .infinity)
        .frame(height: 84)
        .background(FundoCartao(raio: 22))
    }
}

// MARK: Ajustes

private struct PainelAjustesInicio: View {
    let mesa = Mesa.shared
    @State private var confirmaReinicio = false

    var body: some View {
        @Bindable var m = mesa
        ScrollView {
            VStack(alignment: .leading, spacing: 10) {
                Text("Ajustes")
                    .font(.system(size: 30, weight: .bold))
                    .padding(.horizontal, 6)
                    .padding(.bottom, 8)

                TituloSecao("Geral")
                VStack(spacing: 0) {
                    Toggle(isOn: $m.entraDireto) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Abrir direto na mesa")
                            Text("Pula esta tela quando o app abre.")
                                .font(.system(size: 13))
                                .foregroundStyle(.secondary)
                        }
                    }
                    .padding(.vertical, 12)
                    Divider()
                    Toggle("Bloquear anúncios", isOn: $m.bloqueio)
                        .padding(.vertical, 12)
                }
                .padding(.horizontal, 16)
                .background(FundoCartao(raio: 22))
                .tint(Color(hex: 0x4F7BFF))

                TituloSecao("Aparência")
                VStack(alignment: .leading, spacing: 16) {
                    Picker("Aparência", selection: $m.aparencia) {
                        Text("Automático").tag(0)
                        Text("Claro").tag(1)
                        Text("Escuro").tag(2)
                    }
                    .pickerStyle(.segmented)
                    ScrollView(.horizontal) {
                        HStack(spacing: 12) {
                            ForEach(0..<Fundo.todos.count, id: \.self) { i in
                                Button {
                                    Haptica.leve()
                                    withAnimation(.easeInOut(duration: 0.25)) { m.fundo = i }
                                } label: {
                                    VStack(spacing: 6) {
                                        PapelDeParede(indice: i)
                                            .frame(width: 92, height: 60)
                                            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                                            .overlay(
                                                RoundedRectangle(cornerRadius: 12, style: .continuous)
                                                    .stroke(m.fundo == i ? Color(hex: 0x4F7BFF) : .clear, lineWidth: 3)
                                            )
                                        Text(Fundo.todos[i].nome)
                                            .font(.system(size: 12, weight: m.fundo == i ? .semibold : .regular))
                                            .foregroundStyle(m.fundo == i ? .primary : .secondary)
                                    }
                                }
                                .buttonStyle(EstiloAperto())
                            }
                        }
                        .padding(3)
                    }
                    .scrollIndicators(.hidden)
                }
                .padding(16)
                .background(FundoCartao(raio: 22))

                TituloSecao("Trackpad")
                VStack(alignment: .leading, spacing: 8) {
                    Text("Velocidade do cursor")
                    HStack(spacing: 12) {
                        Image(systemName: "tortoise.fill").foregroundStyle(.secondary)
                        Slider(value: $m.velocidade, in: 0.5...2.5)
                        Image(systemName: "hare.fill").foregroundStyle(.secondary)
                    }
                }
                .padding(16)
                .background(FundoCartao(raio: 22))
                .tint(Color(hex: 0x4F7BFF))

                TituloSecao("Diagnóstico do monitor")
                CartaoDiagnostico()
                    .background(FundoCartao(raio: 22))

                Button {
                    Haptica.leve()
                    confirmaReinicio = true
                } label: {
                    Label("Reiniciar a mesa", systemImage: "arrow.clockwise")
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity)
                        .frame(height: 56)
                        .background(
                            LinearGradient(colors: [Color(hex: 0x4F7BFF), Color(hex: 0x3A4FE0)], startPoint: .topLeading, endPoint: .bottomTrailing),
                            in: RoundedRectangle(cornerRadius: 18, style: .continuous)
                        )
                }
                .buttonStyle(EstiloAperto())
                .padding(.top, 14)
                Text("Fecha todas as janelas e começa uma sessão nova. Notas e arquivos continuam guardados.")
                    .font(.system(size: 13))
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 6)

                Text("DeskOS 1.0")
                    .font(.system(size: 13))
                    .foregroundStyle(.tertiary)
                    .frame(maxWidth: .infinity)
                    .padding(.top, 18)
            }
            .padding(.horizontal, 18)
            .padding(.top, 10)
            .padding(.bottom, 110)
        }
        .scrollIndicators(.hidden)
        .confirmationDialog("Reiniciar a mesa?", isPresented: $confirmaReinicio, titleVisibility: .visible) {
            Button("Reiniciar", role: .destructive) { mesa.reiniciaMesa() }
            Button("Cancelar", role: .cancel) {}
        } message: {
            Text("Todas as janelas abertas serão fechadas.")
        }
    }
}

private struct TituloSecao: View {
    let texto: String
    init(_ texto: String) { self.texto = texto }

    var body: some View {
        Text(texto)
            .font(.system(size: 15, weight: .semibold))
            .foregroundStyle(.secondary)
            .padding(.horizontal, 6)
            .padding(.top, 10)
    }
}

// MARK: barra de abas

private struct BarraAbas: View {
    @Binding var aba: Int
    @Namespace private var ns

    var body: some View {
        HStack(spacing: 4) {
            item(0, "house.fill", "Início")
            item(1, "gearshape.2.fill", "Ajustes")
        }
        .padding(5)
        .background(.regularMaterial, in: Capsule())
        .overlay(Capsule().stroke(.white.opacity(0.1), lineWidth: 1))
        .shadow(color: .black.opacity(0.25), radius: 18, y: 8)
    }

    private func item(_ i: Int, _ simbolo: String, _ titulo: String) -> some View {
        Button {
            guard aba != i else { return }
            Haptica.leve()
            withAnimation(.spring(response: 0.35, dampingFraction: 0.85)) { aba = i }
        } label: {
            VStack(spacing: 3) {
                Image(systemName: simbolo).font(.system(size: 20, weight: .semibold))
                Text(titulo).font(.system(size: 11, weight: .semibold))
            }
            .foregroundStyle(aba == i ? Color(hex: 0x5B8CFF) : Color.primary)
            .frame(width: 104, height: 54)
            .background {
                if aba == i {
                    Capsule().fill(.thickMaterial).matchedGeometryEffect(id: "aba", in: ns)
                }
            }
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("aba-\(titulo)")
    }
}
