# Temporary: local relays in front of one Xray server, each limited to its own
# speed per connection (and, for some, with extra delay before each request),
# so that the test knows which server is really fast.
Add-Type -TypeDefinition @'
using System;
using System.Diagnostics;
using System.Net;
using System.Net.Sockets;
using System.Threading;
using System.Threading.Tasks;
public static class Throttle {
    public static void Start(int port, int hport, long rate, int delayMs) {
        var listener = new TcpListener(IPAddress.Loopback, port);
        listener.Start(500);
        var t = new Thread(() => {
            while (true) {
                var client = listener.AcceptTcpClient();
                var ignored = Handle(client, hport, rate, delayMs);
            }
        });
        t.IsBackground = true;
        t.Start();
    }
    static async Task Handle(TcpClient client, int hport, long rate, int delayMs) {
        try {
            using (client)
            using (var server = new TcpClient()) {
                await server.ConnectAsync("127.0.0.1", hport);
                client.NoDelay = true; server.NoDelay = true;
                var cs = client.GetStream(); var ss = server.GetStream();
                var up = Pump(cs, ss, 0, delayMs);
                var down = Pump(ss, cs, rate, 0);
                await Task.WhenAny(up, down);
            }
        } catch { }
    }
    static async Task Pump(NetworkStream from, NetworkStream to, long rate, int delayMs) {
        var buffer = new byte[4096];
        long sent = 0;
        var clock = Stopwatch.StartNew();
        int n;
        while ((n = await from.ReadAsync(buffer, 0, buffer.Length)) > 0) {
            if (delayMs > 0) await Task.Delay(delayMs);
            await to.WriteAsync(buffer, 0, n);
            if (rate > 0) {
                sent += n;
                double ahead = sent * 1000.0 / rate - clock.Elapsed.TotalMilliseconds;
                if (ahead > 10) await Task.Delay((int)ahead);
                else if (ahead < -500) { clock.Restart(); sent = 0; }
            }
        }
    }
}
'@
[Throttle]::Start(19170, 19001, 71680, 0)       # 70 KB/s
[Throttle]::Start(19190, 19001, 92160, 0)       # 90 KB/s
[Throttle]::Start(19140, 19001, 409600, 5)      # 400 KB/s, answers quickly
[Throttle]::Start(19120, 19001, 2097152, 120)   # 2 MB/s, answers slowly
'relays ready'
while ($true) { Start-Sleep -Seconds 60 }
