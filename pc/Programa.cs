using System;
using System.Diagnostics;
using System.Drawing;
using System.IO;
using System.Reflection;
using System.Runtime.InteropServices;
using System.Threading;
using System.Windows.Forms;

namespace DeskOS
{
    static class Programa
    {
        public const string Nome = "DeskOS para PC";
        public static readonly string Dados = Environment.GetEnvironmentVariable("DESKOS_DADOS")
            ?? Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), "DeskOS");

        [STAThread]
        static void Main(string[] args)
        {
            // as DLLs do WebView2 moram dentro do .exe
            AppDomain.CurrentDomain.AssemblyResolve += (_, e) =>
            {
                var b = Recurso(new AssemblyName(e.Name).Name + ".dll");
                return b == null ? null : Assembly.Load(b);
            };
            Application.EnableVisualStyles();
            Application.SetCompatibleTextRenderingDefault(false);
            string acao = args.Length > 0 ? args[0] : "";
            try
            {
                if (acao == "--desinstalar") { Instalador.Desinstala(); return; }
                if (acao == "--instalar") { Instalador.Instala(); return; }
                if (acao != "--abrir" && !Instalador.EstouInstalado)
                {
                    using (var d = new TelaInstalar())
                    {
                        var r = d.ShowDialog();
                        if (r == DialogResult.Cancel) return;
                        if (r == DialogResult.Yes)
                        {
                            Instalador.Instala();
                            Process.Start(Instalador.Exe);
                            return;
                        }
                    }
                }
            }
            catch (Exception e)
            {
                MessageBox.Show("Não deu certo: " + e.Message, Nome, MessageBoxButtons.OK, MessageBoxIcon.Error);
                return;
            }
            using (var unico = new Mutex(true, "DeskOS-PC-" + (Environment.GetEnvironmentVariable("DESKOS_DADOS") == null ? "app" : "teste"), out bool primeiro))
            {
                if (!primeiro) { TrazAberto(); return; }
                Abre();
            }
        }

        // fora do Main: só aqui as DLLs do WebView2 são carregadas
        static void Abre() { Application.Run(new Tela()); }

        static void TrazAberto()
        {
            int eu = Process.GetCurrentProcess().Id;
            foreach (var p in Process.GetProcessesByName(Process.GetCurrentProcess().ProcessName))
                if (p.Id != eu && p.MainWindowHandle != IntPtr.Zero)
                {
                    if (IsIconic(p.MainWindowHandle)) ShowWindow(p.MainWindowHandle, 9);
                    SetForegroundWindow(p.MainWindowHandle);
                }
        }

        public static byte[] Recurso(string nome)
        {
            using (var s = Assembly.GetExecutingAssembly().GetManifestResourceStream(nome))
            {
                if (s == null) return null;
                using (var m = new MemoryStream()) { s.CopyTo(m); return m.ToArray(); }
            }
        }

        public static Icon Icone(int lado = 32) => new Icon(new MemoryStream(Recurso("deskos.ico")), lado, lado);

        [DllImport("user32.dll")] static extern bool SetForegroundWindow(IntPtr h);
        [DllImport("user32.dll")] static extern bool ShowWindow(IntPtr h, int c);
        [DllImport("user32.dll")] static extern bool IsIconic(IntPtr h);
    }
}
