using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.Drawing;
using System.IO;
using System.Linq;
using System.Runtime.InteropServices;
using System.Threading.Tasks;
using System.Web.Script.Serialization;
using System.Windows.Forms;
using Microsoft.Web.WebView2.Core;
using Microsoft.Web.WebView2.WinForms;

namespace DeskOS
{
    /// Janela do app. A imagem é decodificada pelo WebView2 com WebCodecs, direto na placa de vídeo.
    class Tela : Form
    {
        // *.localhost conta como origem segura (libera o WebCodecs) e ainda deixa abrir ws:// na rede local
        const string Origem = "http://app.deskos.localhost";
        readonly WebView2 web = new WebView2 { Dock = DockStyle.Fill, DefaultBackgroundColor = Color.Black };
        readonly JavaScriptSerializer json = new JavaScriptSerializer();
        readonly string arquivo = Path.Combine(Programa.Dados, "ajustes.json");
        Ajustes ajustes = new Ajustes();
        bool cheia, procurando;
        Rectangle janelaNormal;
        FormWindowState estadoNormal;

        public class Ajustes
        {
            public string ip { get; set; } = "";
            public string monitor { get; set; } = "";
            public bool cheia { get; set; } = true;
        }

        public Tela()
        {
            Text = "DeskOS";
            Icon = Programa.Icone();
            BackColor = Color.Black;
            AutoScaleMode = AutoScaleMode.Dpi;
            StartPosition = FormStartPosition.CenterScreen;
            ClientSize = new Size(1280, 720);
            MinimumSize = new Size(560, 420);
            Controls.Add(web);
            try { ajustes = json.Deserialize<Ajustes>(File.ReadAllText(arquivo)) ?? ajustes; } catch { }
            Shown += async (_, __) => await Comeca();
            FormClosed += (_, __) => Acordado(false);
        }

        async Task Comeca()
        {
            try
            {
                Directory.CreateDirectory(Programa.Dados);
                var loader = Path.Combine(Programa.Dados, "WebView2Loader.dll");
                var bytes = Programa.Recurso("WebView2Loader.dll");
                if (!File.Exists(loader) || new FileInfo(loader).Length != bytes.Length) File.WriteAllBytes(loader, bytes);
                CoreWebView2Environment.SetLoaderDllFolderPath(Programa.Dados);
                var op = new CoreWebView2EnvironmentOptions(
                    "--autoplay-policy=no-user-gesture-required --disable-features=LocalNetworkAccessChecks,LocalNetworkAccessChecksWebSockets,msSmartScreenProtection --disable-background-timer-throttling");
                var amb = await CoreWebView2Environment.CreateAsync(null, Path.Combine(Programa.Dados, "WebView2"), op);
                await web.EnsureCoreWebView2Async(amb);
            }
            catch (WebView2RuntimeNotFoundException)
            {
                MessageBox.Show("Falta o Microsoft Edge WebView2 neste Windows. Ele é gratuito, no site da Microsoft: procure por \"WebView2 Runtime\".", Programa.Nome, MessageBoxButtons.OK, MessageBoxIcon.Information);
                Close();
                return;
            }
            catch (Exception e)
            {
                MessageBox.Show("Não consegui abrir a tela: " + e.Message, Programa.Nome, MessageBoxButtons.OK, MessageBoxIcon.Error);
                Close();
                return;
            }
            var c = web.CoreWebView2;
            c.Settings.AreBrowserAcceleratorKeysEnabled = false; // Ctrl+T, Ctrl+W etc. vão para a mesa
            c.Settings.AreDefaultContextMenusEnabled = false;
            c.Settings.IsStatusBarEnabled = false;
            c.Settings.IsZoomControlEnabled = false;
            c.Settings.IsPinchZoomEnabled = false;
            c.Settings.AreDevToolsEnabled = false;
            c.Settings.IsPasswordAutosaveEnabled = false;
            c.Settings.IsGeneralAutofillEnabled = false;
            c.AddWebResourceRequestedFilter(Origem + "/*", CoreWebView2WebResourceContext.All);
            c.WebResourceRequested += (_, e) =>
            {
                var caminho = new Uri(e.Request.Uri).AbsolutePath;
                var corpo = caminho == "/" ? Programa.Recurso("inicio.html") : caminho == "/mesa" ? Programa.Recurso("receptor.html") : null;
                e.Response = corpo == null
                    ? c.Environment.CreateWebResourceResponse(null, 404, "Nada aqui", "")
                    : c.Environment.CreateWebResourceResponse(new MemoryStream(corpo), 200, "OK", "Content-Type: text/html; charset=utf-8\nCache-Control: no-store");
            };
            // esta janela só mostra as duas páginas que vêm dentro do app
            c.NavigationStarting += (_, e) => { if (!e.Uri.StartsWith(Origem + "/")) e.Cancel = true; };
            c.NewWindowRequested += (_, e) => e.Handled = true;
            c.WebMessageReceived += (_, e) => { if (e.Source.StartsWith(Origem + "/")) Recebe(e.WebMessageAsJson); };
            c.Navigate(Origem + "/");
            web.Focus();
        }

