# sample results, saved list and own links for the screenshots
param([string]$Out)
$t = "`t"
$rows = @(
    "xray://a1f3c9d2e8b47a10${t}VERIFIED${t}84${t}DE${t}Germany${t}V2Ray vless-ws+tls de1.fastnet.example.com:443${t}VERIFIED in a browser, 1.4 MB/s${t}",
    "xray://b7e21c0f9a3d5521${t}VERIFIED${t}112${t}NL${t}Netherlands${t}V2Ray trojan-tcp nl.edge.example.com:443${t}VERIFIED in a browser, 812 KB/s${t}",
    "xray://c04d9e71b2f8a632${t}EXCELLENT${t}96${t}FI${t}Finland${t}V2Ray vless-grpc+reality 198.51.100.23:2053${t}real YouTube page OK, 1.1 MB/s${t}",
    "xray://d5a8f13c6e90b743${t}EXCELLENT${t}143${t}US${t}United States${t}V2Ray vmess-ws 198.51.100.91:80${t}real YouTube page OK, 640 KB/s${t}",
    "xray://e9b2c47a1d35f854${t}GOOD${t}188${t}FR${t}France${t}V2Ray shadowsocks 203.0.113.77:8388${t}real YouTube page OK, 420 KB/s, unstable${t}",
    "xray://f1c6d82b4a79e965${t}GOOD${t}205${t}GB${t}United Kingdom${t}V2Ray hysteria2 uk.node.example.com:443${t}real YouTube page OK${t}",
    "xray://a9d3e5f7c1b20a76${t}USABLE${t}312${t}TR${t}Turkey${t}V2Ray vless-tcp 203.0.113.140:8443${t}YouTube answers - page not confirmed${t}",
    "socks5://198.51.100.7:1080${t}GOOD${t}240${t}SG${t}Singapore${t}socks5://198.51.100.7:1080${t}real YouTube page OK, 230 KB/s${t}",
    "http://203.0.113.9:8080${t}USABLE${t}356${t}CA${t}Canada${t}http://203.0.113.9:8080${t}YouTube answers - page not confirmed${t}",
    "http://198.51.100.200:3128${t}BLOCKED${t}401${t}JP${t}Japan${t}http://198.51.100.200:3128${t}Blocked / challenge page${t}",
    "socks5://203.0.113.250:4145${t}DEAD${t}0${t}PL${t}Poland${t}socks5://203.0.113.250:4145${t}No HTTPS answer${t}"
)
[IO.File]::WriteAllText("$Out\servers.tsv", ($rows -join "`n"))
$vm = [Convert]::ToBase64String([Text.Encoding]::UTF8.GetBytes('{"v":"2","ps":"US","add":"198.51.100.91","port":"80","id":"5f0c2a8e-1b3d-4e5f-9a7b-3c2d1e0f9a8b","aid":"0","net":"ws","type":"none","host":"cdn.example.com","path":"/ws","tls":""}'))
$links = @(
    'vless://3b0f8a1e-5d3c-4f0e-9a5b-2c7d1e4f6a88@de1.fastnet.example.com:443?encryption=none&security=tls&sni=de1.fastnet.example.com&type=ws&path=%2Fdl#DE',
    'trojan://Xk29dfQp@nl.edge.example.com:443?security=tls&sni=nl.edge.example.com&type=tcp#NL',
    'vless://9c1e2d34-aaaa-4bbb-8ccc-1234567890ab@198.51.100.23:2053?encryption=none&security=reality&sni=www.microsoft.com&fp=chrome&pbk=jNXHt1yRo0vDuchQlIP6Z0ZvjT3KtzVI-T4E7RoLJS0&sid=6ba85179&type=grpc&serviceName=grpc#FI',
    ('vmess://' + $vm),
    'ss://YWVzLTI1Ni1nY206cGFzc3dvcmQ=@203.0.113.77:8388#FR',
    'hysteria2://pw123@uk.node.example.com:443?sni=uk.node.example.com#UK'
)
$saved = @('# Arena proxy list - saved by Arena-Chrome-Proxy.bat, best ping first')
$pings = 84, 96, 112, 143, 188, 205
$ccs = 'DE', 'FI', 'NL', 'US', 'FR', 'GB'
$order = 0, 2, 1, 3, 4, 5
for ($i = 0; $i -lt 6; $i++) { $saved += ('xray://' + ('{0:x16}' -f (1000 + $i)) + '|' + $pings[$i] + '|' + $ccs[$i] + '|2026-12-2' + (1 + ($i % 2)) + ' 1' + $i + ':2' + $i + '|' + $links[$order[$i]]) }
$saved += 'socks5://198.51.100.7:1080|240|SG|2026-12-20 18:04'
$saved += 'http://203.0.113.9:8080|99999|CA|2026-12-18 09:12'
Set-Content -Path "$Out\app\Arena-Saved-Proxies.txt" -Value $saved -Encoding ASCII
Set-Content -Path "$Out\app\Arena-My-Configs.txt" -Value @($links[0], $links[1], $links[2]) -Encoding ASCII
Set-Content -Path "$Out\app\Arena-Chrome-Proxy.bat" -Value '@echo off' -Encoding ASCII
