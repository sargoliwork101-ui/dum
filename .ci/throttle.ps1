# Temporary: a local relay that freezes each connection after a few KB from the
# server, like the throttling of "graylisted" addresses reported in Iran.
param([int]$Port, [string]$Target, [int]$TargetPort, [int]$Limit = 14000)
Add-Type -TypeDefinition @'
using System; using System.Net; using System.Net.Sockets; using System.Threading.Tasks;
public static class Freeze {
  public static void Run(int port, string host, int hport, long limit) {
    var l = new TcpListener(IPAddress.Loopback, port); l.Start();
    while (true) { var c = l.AcceptTcpClient(); Task.Run(() => Handle(c, host, hport, limit)); }
  }
  static async Task Handle(TcpClient c, string host, int hport, long limit) {
    try {
      using (c) using (var s = new TcpClient()) {
        await s.ConnectAsync(host, hport);
        var cs = c.GetStream(); var ss = s.GetStream();
        var up = cs.CopyToAsync(ss);
        var buf = new byte[1400]; long sent = 0; int n;
        while ((n = await ss.ReadAsync(buf, 0, buf.Length)) > 0) {
          if (sent >= limit) continue;
          int k = (int)Math.Min(n, limit - sent); await cs.WriteAsync(buf, 0, k); sent += k;
        }
        await up;
      }
    } catch { }
  }
}
'@
[Freeze]::Run($Port, $Target, $TargetPort, $Limit)
