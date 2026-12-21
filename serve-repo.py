#!/usr/bin/env python3
"""Serves ./bom-repo on :8099 and logs 'METHOD path status user-agent' to requests.log (one line per request)."""
import http.server, os, sys, functools
ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "bom-repo")
LOG = os.path.join(os.path.dirname(os.path.abspath(__file__)), "requests.log")
class H(http.server.SimpleHTTPRequestHandler):
    def log_message(self, fmt, *a): pass
    def log_request(self, code='-', size='-'):
        with open(LOG, "a") as f:
            f.write("%s %s %s %s\n" % (self.command, getattr(self, "path", "-"), code, ((getattr(self, "headers", None) and self.headers.get("User-Agent")) or "-")[:60]))
import socketserver
class Server(http.server.ThreadingHTTPServer):
    def server_bind(self):  # HTTPServer.server_bind calls socket.getfqdn(), which can block on reverse DNS
        socketserver.TCPServer.server_bind(self)
        self.server_name, self.server_port = "localhost", self.server_address[1]
Server(("127.0.0.1", 8099), functools.partial(H, directory=ROOT)).serve_forever()
