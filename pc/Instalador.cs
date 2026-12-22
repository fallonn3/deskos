using System;
using System.Diagnostics;
using System.Drawing;
using System.IO;
using System.Windows.Forms;
using Microsoft.Win32;

namespace DeskOS
{
    /// Instala só para o usuário atual: não pede senha de administrador.
    static class Instalador
    {
        // nos testes tudo vai para uma pasta à parte, sem tocar na instalação de verdade
        static readonly string Teste = Environment.GetEnvironmentVariable("DESKOS_DADOS");
        static readonly string Chave = @"Software\Microsoft\Windows\CurrentVersion\Uninstall\DeskOS-PC" + (Teste == null ? "" : "-teste");
        static string Lugar(Environment.SpecialFolder p) => Teste == null ? Environment.GetFolderPath(p) : Directory.CreateDirectory(Path.Combine(Teste, p.ToString())).FullName;
        static readonly string Pasta = Path.Combine(Lugar(Environment.SpecialFolder.LocalApplicationData), "Programs", "DeskOS");
        public static readonly string Exe = Path.Combine(Pasta, "DeskOS-PC.exe");
        static readonly string Menu = Path.Combine(Lugar(Environment.SpecialFolder.Programs), "DeskOS.lnk");
        static readonly string Mesa = Path.Combine(Lugar(Environment.SpecialFolder.DesktopDirectory), "DeskOS.lnk");

        public static bool EstouInstalado =>
            string.Equals(Path.GetFullPath(Application.ExecutablePath), Path.GetFullPath(Exe), StringComparison.OrdinalIgnoreCase);

        public static void Instala()
        {
            FechaAberto();
            Directory.CreateDirectory(Pasta);
            File.Copy(Application.ExecutablePath, Exe, true);
            // tira a marca "veio da internet" da cópia, senão o Windows pergunta toda vez
            try { DeleteFile(Exe + ":Zone.Identifier"); } catch { }
            Atalho(Menu);
            Atalho(Mesa);
            using (var k = Registry.CurrentUser.CreateSubKey(Chave))
            {
                k.SetValue("DisplayName", Programa.Nome);
                k.SetValue("DisplayVersion", Application.ProductVersion);
                k.SetValue("Publisher", "DeskOS");
                k.SetValue("DisplayIcon", Exe);
                k.SetValue("InstallLocation", Pasta);
                k.SetValue("UninstallString", "\"" + Exe + "\" --desinstalar");
                k.SetValue("NoModify", 1);
                k.SetValue("NoRepair", 1);
                k.SetValue("EstimatedSize", (int)(new FileInfo(Exe).Length / 1024));
            }
        }

        public static void Desinstala()
        {
            if (Teste == null && MessageBox.Show("Remover o DeskOS para PC deste computador?", Programa.Nome, MessageBoxButtons.YesNo, MessageBoxIcon.Question) != DialogResult.Yes) return;
            FechaAberto();
            File.Delete(Menu);
            File.Delete(Mesa);
            Registry.CurrentUser.DeleteSubKeyTree(Chave, false);
            // o .exe não consegue se apagar aberto: o cmd espera ele fechar. Só apaga arquivos deste app.
            var web = Path.Combine(Programa.Dados, "WebView2");
            Process.Start(new ProcessStartInfo("cmd.exe",
                "/c ping -n 3 127.0.0.1 >nul & del /q \"" + Exe + "\" & rmdir \"" + Pasta + "\" & rmdir /s /q \"" + web + "\"")
                { CreateNoWindow = true, UseShellExecute = false });
        }

        static void FechaAberto()
        {
            int eu = Process.GetCurrentProcess().Id;
            foreach (var p in Process.GetProcessesByName("DeskOS-PC"))
            {
                try
                {
                    if (p.Id == eu || !string.Equals(p.MainModule.FileName, Exe, StringComparison.OrdinalIgnoreCase)) continue;
                    p.CloseMainWindow();
                    if (!p.WaitForExit(4000)) p.Kill();
                    p.WaitForExit(2000);
                }
                catch { }
            }
        }

        static void Atalho(string onde)
        {
            dynamic shell = Activator.CreateInstance(Type.GetTypeFromProgID("WScript.Shell"));
            dynamic a = shell.CreateShortcut(onde);
            a.TargetPath = Exe;
            a.WorkingDirectory = Pasta;
            a.IconLocation = Exe + ",0";
            a.Description = "Mostra a mesa do iPhone neste computador";
            a.Save();
        }

        [System.Runtime.InteropServices.DllImport("kernel32.dll", CharSet = System.Runtime.InteropServices.CharSet.Unicode)]
        static extern bool DeleteFile(string nome);
    }

    /// Primeira abertura: instalar ou só usar.
    class TelaInstalar : Form
    {
        public TelaInstalar()
        {
            Text = Programa.Nome;
            Icon = Programa.Icone();
            AutoScaleDimensions = new SizeF(96, 96);
            AutoScaleMode = AutoScaleMode.Dpi;
            ClientSize = new Size(420, 330);
            FormBorderStyle = FormBorderStyle.FixedDialog;
            MaximizeBox = MinimizeBox = false;
            StartPosition = FormStartPosition.CenterScreen;
            BackColor = Color.FromArgb(18, 22, 46);
            ForeColor = Color.White;
            Font = new Font("Segoe UI", 10);

            var imagem = new PictureBox { Image = Image.FromStream(new MemoryStream(Programa.Recurso("marca.png"))), SizeMode = PictureBoxSizeMode.Zoom, Bounds = new Rectangle(166, 28, 88, 88) };
            var titulo = new Label { Text = "DeskOS para PC", Font = new Font("Segoe UI Semibold", 17), TextAlign = ContentAlignment.MiddleCenter, Bounds = new Rectangle(20, 126, 380, 38) };
            var texto = new Label { Text = "A mesa do iPhone neste computador, por Wi‑Fi,\ncom o mouse e o teclado daqui.", TextAlign = ContentAlignment.TopCenter, ForeColor = Color.FromArgb(190, 198, 225), Bounds = new Rectangle(20, 168, 380, 46) };
            var instala = Botao("Instalar", DialogResult.Yes, Color.FromArgb(62, 111, 255), new Rectangle(60, 226, 300, 42));
            var abre = Botao("Abrir sem instalar", DialogResult.No, Color.FromArgb(38, 45, 82), new Rectangle(60, 276, 300, 34));
            Controls.AddRange(new Control[] { imagem, titulo, texto, instala, abre });
            AcceptButton = instala;
        }

        static Button Botao(string t, DialogResult r, Color cor, Rectangle onde)
        {
            var b = new Button { Text = t, DialogResult = r, BackColor = cor, ForeColor = Color.White, FlatStyle = FlatStyle.Flat, Bounds = onde };
            b.FlatAppearance.BorderSize = 0;
            return b;
        }
    }
}
