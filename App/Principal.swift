import SwiftUI
import UIKit

/// Ponto de entrada. O app tem duas cenas: a do iPhone (área de trabalho ou controle)
/// e a do monitor externo, que só existe quando há um monitor, TV ou AirPlay ligado.
@main
final class Aplicativo: UIResponder, UIApplicationDelegate {
    func application(_ application: UIApplication, didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?) -> Bool {
        Mesa.shared.prepara()
        return true
    }

    func application(_ application: UIApplication, configurationForConnecting sessao: UISceneSession, options: UIScene.ConnectionOptions) -> UISceneConfiguration {
        let externa = sessao.role == .windowExternalDisplayNonInteractive
        let config = UISceneConfiguration(name: externa ? "Externa" : "Principal", sessionRole: sessao.role)
        config.delegateClass = externa ? CenaExterna.self : CenaPrincipal.self
        return config
    }

    func application(_ application: UIApplication, supportedInterfaceOrientationsFor window: UIWindow?) -> UIInterfaceOrientationMask {
        .allButUpsideDown
    }
}

/// A tela do próprio iPhone.
final class CenaPrincipal: UIResponder, UIWindowSceneDelegate {
    var window: UIWindow?

    func scene(_ scene: UIScene, willConnectTo session: UISceneSession, options connectionOptions: UIScene.ConnectionOptions) {
        guard let cena = scene as? UIWindowScene else { return }
        let janela = UIWindow(windowScene: cena)
        janela.rootViewController = Hospedeiro(rootView: AnyView(RaizTelefone()))
        janela.makeKeyAndVisible()
        window = janela
        Mesa.shared.cenaTelefone = cena
        Mesa.shared.atualizaOrientacao()
        DiagnosticoTelas.shared.comeca()
        if ProcessInfo.processInfo.environment["DESK_TRANSMITE"] != nil {
            DispatchQueue.main.asyncAfter(deadline: .now() + 1) { Transmissao.shared.liga() }
        }
    }

    func sceneWillEnterForeground(_ scene: UIScene) {
        Transmissao.shared.voltouAoApp()
        DiagnosticoTelas.shared.verifica()
    }
}

/// O monitor externo: mostra só a área de trabalho, sem toque. Quem comanda é o iPhone.
final class CenaExterna: UIResponder, UIWindowSceneDelegate {
    var window: UIWindow?

    func scene(_ scene: UIScene, willConnectTo session: UISceneSession, options connectionOptions: UIScene.ConnectionOptions) {
        guard let cena = scene as? UIWindowScene else { return }
        monta(cena)
        DiagnosticoTelas.shared.registra("monitor: \(Int(cena.screen.nativeBounds.width))×\(Int(cena.screen.nativeBounds.height))")
    }

    func monta(_ cena: UIWindowScene) {
        guard window == nil else { return }
        let janela = UIWindow(windowScene: cena)
        janela.rootViewController = UIHostingController(rootView: RaizExterna())
        janela.isHidden = false
        window = janela
        Mesa.shared.conecta(cena.screen)
    }

    /// Espelhamento que começou com o app em segundo plano: a mesa assume a tela quando ele volta.
    func sceneWillEnterForeground(_ scene: UIScene) {
        guard let cena = scene as? UIWindowScene else { return }
        if window == nil { monta(cena) }
        else if Mesa.shared.telaExterna == nil || Mesa.shared.telaVirtual { Mesa.shared.conecta(cena.screen) }
    }

    func sceneDidDisconnect(_ scene: UIScene) {
        window = nil
        if !Mesa.shared.telaVirtual { Mesa.shared.desconecta() }
    }
}

/// Controlador da tela do iPhone: esconde a barra de status na área de trabalho,
/// segura a orientação e recebe os toques da área de trabalho.
final class Hospedeiro: UIHostingController<AnyView> {
    override func viewDidLoad() {
        super.viewDidLoad()
        view.addGestureRecognizer(ReconhecedorMesa.novo())
        Mesa.shared.hospedeiro = self
    }

    override var prefersStatusBarHidden: Bool { Mesa.shared.mesaNoTelefone }
    override var prefersHomeIndicatorAutoHidden: Bool { Mesa.shared.mesaNoTelefone }
    override var preferredScreenEdgesDeferringSystemGestures: UIRectEdge { Mesa.shared.mesaNoTelefone ? .all : [] }
    override var supportedInterfaceOrientations: UIInterfaceOrientationMask { Mesa.shared.orientacoes }

    override func viewSafeAreaInsetsDidChange() {
        super.viewSafeAreaInsetsDidChange()
        let i = view.safeAreaInsets
        Mesa.shared.recuoEsquerdo = i.left
        Mesa.shared.recuoDireito = i.right
    }
}

struct RaizTelefone: View {
    let mesa = Mesa.shared
    @Environment(\.colorScheme) var esquema

    var body: some View {
        ZStack {
            if !mesa.viuBoasVindas {
                BoasVindas()
                    .transition(.opacity)
            } else if mesa.modo == .cursor {
                Controle()
                    .transition(.opacity)
            } else if mesa.naMesa {
                AreaDeTrabalho()
                    .transition(.opacity)
            } else {
                Inicio()
                    .transition(.opacity)
            }
            CampoCaptura()
                .frame(width: 1, height: 1)
                .opacity(0.02)
                .allowsHitTesting(false)
        }
        .onAppear { mesa.esquemaSistema = esquema }
        .onChange(of: esquema) { _, novo in mesa.esquemaSistema = novo }
    }
}

struct RaizExterna: View {
    /// true na mesa que vai para o navegador: vidro sem desfoque e cursor desenhado no navegador.
    var transmitida = false

    var body: some View {
        AreaDeTrabalho()
            .environment(\.mesaTransmitida, transmitida)
    }
}
