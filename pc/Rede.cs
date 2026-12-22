using System;
using System.Collections.Generic;
using System.Linq;
using System.Net;
using System.Net.NetworkInformation;
using System.Net.Sockets;
using System.Text;
using System.Threading.Tasks;

namespace DeskOS
{
    /// Acha o iPhone: pergunta a cada endereço da rede de casa se ele tem o DeskOS aberto.
    static class Rede
    {
        public static async Task<List<string>> Procura(string ultimo)
        {
            if (!string.IsNullOrEmpty(ultimo) && await EhDeskOS(ultimo)) return new List<string> { ultimo };
            var alvos = Vizinhos();
            var r = await Task.WhenAll(alvos.Select(async ip => await EhDeskOS(ip) ? ip : null));
            return r.Where(x => x != null).ToList();
        }

        static List<string> Vizinhos()
        {
            var lista = new List<string>();
            foreach (var n in NetworkInterface.GetAllNetworkInterfaces())
            {
                if (n.OperationalStatus != OperationalStatus.Up) continue;
                if (n.NetworkInterfaceType != NetworkInterfaceType.Ethernet && n.NetworkInterfaceType != NetworkInterfaceType.GigabitEthernet
                    && n.NetworkInterfaceType != NetworkInterfaceType.Wireless80211) continue;
                foreach (var u in n.GetIPProperties().UnicastAddresses)
                {
                    if (u.Address.AddressFamily != AddressFamily.InterNetwork) continue;
                    var b = u.Address.GetAddressBytes();
                    // só redes particulares (casa, roteador do iPhone); nunca varre endereço público
                    bool casa = b[0] == 192 && b[1] == 168 || b[0] == 10 || b[0] == 172 && b[1] >= 16 && b[1] < 32;
                    if (!casa) continue;
                    for (int i = 1; i < 255; i++)
                        lista.Add(b[0] + "." + b[1] + "." + b[2] + "." + i);
                }
            }
            return lista.Distinct().Take(254 * 3).ToList();
        }

        public static async Task<bool> EhDeskOS(string ip)
        {
            using (var c = new TcpClient())
            {
                try
                {
                    var liga = c.ConnectAsync(ip, 8080);
                    if (await Task.WhenAny(liga, Task.Delay(1500)) != liga) { Ignora(liga); return false; }
                    await liga;
                    var s = c.GetStream();
                    var pedido = Encoding.ASCII.GetBytes("GET /deskos.json HTTP/1.1\r\nHost: " + ip + "\r\nConnection: close\r\n\r\n");
                    await s.WriteAsync(pedido, 0, pedido.Length);
                    var buf = new byte[4096];
                    int n = 0;
                    var fim = Task.Delay(2000);
                    while (n < buf.Length)
                    {
                        var le = s.ReadAsync(buf, n, buf.Length - n);
                        if (await Task.WhenAny(le, fim) != le) { Ignora(le); break; }
                        int k = await le;
                        if (k == 0) break;
                        n += k;
                        if (Encoding.UTF8.GetString(buf, 0, n).Contains("\"app\":\"DeskOS\"")) return true;
                    }
                }
                catch { }
                return false;
            }
        }

        static void Ignora(Task t) => t.ContinueWith(x => { var _ = x.Exception; }, TaskContinuationOptions.OnlyOnFaulted);

        /// Endereço digitado à mão: só IPv4 de rede particular.
        public static bool Valido(string ip) =>
            IPAddress.TryParse(ip, out var a) && a.AddressFamily == AddressFamily.InterNetwork && ip.Split('.').Length == 4;
    }
}
