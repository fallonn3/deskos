import SwiftUI
import UIKit
import WebKit

@MainActor
@Observable
final class Navegador {
    let janela: UUID
    var abas: [Aba] = []
    var atualID = UUID()
    var endereco = ""
    var selecionado = false

    init(janela: UUID, url: URL?) {
        self.janela = janela
        let a = Aba(url: url)
        abas = [a]
        atualID = a.id
        a.navegador = self
    }

    var atual: Aba { abas.first { $0.id == atualID } ?? abas[0] }

    func novaAba(_ url: URL? = nil) {
        let a = Aba(url: url)
        a.navegador = self
        abas.append(a)
        atualID = a.id
    }

    func escolhe(_ a: Aba) {
        atualID = a.id
    }

    func fecha(_ a: Aba) {
        guard abas.count > 1, let i = abas.firstIndex(where: { $0 === a }) else {
            if let j = Mesa.shared.janela(janela) { Mesa.shared.fecha(j) }
            return
        }
        a.encerra()
        abas.remove(at: i)
        if atualID == a.id { atualID = abas[min(i, abas.count - 1)].id }
    }

    func vai(_ texto: String) {
        let t = texto.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty else { return }
        atual.carrega(Navegador.url(de: t))
    }

    func encerra() {
        for a in abas { a.encerra() }
    }

    static func url(de t: String) -> URL {
        if let u = URL(string: t), let esquema = u.scheme?.lowercased(), ["http", "https", "file"].contains(esquema) { return u }
        if !t.contains(" "), t.contains("."), let u = URL(string: "https://" + t) { return u }
        var c = URLComponents(string: "https://www.google.com/search")!
        c.queryItems = [URLQueryItem(name: "q", value: t)]
        return c.url!
    }
}

/// Uma aba: o WKWebView vive aqui, fora da tela, para sobreviver quando a área de trabalho
/// muda do iPhone para o monitor e de volta.
@MainActor
@Observable
final class Aba: NSObject, Identifiable, WKNavigationDelegate, WKUIDelegate, WKDownloadDelegate {
    let id = UUID()
    var titulo = "Nova aba"
    var url: URL?
    var carregando = false
    var progresso: Double = 0
    var podeVoltar = false
    var podeAvancar = false
    var inicio = true
    let web: WKWebView
    @ObservationIgnored var observacoes: [NSKeyValueObservation] = []
    @ObservationIgnored weak var navegador: Navegador?

    static let agente = "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.0 Safari/605.1.15"

    init(url: URL?) {
        let c = WKWebViewConfiguration()
        c.allowsInlineMediaPlayback = true
        c.mediaTypesRequiringUserActionForPlayback = []
        c.defaultWebpagePreferences.preferredContentMode = .desktop
        c.preferences.isElementFullscreenEnabled = true
        c.userContentController.addUserScript(WKUserScript(source: Aba.script, injectionTime: .atDocumentStart, forMainFrameOnly: true))
        let w = WKWebView(frame: CGRect(x: 0, y: 0, width: 800, height: 600), configuration: c)
        w.customUserAgent = Aba.agente
        w.allowsBackForwardNavigationGestures = true
        w.isInspectable = true
        w.backgroundColor = .systemBackground
        web = w
        super.init()
        w.navigationDelegate = self
        w.uiDelegate = self
        aplicaBloqueio()
        observacoes = [
            w.observe(\.title, options: [.new]) { [weak self] w, _ in
                MainActor.assumeIsolated {
                    if let t = w.title, !t.isEmpty { self?.titulo = t }
                }
            },
            w.observe(\.url, options: [.new]) { [weak self] w, _ in
                MainActor.assumeIsolated { if let u = w.url { self?.url = u } }
            },
            w.observe(\.estimatedProgress, options: [.new]) { [weak self] w, _ in
                MainActor.assumeIsolated { self?.progresso = w.estimatedProgress }
            },
            w.observe(\.isLoading, options: [.new]) { [weak self] w, _ in
                MainActor.assumeIsolated { self?.carregando = w.isLoading }
            },
            w.observe(\.canGoBack, options: [.new]) { [weak self] w, _ in
                MainActor.assumeIsolated { self?.podeVoltar = w.canGoBack }
            },
            w.observe(\.canGoForward, options: [.new]) { [weak self] w, _ in
                MainActor.assumeIsolated { self?.podeAvancar = w.canGoForward }
            },
        ]
        if let url { carrega(url) }
    }