        async void Recebe(string texto)
        {
            Dictionary<string, object> m;
            try { m = json.Deserialize<Dictionary<string, object>>(texto); } catch { return; }
            if (m == null) return;
            string S(string k) => m.TryGetValue(k, out var v) ? v as string ?? "" : "";
            switch (S("t"))
            {
                case "pronto":
                    Manda(new { t = "ajustes", ajustes.cheia, ajustes.monitor, ajustes.ip, monitores = Monitores() });
                    break;
                case "procura":
                    if (procurando) return;
                    procurando = true;
                    var achados = await Rede.Procura(ajustes.ip);
                    procurando = false;
                    if (!IsDisposed) Manda(new { t = "achados", lista = achados });
                    break;
                case "abre":
                    var ip = S("ip").Trim();
                    if (!Rede.Valido(ip)) return;
                    ajustes.ip = ip;
                    Salva();
                    web.CoreWebView2.Navigate(Origem + "/mesa?ws=8081&ip=" + ip);
                    break;
                case "ajusta":
                    if (m.TryGetValue("cheia", out var ch) && ch is bool b) ajustes.cheia = b;
                    if (m.ContainsKey("monitor")) ajustes.monitor = S("monitor");
                    Salva();
                    break;
                case "pareado":
                    Acordado(true);
                    if (ajustes.cheia && !cheia) TelaCheia(true);
                    break;
                case "caiu": Acordado(false); break;
                case "medidas": Anota(S("linha")); break;
                case "cheia": TelaCheia(!cheia); break;
            }
        }

        /// Só números de desempenho, e só neste computador.
        void Anota(string linha)
        {
            try
            {
                var f = new FileInfo(Path.Combine(Programa.Dados, "medidas.txt"));
                if (f.Exists && f.Length > 300000) f.Delete();
                File.AppendAllText(f.FullName, DateTime.Now.ToString("dd/MM HH:mm:ss ") + linha.Substring(0, Math.Min(linha.Length, 300)) + "\r\n");
            }
            catch { }
        }

        void Manda(object o) => web.CoreWebView2?.PostWebMessageAsJson(json.Serialize(o));

        void Salva() { try { File.WriteAllText(arquivo, json.Serialize(ajustes)); } catch { } }

        static object[] Monitores() => Screen.AllScreens.Select((s, i) => (object)new
        {
            id = s.DeviceName,
            nome = (NomeMonitor(s.DeviceName) ?? "Monitor " + (i + 1)),
            tamanho = s.Bounds.Width + "×" + s.Bounds.Height,
            principal = s.Primary,
        }).ToArray();

        void TelaCheia(bool sim)
        {
            if (sim == cheia) return;
            cheia = sim;
            if (sim)
            {
                estadoNormal = WindowState;
                janelaNormal = WindowState == FormWindowState.Normal ? Bounds : RestoreBounds;
                var alvo = Screen.AllScreens.FirstOrDefault(s => s.DeviceName == ajustes.monitor) ?? Screen.FromControl(this);
                WindowState = FormWindowState.Normal;
                FormBorderStyle = FormBorderStyle.None;
                Bounds = alvo.Bounds;
                Bounds = alvo.Bounds; // de novo: mudar de monitor pode trocar a escala e redimensionar
            }
            else
            {
                FormBorderStyle = FormBorderStyle.Sizable;
                Bounds = janelaNormal;
                WindowState = estadoNormal == FormWindowState.Minimized ? FormWindowState.Normal : estadoNormal;
            }
            web.Focus();
        }

        /// Com a mesa na tela, o Windows não apaga o monitor.
        static void Acordado(bool sim) => SetThreadExecutionState(sim ? 0x80000003 : 0x80000000);

        [DllImport("kernel32.dll")] static extern uint SetThreadExecutionState(uint f);

        [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)]
        struct DISPLAY_DEVICE
        {
            public int cb;
            [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 32)] public string DeviceName;
            [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 128)] public string DeviceString;
            public int StateFlags;
            [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 128)] public string DeviceID;
            [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 128)] public string DeviceKey;
        }
        [DllImport("user32.dll", CharSet = CharSet.Unicode)] static extern bool EnumDisplayDevices(string d, int i, ref DISPLAY_DEVICE dd, int f);

        static string NomeMonitor(string tela)
        {
            var d = new DISPLAY_DEVICE();
            d.cb = Marshal.SizeOf(d);
            if (!EnumDisplayDevices(tela, 0, ref d, 0)) return null;
            // "Generic PnP Monitor" não ajuda ninguém a escolher
            return string.IsNullOrWhiteSpace(d.DeviceString) || d.DeviceString.IndexOf("PnP", StringComparison.OrdinalIgnoreCase) >= 0 ? null : d.DeviceString;
        }
    }
}
