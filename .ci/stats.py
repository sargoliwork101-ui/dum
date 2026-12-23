# Xray's /debug/vars with a moving download rate, for the live meter.
import http.server, json, math, os, random, sys, time
state = {'down': 0, 'up': 0, 'last': time.time(), 't0': time.time()}
class H(http.server.BaseHTTPRequestHandler):
    def do_GET(self):
        now = time.time(); dt = now - state['last']; state['last'] = now
        t = now - state['t0']
        rate = 900000 * (1 + 0.55 * math.sin(t / 2.0)) + 250000 * math.sin(t * 1.7) + random.uniform(-90000, 90000)
        state['down'] += int(max(rate, 40000) * dt); state['up'] += int(45000 * dt)
        body = json.dumps({'stats': {'inbound': {'in0': {'downlink': state['down'], 'uplink': state['up']}}}}).encode()
        self.send_response(200); self.send_header('Content-Length', str(len(body))); self.end_headers(); self.wfile.write(body)
    def log_message(self, *a):
        pass
srv = http.server.HTTPServer(('127.0.0.1', 0), H)
d = sys.argv[1]
open(os.path.join(d, 'stats.pid'), 'w').write(str(os.getpid()))
open(os.path.join(d, 'stats.port'), 'w').write(str(srv.server_port))
srv.serve_forever()