    var host: String {
        guard let u = url else { return titulo }
        if u.isFileURL { return u.lastPathComponent }
        let h = u.host ?? u.absoluteString
        return h.hasPrefix("www.") ? String(h.dropFirst(4)) : h
    }

    func carrega(_ u: URL) {
        inicio = false
        url = u
        titulo = u.isFileURL ? u.lastPathComponent : (u.host ?? "Carregando")
        if u.isFileURL {
            web.loadFileURL(u, allowingReadAccessTo: Arquivos.raiz)
        } else {
            web.load(URLRequest(url: u))
        }
    }

    func aplicaBloqueio() {
        let ucc = web.configuration.userContentController
        ucc.removeAllContentRuleLists()
        if Mesa.shared.bloqueio, let r = Mesa.shared.regrasBloqueio { ucc.add(r) }
    }

    func encerra() {
        web.pauseAllMediaPlayback(completionHandler: nil)
        web.stopLoading()
    }

    // MARK: cursor e teclado no monitor (o monitor não recebe toque: tudo chega pelo JavaScript)

    func clica(em p: CGPoint, largura: CGFloat) {
        web.evaluateJavaScript("window.__dk ? __dk.clica(\(p.x), \(p.y), \(largura)) : 0") { [weak self] r, _ in
            MainActor.assumeIsolated {
                guard let self, let jan = self.navegador?.janela else { return }
                let editavel = (r as? NSNumber)?.intValue == 1
                let m = Mesa.shared
                if editavel {
                    m.foco = .web(jan)
                } else if m.foco == .web(jan) {
                    m.foco = nil
                }
            }
        }
    }

    func rola(em p: CGPoint, largura: CGFloat, delta d: CGSize) {
        web.evaluateJavaScript("window.__dk && __dk.rola(\(p.x), \(p.y), \(largura), \(d.width), \(d.height))", completionHandler: nil)
    }

    func digita(_ t: String) {
        guard let dados = try? JSONSerialization.data(withJSONObject: [t]), let lista = String(data: dados, encoding: .utf8) else { return }
        web.evaluateJavaScript("window.__dk && __dk.digita(\(lista)[0])", completionHandler: nil)
    }

    func apaga() { web.evaluateJavaScript("window.__dk && __dk.apaga()", completionHandler: nil) }
    /// Setas, Esc, Tab, Delete: só nomes desta lista chegam à página.
    func especial(_ tecla: String) {
        let codigos = ["ArrowLeft": 37, "ArrowUp": 38, "ArrowRight": 39, "ArrowDown": 40, "Escape": 27, "Tab": 9, "Delete": 46, "Home": 36, "End": 35, "PageUp": 33, "PageDown": 34]
        guard let c = codigos[tecla] else { return }
        web.evaluateJavaScript("window.__dk && __dk.especial('\(tecla)', \(c))", completionHandler: nil)
    }

    func enter() { web.evaluateJavaScript("window.__dk && __dk.enter()", completionHandler: nil) }

    // MARK: WKNavigationDelegate

    func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction) async -> WKNavigationActionPolicy {
        if navigationAction.shouldPerformDownload { return .download }
        if let u = navigationAction.request.url, let esquema = u.scheme?.lowercased(),
           !["http", "https", "file", "about", "data", "blob", "javascript"].contains(esquema) {
            _ = await UIApplication.shared.open(u)
            return .cancel
        }
        return .allow
    }

    func webView(_ webView: WKWebView, decidePolicyFor navigationResponse: WKNavigationResponse) async -> WKNavigationResponsePolicy {
        navigationResponse.canShowMIMEType ? .allow : .download
    }

    func webView(_ webView: WKWebView, navigationAction: WKNavigationAction, didBecome download: WKDownload) {
        download.delegate = self
    }

    func webView(_ webView: WKWebView, navigationResponse: WKNavigationResponse, didBecome download: WKDownload) {
        download.delegate = self
    }

    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
        let e = error as NSError
        guard e.code != NSURLErrorCancelled, e.code != 102 else { return }
        titulo = "Página indisponível"
        let html = """
        <html><head><meta name="viewport" content="width=device-width"><style>
        body{font:-apple-system-body;font-family:-apple-system;display:flex;align-items:center;justify-content:center;height:90vh;color:#888;text-align:center}
        h1{font-size:22px;color:#444}@media(prefers-color-scheme:dark){h1{color:#ddd}body{background:#1c1c1e}}
        </style></head><body><div><h1>Não foi possível abrir a página</h1><p>Confira a conexão com a internet e tente de novo.</p></div></body></html>
        """
        webView.loadHTMLString(html, baseURL: nil)
    }

    // MARK: WKUIDelegate

    func webView(_ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration, for navigationAction: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
        if let u = navigationAction.request.url, let n = navegador {
            // janela de app da web não tem abas: o link abre nela mesma
            if Mesa.shared.janela(n.janela)?.appWeb != nil { webView.load(navigationAction.request); return nil }
            withAnimation(.spring(response: 0.3, dampingFraction: 0.86)) { n.novaAba(u) }
        }
        return nil
    }

    // MARK: WKDownloadDelegate

    func download(_ download: WKDownload, decideDestinationUsing response: URLResponse, suggestedFilename: String) async -> URL? {
        let destino = Arquivos.destino(nome: suggestedFilename, em: .downloads)
        Mesa.shared.avisa("Baixando", suggestedFilename, simbolo: "arrow.down.circle.fill")
        return destino
    }

    func downloadDidFinish(_ download: WKDownload) {
        Mesa.shared.versaoArquivos += 1
        Mesa.shared.avisa("Download concluído", "Está na pasta Downloads.", simbolo: "checkmark.circle.fill")
    }

    func download(_ download: WKDownload, didFailWithError error: Error, resumeData: Data?) {
        Mesa.shared.avisa("O download falhou", error.localizedDescription, simbolo: "exclamationmark.triangle.fill")
    }

    /// Ponte para clicar, rolar e digitar na página a partir do cursor do monitor.
    static let script = #"""
    window.__dk = (function () {
      function pt(x, y, W) {
        var v = window.visualViewport, s = (v ? v.width : innerWidth) / W;
        return [(v ? v.offsetLeft : 0) + x * s, (v ? v.offsetTop : 0) + y * s, s];
      }
      function editavel(e) {
        if (!e) return false;
        if (e.isContentEditable || e.tagName === 'TEXTAREA') return true;
        return e.tagName === 'INPUT' && !/^(button|submit|checkbox|radio|range|color|file|image|reset|hidden)$/i.test(e.type || '');
      }
      function ev(e, t, x, y) {
        var o = { bubbles: true, cancelable: true, composed: true, clientX: x, clientY: y, view: window, button: 0,
                  buttons: t.indexOf('down') > 0 ? 1 : 0, pointerId: 1, pointerType: 'mouse', isPrimary: true };
        try { e.dispatchEvent(t.indexOf('pointer') === 0 ? new PointerEvent(t, o) : new MouseEvent(t, o)); } catch (_) {}
      }
      function alvo(x, y) {
        var e = document.elementFromPoint(x, y);
        while (e && e.shadowRoot) { var d = e.shadowRoot.elementFromPoint(x, y); if (!d || d === e) break; e = d; }
        return e;
      }
      return {
        clica: function (x, y, W) {
          var p = pt(x, y, W), e = alvo(p[0], p[1]);
          if (!e) return 0;
          ev(e, 'pointerdown', p[0], p[1]); ev(e, 'mousedown', p[0], p[1]);
          var f = e.closest ? (e.closest('input,textarea,select,[contenteditable]') || e) : e;
          if (editavel(f) && f.focus) f.focus();
          ev(e, 'pointerup', p[0], p[1]); ev(e, 'mouseup', p[0], p[1]);
          if (typeof e.click === 'function') e.click(); else ev(e, 'click', p[0], p[1]);
          return editavel(document.activeElement) ? 1 : 0;
        },
        rola: function (x, y, W, dx, dy) {
          var p = pt(x, y, W), e = alvo(p[0], p[1]);
          dx *= p[2]; dy *= p[2];
          while (e && e !== document.body && e !== document.documentElement) {
            var st = getComputedStyle(e);
            var podeY = /(auto|scroll|overlay)/.test(st.overflowY) && e.scrollHeight > e.clientHeight;
            var podeX = /(auto|scroll|overlay)/.test(st.overflowX) && e.scrollWidth > e.clientWidth;
            if ((podeY && dy) || (podeX && dx)) { e.scrollBy(dx, dy); return; }
            e = e.parentElement;
          }
          window.scrollBy(dx, dy);
        },
        digita: function (t) {
          var a = document.activeElement;
          if (!a) return;
          if (!document.execCommand('insertText', false, t) && 'value' in a) {
            a.value += t; a.dispatchEvent(new Event('input', { bubbles: true }));
          }
        },
        apaga: function () {
          var a = document.activeElement;
          if (!a) return;
          var o = { key: 'Backspace', code: 'Backspace', keyCode: 8, which: 8, bubbles: true, cancelable: true };
          if (!a.dispatchEvent(new KeyboardEvent('keydown', o))) return;
          if (!document.execCommand('delete') && 'value' in a) {
            a.value = a.value.slice(0, -1); a.dispatchEvent(new Event('input', { bubbles: true }));
          }
          a.dispatchEvent(new KeyboardEvent('keyup', o));
        },
        especial: function (k, c) {
          var a = document.activeElement || document.body;
          var o = { key: k, code: k, keyCode: c, which: c, bubbles: true, cancelable: true };
          var segue = a.dispatchEvent(new KeyboardEvent('keydown', o));
          a.dispatchEvent(new KeyboardEvent('keyup', o));
          if (!segue) return;
          var texto = editavel(a);
          if (texto && (k === 'ArrowLeft' || k === 'ArrowRight' || k === 'Home' || k === 'End' || k === 'ArrowUp' || k === 'ArrowDown')) {
            var frente = k === 'ArrowRight' || k === 'End' || k === 'ArrowDown', linha = k === 'Home' || k === 'End';
            if (a.isContentEditable) { getSelection().modify('move', frente ? 'forward' : 'backward', linha ? 'lineboundary' : (k === 'ArrowUp' || k === 'ArrowDown') ? 'line' : 'character'); return; }
            try { var n = linha || k === 'ArrowUp' || k === 'ArrowDown' ? (frente ? a.value.length : 0) : Math.max(0, a.selectionStart + (frente ? 1 : -1)); a.setSelectionRange(n, n); } catch (_) {}
            return;
          }
          if (texto && k === 'Delete') { document.execCommand('forwardDelete'); return; }
          if (texto) return;
          var h = innerHeight * 0.85;
          var d = { ArrowUp: -60, ArrowDown: 60, PageUp: -h, PageDown: h }[k];
          if (d) window.scrollBy({ top: d, behavior: 'smooth' });
          if (k === 'Home') window.scrollTo(0, 0);
          if (k === 'End') window.scrollTo(0, document.documentElement.scrollHeight);
        },
        enter: function () {
          var a = document.activeElement;
          if (!a) return;
          var o = { key: 'Enter', code: 'Enter', keyCode: 13, which: 13, bubbles: true, cancelable: true };
          var segue = a.dispatchEvent(new KeyboardEvent('keydown', o));
          a.dispatchEvent(new KeyboardEvent('keypress', o));
          a.dispatchEvent(new KeyboardEvent('keyup', o));
          if (!segue) return;
          if (a.tagName === 'TEXTAREA' || a.isContentEditable) { document.execCommand('insertLineBreak'); return; }
          if (a.form) { if (a.form.requestSubmit) a.form.requestSubmit(); else a.form.submit(); }
        }
      };
    })();
    """#
}

/// Prende o WKWebView da aba num contêiner. Se a aba já estava em outra tela, ele muda de lugar.
struct HospedeWeb: UIViewRepresentable {
    let aba: Aba

    func makeUIView(context: Context) -> UIView {
        let v = UIView()
        v.backgroundColor = .systemBackground
        v.clipsToBounds = true
        prende(v)
        return v
    }

    func updateUIView(_ v: UIView, context: Context) {
        prende(v)
    }

    func prende(_ v: UIView) {
        let w = aba.web
        guard w.superview !== v else { return }
        w.removeFromSuperview()
        w.frame = v.bounds
        w.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        v.addSubview(w)
    }
}
