"""Whitelist-based parser for the share links understood by Xray.

Only fields which have an explicit Xray representation are copied into an
outbound.  In particular, this module never copies an arbitrary JSON object
from a link into a configuration file.
"""

from __future__ import annotations

import base64
import binascii
import hashlib
import ipaddress
import json
import re
from typing import Any, Dict, List, Optional, Tuple
from urllib.parse import unquote

from .models import Server


class ShareLinkError(ValueError):
    """A share link is incomplete or contains an unsupported setting."""


_SHARE_SCHEMES = ("vless", "vmess", "trojan", "ss", "hysteria2", "hy2")
_HOST_RE = re.compile(r"^[A-Za-z0-9_][A-Za-z0-9._-]*$")
_NUM_RE = re.compile(r"^\d{1,4}(-\d{1,4})?$")
_PACKETS_RE = re.compile(r"^(tlshello|[1-9]\d{0,2}(-\d{1,3})?)$")
_HEX64_RE = re.compile(r"^[0-9A-Fa-f]{64}$")
_UUID_RE = re.compile(
    r"^[0-9A-Fa-f]{8}-?[0-9A-Fa-f]{4}-?[0-9A-Fa-f]{4}-?"
    r"[0-9A-Fa-f]{4}-?[0-9A-Fa-f]{12}$"
)

# Native names in the pinned Xray build.  REALITY deliberately uses a smaller
# set because it needs a current browser ClientHello.
_NATIVE_FINGERPRINTS = {
    "hellogolang",
    "hellorandomized",
    "hellorandomizedalpn",
    "hellorandomizednoalpn",
    "hellofirefox_auto",
    "hellofirefox_55",
    "hellofirefox_56",
    "hellofirefox_63",
    "hellofirefox_65",
    "hellofirefox_99",
    "hellofirefox_102",
    "hellofirefox_105",
    "hellofirefox_120",
    "hellofirefox_148",
    "hellochrome_auto",
    "hellochrome_58",
    "hellochrome_62",
    "hellochrome_70",
    "hellochrome_72",
    "hellochrome_83",
    "hellochrome_87",
    "hellochrome_96",
    "hellochrome_100",
    "hellochrome_102",
    "hellochrome_106_shuffle",
    "hellochrome_120",
    "hellochrome_131",
    "hellochrome_133",
    "hellochrome_155",
    "helloios_auto",
    "helloios_11_1",
    "helloios_12_1",
    "helloios_13",
    "helloios_14",
    "helloandroid_11_okhttp",
    "helloedge_85",
    "helloedge_106",
    "helloedge_auto",
    "hellosafari_16_0",
    "hellosafari_26_3",
    "hellosafari_auto",
    "hello360_auto",
    "hello360_7_5",
    "hello360_11_0",
    "helloqq_auto",
    "helloqq_11_1",
    "hellochrome_100_psk",
    "hellochrome_112_psk_shuf",
    "hellochrome_114_padding_psk_shuf",
    "hellochrome_115_pq",
    "hellochrome_115_pq_psk",
    "hellochrome_120_pq",
}
_REALITY_FINGERPRINTS = {
    "hellofirefox_120",
    "hellofirefox_148",
    "hellochrome_120",
    "hellochrome_131",
    "hellochrome_133",
    "hellochrome_155",
    "helloios_13",
    "helloios_14",
    "helloedge_106",
    "hellosafari_26_3",
    "hello360_11_0",
    "helloqq_11_1",
}
_FINGERPRINT_ALIASES = {
    "chrome",
    "firefox",
    "safari",
    "ios",
    "android",
    "edge",
    "360",
    "qq",
    "random",
    "randomized",
    "randomizednoalpn",
}

_IRAN_CIPHERS = (
    "TLS_AES_256_GCM_SHA384:TLS_CHACHA20_POLY1305_SHA256:"
    "TLS_AES_128_GCM_SHA256:TLS_ECDHE_ECDSA_WITH_AES_256_GCM_SHA384:"
    "TLS_ECDHE_RSA_WITH_AES_256_GCM_SHA384:TLS_ECDHE_ECDSA_WITH_AES_128_GCM_SHA256:"
    "TLS_ECDHE_RSA_WITH_AES_128_GCM_SHA256:TLS_ECDHE_ECDSA_WITH_CHACHA20_POLY1305_SHA256:"
    "TLS_ECDHE_RSA_WITH_CHACHA20_POLY1305_SHA256:TLS_ECDHE_ECDSA_WITH_AES_256_CBC_SHA:"
    "TLS_ECDHE_RSA_WITH_AES_256_CBC_SHA:TLS_ECDHE_ECDSA_WITH_AES_128_CBC_SHA256:"
    "TLS_ECDHE_RSA_WITH_AES_128_CBC_SHA256"
)


def decode_b64(value: str) -> str:
    """Decode padded/unpadded standard or URL-safe base64 text."""

    text = re.sub(r"\s", "", value or "").replace("-", "+").replace("_", "/")
    text = text.rstrip("=")
    if not text or len(text) % 4 == 1:
        raise ShareLinkError("Invalid base64 value")
    text += "=" * ((-len(text)) % 4)
    try:
        return base64.b64decode(text, validate=True).decode("utf-8")
    except (binascii.Error, UnicodeDecodeError, ValueError) as exc:
        raise ShareLinkError("Invalid base64 value") from exc


def clean_link(link: str) -> str:
    value = (link or "").strip()
    if not value or len(value) > 6000:
        raise ShareLinkError("The link is empty or too long")
    # A fragment is a display name, not part of the connection configuration.
    value = value.split("#", 1)[0].strip()
    if not value or any(ord(ch) < 32 or ord(ch) == 127 for ch in value):
        raise ShareLinkError("The link contains control characters")
    try:
        value.encode("ascii")
    except UnicodeEncodeError as exc:
        raise ShareLinkError("The link must contain ASCII URL characters") from exc
    return value


def short_hash(value: str) -> str:
    return hashlib.sha1(value.encode("utf-8")).hexdigest()[:16]


def is_public_host(host: str) -> bool:
    """Reject loopback, LAN, link-local and other non-public IP literals."""

    value = (host or "").strip().strip("[]")
    if not value or len(value) > 253:
        return False
    if ":" in value:
        if not re.match(r"^[0-9A-Fa-f:.]+$", value):
            return False
        try:
            address = ipaddress.ip_address(value)
        except ValueError:
            return False
        return not (
            address.is_loopback
            or address.is_private
            or address.is_link_local
            or address.is_unspecified
            or address.is_multicast
            or address.is_reserved
        )
    if re.match(r"^\d{1,3}(?:\.\d{1,3}){3}$", value):
        try:
            address = ipaddress.ip_address(value)
        except ValueError:
            return False
        return not (
            address.is_loopback
            or address.is_private
            or address.is_link_local
            or address.is_unspecified
            or address.is_multicast
            or address.is_reserved
        )
    if not _HOST_RE.match(value):
        return False
    lower = value.lower()
    if lower == "localhost" or lower.endswith(".localhost"):
        return False
    # Keep the same conservative domain checks as the legacy parser.  A DNS
    # name is not resolved here because public lists are untrusted input.
    return not re.match(
        r"^(127\.|10\.|0\.|192\.168\.|169\.254\.|"
        r"172\.(1[6-9]|2[0-9]|3[01])\.)",
        lower,
    )


def query_dict(query: str) -> Dict[str, str]:
    result: Dict[str, str] = {}
    for item in (query or "").split("&"):
        if "=" not in item:
            continue
        key, value = item.split("=", 1)
        key = key.lower()
        if key not in result:
            # Do not use unquote_plus: '+' is meaningful in ECH endpoint names
            # and in base64url values.
            result[key] = unquote(value)
    return result


def _text(q: Dict[str, str], key: str) -> str:
    return str(q.get(key, "") or "").strip()


def _valid_host_header(value: str) -> str:
    return value if re.match(r"^[A-Za-z0-9._:\[\]-]*$", value or "") else ""


def _valid_sni(value: str, addr: str) -> str:
    value = (value or "").strip()
    if not re.match(r"^[A-Za-z0-9._-]*$", value):
        value = ""
    if not value and re.match(r"^[A-Za-z]", addr or "") and ":" not in (addr or ""):
        value = addr
    return value


def get_link_ech(q: Dict[str, str], addr: str) -> str:
    """Return Xray's ECH value, or raise for an invalid non-empty value."""

    value = _text(q, "ech") or _text(q, "echconfiglist")
    if not value or value.lower() in {"0", "false", "none"}:
        return ""
    if "://" in value:
        match = re.match(
            r"^(?:(?P<name>[A-Za-z0-9._-]+)\+)?"
            r"(?P<scheme>udp|https|h2c)://"
            r"(?P<host>\[[0-9A-Fa-f:.]+\]|[A-Za-z0-9._-]+)"
            r"(?::(?P<port>\d{1,5}))?(?P<path>/dns-query)?$",
            value,
            re.IGNORECASE,
        )
        if not match:
            raise ShareLinkError("Invalid ECH endpoint")
        host = match.group("host")
        host_name = host.strip("[]")
        if not is_public_host(host_name):
            raise ShareLinkError("ECH endpoint must be a public host")
        name = match.group("name")
        if name and not is_public_host(name):
            raise ShareLinkError("Invalid ECH query name")
        port = match.group("port")
        if port and not (1 <= int(port) <= 65535):
            raise ShareLinkError("Invalid ECH port")
        scheme = match.group("scheme").lower()
        path = match.group("path") or ""
        if path and scheme == "udp":
            raise ShareLinkError("UDP ECH cannot use a DNS path")
        if not name:
            target = _text(q, "sni") or _text(q, "peer")
            if not re.match(r"^[A-Za-z0-9._-]*$", target):
                target = ""
            if not target:
                target = _text(q, "host").split(",")[0].strip()
                target = re.sub(r":\d+$", "", target)
            if not re.match(r"^[A-Za-z0-9._-]*$", target):
                target = ""
            if not target and re.match(r"^[A-Za-z]", addr or "") and ":" not in addr:
                target = addr
            if not re.match(r"^[A-Za-z0-9._-]+$", target):
                raise ShareLinkError("ECH needs a DNS query name")
        canonical = (name + "+" if name else "") + scheme + "://" + host
        if port:
            canonical += ":" + port
        if path:
            canonical += "/dns-query"
        return canonical

    # Xray uses standard padded base64 for a fixed ECH config.
    text = value.replace("-", "+").replace("_", "/").rstrip("=")
    if not text or len(text) % 4 == 1 or not re.match(r"^[A-Za-z0-9+/]+$", text):
        raise ShareLinkError("Invalid ECH base64 value")
    text += "=" * ((-len(text)) % 4)
    try:
        raw = base64.b64decode(text, validate=True)
    except (binascii.Error, ValueError) as exc:
        raise ShareLinkError("Invalid ECH base64 value") from exc
    if not 2 <= len(raw) <= 65535:
        raise ShareLinkError("Invalid ECH config length")
    return text


def get_fingerprint(value: str, reality: bool = False) -> str:
    fingerprint = (value or "").strip().lower()
    if fingerprint in _FINGERPRINT_ALIASES:
        return fingerprint
    if fingerprint in _NATIVE_FINGERPRINTS and (
        not reality or fingerprint in _REALITY_FINGERPRINTS
    ):
        return fingerprint
    if fingerprint == "unsafe" and not reality:
        return "unsafe"
    return "chrome"


def new_simple_fragment() -> Dict[str, Any]:
    return {
        "tcp": [
            {
                "type": "fragment",
                "settings": {"packets": "tlshello", "length": "100-200", "delay": "10-20"},
            }
        ]
    }


def new_iran_fragment() -> Dict[str, Any]:
    return {
        "tcp": [
            {
                "type": "fragment",
                "settings": {
                    "packets": "tlshello",
                    "lengths": ["0", "104", "1"],
                    "delays": ["0"],
                    "maxSplit": "0",
                },
            },
            {
                "type": "fragment",
                "settings": {
                    "packets": "1-1",
                    "lengths": ["114", "1"],
                    "delays": ["1"],
                    "maxSplit": "11",
                },
            },
        ]
    }


def _fragment_number(value: Any) -> Optional[str]:
    text = str(value).strip()
    return text if _NUM_RE.match(text) else None


def get_link_fragment(value: str) -> Optional[Dict[str, Any]]:
    """Extract only numeric FinalMask fragment layers from link JSON."""

    if not value:
        return None
    try:
        document = json.loads(value)
    except (TypeError, ValueError):
        return None
    if not isinstance(document, dict) or not isinstance(document.get("tcp"), list):
        return None
    layers: List[Dict[str, Any]] = []
    for layer in document["tcp"]:
        if not isinstance(layer, dict) or layer.get("type") != "fragment":
            continue
        raw_settings = layer.get("settings")
        if not isinstance(raw_settings, dict):
            return None
        settings: Dict[str, Any] = {"packets": "tlshello"}
        packets = raw_settings.get("packets", "tlshello")
        if not isinstance(packets, (str, int)) or not _PACKETS_RE.match(str(packets)):
            return None
        settings["packets"] = str(packets)
        for key in ("lengths", "delays"):
            if key not in raw_settings:
                continue
            raw_values = raw_settings[key]
            if not isinstance(raw_values, list) or not raw_values:
                return None
            values = []
            for item in raw_values:
                number = _fragment_number(item)
                if number is None:
                    return None
                values.append(number)
            settings[key] = values
        for key in ("length", "delay", "interval", "maxSplit"):
            if key not in raw_settings:
                continue
            number = _fragment_number(raw_settings[key])
            if number is None:
                return None
            settings["delay" if key == "interval" else key] = number
        last = settings.get("lengths", [settings.get("length")])[-1]
        if not last or last.startswith("0"):
            return None
        layers.append({"type": "fragment", "settings": settings})
    if not 1 <= len(layers) <= 3:
        return None
    # At least one layer must actually have been present in the source.
    if not any(layer.get("type") == "fragment" for layer in document["tcp"] if isinstance(layer, dict)):
        return None
    return {"tcp": layers}


def _cloudflare(addr: str, names: str) -> bool:
    if re.search(r"\.(workers\.dev|pages\.dev|trycloudflare\.com)\b", names or ""):
        return True
    if re.match(
        r"^(2606:4700|2803:f800|2405:b500|2405:8100|2a06:98c[0-7]|2c0f:f248|2400:cb00):",
        addr or "",
        re.IGNORECASE,
    ):
        return True
    return bool(
        re.match(
            r"^(104\.(1[6-9]|2[0-7])|172\.(6[4-9]|7[01])|162\.15[89]|"
            r"188\.114\.(9[6-9]|10\d|11[01])|141\.101\.(6[4-9]|[7-9]\d|1[01]\d|12[0-7])|"
            r"108\.162\.(19[2-9]|2\d\d)|190\.93\.(24\d|25[0-5])|"
            r"198\.41\.(12[89]|1[3-9]\d|2\d\d)|197\.234\.24[0-3]|"
            r"173\.245\.(4[89]|5\d|6[0-3])|103\.21\.24[4-7]|"
            r"103\.22\.20[0-3]|103\.31\.[4-7]|131\.0\.7[2-5])\.",
            addr or "",
        )
    )


def _add_xhttp_extra(settings: Dict[str, Any], extra: str) -> bool:
    if not extra.strip():
        return True
    try:
        document = json.loads(extra)
    except (TypeError, ValueError):
        return False
    if not isinstance(document, dict) or "downloadSettings" in document:
        return False
    # Only known scalar options and the two small structured options are
    # accepted.  Unknown keys are ignored rather than passed to Xray.
    scalar_keys = {
        "xPaddingBytes",
        "xPaddingObfsMode",
        "xPaddingKey",
        "xPaddingHeader",
        "xPaddingPlacement",
        "xPaddingMethod",
        "uplinkHTTPMethod",
        "sessionIDPlacement",
        "sessionIDKey",
        "sessionIDTable",
        "sessionIDLength",
        "seqPlacement",
        "seqKey",
        "uplinkDataPlacement",
        "uplinkDataKey",
        "uplinkChunkSize",
        "noGRPCHeader",
        "noSSEHeader",
        "scMaxEachPostBytes",
        "scMinPostsIntervalMs",
        "scStreamUpServerSecs",
        "scMaxBufferedPosts",
        "serverMaxHeaderBytes",
    }
    for key in scalar_keys:
        if key in document and isinstance(document[key], (str, int, bool)):
            settings[key] = document[key]
    if isinstance(document.get("xmux"), dict):
        mux = {}
        for key in (
            "maxConcurrency",
            "maxConnections",
            "cMaxReuseTimes",
            "hMaxRequestTimes",
            "hMaxReusableSecs",
            "hKeepAlivePeriod",
        ):
            value = document["xmux"].get(key)
            if isinstance(value, (int, bool)):
                mux[key] = value
        if mux:
            settings["xmux"] = mux
    if isinstance(document.get("headers"), dict):
        headers = {}
        for key, value in document["headers"].items():
            if key != "host" and re.match(r"^[A-Za-z0-9-]+$", key) and isinstance(value, str):
                if not re.search(r"[\r\n]", value):
                    headers[key] = value
        if headers:
            settings["headers"] = headers
    return True


def new_v2_stream(q: Dict[str, str], addr: str, frag: bool = False) -> Optional[Dict[str, Any]]:
    network = _text(q, "type").lower()
    if network in {"", "tcp", "raw", "none"}:
        network = "raw"
    elif network == "splithttp":
        network = "xhttp"
    if network not in {"raw", "ws", "grpc", "xhttp", "httpupgrade"}:
        return None
    security = _text(q, "security").lower()
    if security in {"", "none", "false"}:
        security = "none"
    if security not in {"none", "tls", "reality"}:
        return None
    stream: Dict[str, Any] = {"network": network, "security": security}
    path = _text(q, "path")
    host_header = _valid_host_header(_text(q, "host").split(",")[0].strip())

    if network == "raw" and _text(q, "headertype") == "http":
        hosts = [
            item.strip()
            for item in _text(q, "host").split(",")
            if re.match(r"^[A-Za-z0-9._:-]+$", item.strip())
        ]
        paths = [item for item in _text(q, "path").split(",") if item] or ["/"]
        request: Dict[str, Any] = {"version": "1.1", "method": "GET", "path": paths}
        if hosts:
            request["headers"] = {"Host": hosts}
        stream["rawSettings"] = {"header": {"type": "http", "request": request}}
    elif network == "ws":
        stream["wsSettings"] = {"path": path, "host": host_header}
    elif network == "httpupgrade":
        stream["httpupgradeSettings"] = {"path": path, "host": host_header}
    elif network == "grpc":
        stream["grpcSettings"] = {
            "serviceName": _text(q, "servicename"),
            "authority": _text(q, "authority"),
            "multiMode": "multi" in _text(q, "mode").lower(),
        }
    elif network == "xhttp":
        mode = _text(q, "mode").lower()
        if mode not in {"auto", "packet-up", "stream-up", "stream-one"}:
            mode = "auto"
        xhttp: Dict[str, Any] = {"path": path, "host": host_header, "mode": mode}
        if not _add_xhttp_extra(xhttp, _text(q, "extra")):
            return None
        stream["xhttpSettings"] = xhttp

    own_fragment = get_link_fragment(_text(q, "fm"))
    if security == "none":
        return stream
    sni = _text(q, "sni") or _text(q, "peer")
    if not sni:
        sni = re.sub(r":\d+$", "", host_header)
    sni = _valid_sni(sni, addr)

    if security == "reality":
        if network not in {"raw", "xhttp", "grpc"}:
            return None
        public_key = _text(q, "pbk").replace("+", "-").replace("/", "_").rstrip("=")
        short_id = _text(q, "sid")
        if (
            not sni
            or not re.match(r"^[A-Za-z0-9_-]{43}$", public_key)
            or not re.match(r"^([0-9A-Fa-f]{2}){0,8}$", short_id)
        ):
            return None
        reality: Dict[str, Any] = {
            "serverName": sni,
            "publicKey": public_key,
            "shortId": short_id,
            "fingerprint": get_fingerprint(_text(q, "fp"), True),
        }
        spider_x = _text(q, "spx")
        if spider_x:
            reality["spiderX"] = spider_x if spider_x.startswith("/") else "/" + spider_x
        pqv = _text(q, "pqv")
        if re.match(r"^[A-Za-z0-9_-]{2603}$", pqv):
            reality["mldsa65Verify"] = pqv
        stream["realitySettings"] = reality
        if own_fragment:
            stream["finalmask"] = own_fragment
        elif frag or '"fragment"' in _text(q, "fm"):
            stream["finalmask"] = new_simple_fragment()
        return stream

    tls: Dict[str, Any] = {"serverName": sni}
    fingerprint = get_fingerprint(_text(q, "fp"), False)
    alpn = [item.strip() for item in _text(q, "alpn").split(",") if item.strip() in {"h3", "h2", "http/1.1"}]
    pins = []
    for item in (_text(q, "pcs") + "," + _text(q, "pinsha256")).split(","):
        pin = item.replace(":", "").strip()
        if _HEX64_RE.match(pin):
            pins.append(pin)
    if pins:
        tls["pinnedPeerCertSha256"] = ",".join(pins)
    verify_name = _text(q, "vcn")
    if re.match(r"^[A-Za-z0-9._,*-]+$", verify_name):
        tls["verifyPeerCertByName"] = verify_name
    ech = get_link_ech(q, addr)
    if ech:
        tls["echConfigList"] = ech
    cipher_suites = _text(q, "cs")
    if not re.match(r"^[A-Z0-9_:]+$", cipher_suites):
        cipher_suites = ""
    if own_fragment:
        stream["finalmask"] = own_fragment
    elif frag and network in {"ws", "httpupgrade"} and _cloudflare(addr, sni + " " + host_header):
        fingerprint = "unsafe"
        if not cipher_suites:
            cipher_suites = _IRAN_CIPHERS
        if not alpn:
            alpn = ["http/1.1"]
        stream["finalmask"] = new_iran_fragment()
    elif frag or '"fragment"' in _text(q, "fm"):
        stream["finalmask"] = new_simple_fragment()
    if fingerprint == "unsafe" and cipher_suites:
        tls["cipherSuites"] = cipher_suites
    tls["fingerprint"] = fingerprint
    if alpn:
        tls["alpn"] = alpn
    stream["tlsSettings"] = tls
    return stream


def _valid_id(value: str) -> bool:
    return bool(
        value
        and not any(ord(ch) < 32 for ch in value)
        and (len(value) <= 30 or _UUID_RE.match(value))
    )


def _parse_ss(clean: str) -> Tuple[str, int, str, str, Dict[str, str]]:
    body = clean.split("://", 1)[1]
    if re.search(r"[?&]plugin=", body):
        raise ShareLinkError("Shadowsocks plugins are not supported")
    body = body.split("?", 1)[0].rstrip("/")
    if body.rfind("@") < 1:
        body = decode_b64(body)
        if body.rfind("@") < 1:
            raise ShareLinkError("Invalid Shadowsocks link")
    at = body.rfind("@")
    info = body[:at]
    try:
        info = unquote(info)
    except Exception:
        pass
    if ":" not in info:
        info = decode_b64(info)
    host_port = re.match(r"^(\[[^\]]*\]|[^:\[\]/]+):(\d{1,5})", body[at + 1 :])
    if not host_port or ":" not in info:
        raise ShareLinkError("Invalid Shadowsocks address")
    address = host_port.group(1).strip("[]")
    port = int(host_port.group(2))
    method, password = info.split(":", 1)
    return address, port, method.lower(), password, {}


def _vmess_query(document: Dict[str, Any]) -> Dict[str, str]:
    def text(key: str) -> str:
        value = document.get(key, "")
        return "" if value is None else str(value)

    q = {
        "type": text("net").lower(),
        "security": text("tls"),
        "host": text("host"),
        "path": text("path"),
        "sni": text("sni"),
        "alpn": text("alpn"),
        "fp": text("fp"),
        "scy": text("scy"),
        "ech": text("ech"),
        "echconfiglist": text("echConfigList"),
        "fm": text("fm"),
        "pcs": text("pcs"),
        "vcn": text("vcn"),
        "pinsha256": text("pinSHA256"),
    }
    network = q["type"]
    kind = text("type").lower()
    if network in {"", "tcp"} and kind == "http":
        q["headertype"] = "http"
    elif network == "grpc":
        q["servicename"] = q["path"]
        q["authority"] = q["host"]
        q["mode"] = kind
    elif network in {"xhttp", "splithttp"}:
        q["mode"] = kind
    return q


def parse_share_link(link: str, frag: bool = False) -> Server:
    """Parse one supported share link into a safe Xray outbound."""

    clean = clean_link(link)
    if "://" not in clean:
        raise ShareLinkError("Not a share link")
    protocol = clean.split("://", 1)[0].lower()
    if protocol == "hy2":
        protocol = "hysteria2"
    if protocol not in _SHARE_SCHEMES:
        raise ShareLinkError("Unsupported share-link protocol")

    address = ""
    port = 0
    user = ""
    method = ""
    q: Dict[str, str] = {}
    match = re.match(
        r"^(vless|vmess|trojan|hysteria2|hy2)://([^/?#]*)@"
        r"(\[[^\]]*\]|[^:/?#@\[\]]+)(?::(\d{1,5})(?:[,-]\d+)*)?"
        r"(?:/[^?#]*)?(?:\?(.*))?$",
        clean,
        re.IGNORECASE,
    )

    if protocol == "ss":
        address, port, method, user, q = _parse_ss(clean)
    elif protocol == "vmess" and not match:
        try:
            document = json.loads(decode_b64(clean.split("://", 1)[1].split("?", 1)[0]))
        except (ShareLinkError, ValueError) as exc:
            raise ShareLinkError("Invalid VMess JSON link") from exc
        if not isinstance(document, dict):
            raise ShareLinkError("Invalid VMess JSON link")
        address = str(document.get("add", "") or "").strip().strip("[]")
        port_text = str(document.get("port", "") or "")
        if not re.match(r"^\d{1,5}$", port_text):
            raise ShareLinkError("Invalid VMess port")
        port = int(port_text)
        user = str(document.get("id", "") or "").strip()
        q = _vmess_query(document)
    else:
        if not match:
            raise ShareLinkError("Invalid share-link address")
        user = unquote(match.group(2))
        address = match.group(3).strip("[]")
        if match.group(4):
            port = int(match.group(4))
        elif protocol == "hysteria2":
            port = 443
        q = query_dict(match.group(5) or "")

    if not is_public_host(address) or not 1 <= port <= 65535 or not user:
        raise ShareLinkError("Server host, port or credentials are invalid")

    udp = False
    if protocol == "vless":
        encryption = _text(q, "encryption") or "none"
        flow = _text(q, "flow").lower()
        if not _valid_id(user) or (
            encryption != "none"
            and not re.match(r"^mlkem768x25519plus\.[A-Za-z0-9._-]+$", encryption)
        ):
            raise ShareLinkError("Unsupported VLESS encryption or ID")
        if flow not in {"", "xtls-rprx-vision", "xtls-rprx-vision-udp443"}:
            raise ShareLinkError("Unsupported VLESS flow")
        stream = new_v2_stream(q, address, frag)
        if not stream or (stream["security"] == "none" and encryption == "none"):
            raise ShareLinkError("VLESS requires TLS, REALITY or encryption")
        if stream["network"] != "raw" and encryption == "none":
            flow = ""
        outbound: Dict[str, Any] = {
            "protocol": "vless",
            "settings": {
                "address": address,
                "port": port,
                "id": user,
                "encryption": encryption,
                "flow": flow,
            },
            "streamSettings": stream,
        }
    elif protocol == "trojan":
        if not _text(q, "security"):
            q["security"] = "tls"
        stream = new_v2_stream(q, address, frag)
        if not stream or stream["security"] == "none":
            raise ShareLinkError("Trojan requires TLS or REALITY")
        outbound = {
            "protocol": "trojan",
            "settings": {"address": address, "port": port, "password": user},
            "streamSettings": stream,
        }
    elif protocol == "vmess":
        security = _text(q, "scy").lower()
        if security not in {"aes-128-gcm", "chacha20-poly1305", "auto", "none", "zero"}:
            security = "auto"
        stream = new_v2_stream(q, address, frag)
        if not stream or not _valid_id(user):
            raise ShareLinkError("Invalid VMess ID or stream")
        outbound = {
            "protocol": "vmess",
            "settings": {
                "address": address,
                "port": port,
                "id": user,
                "security": security,
            },
            "streamSettings": stream,
        }
    elif protocol == "ss":
        allowed_methods = {
            "aes-128-gcm",
            "aes-256-gcm",
            "chacha20-poly1305",
            "chacha20-ietf-poly1305",
            "xchacha20-poly1305",
            "xchacha20-ietf-poly1305",
        }
        if method not in allowed_methods:
            match_2022 = re.match(
                r"^2022-blake3-(aes-128-gcm|aes-256-gcm|chacha20-poly1305)$", method
            )
            if not match_2022:
                raise ShareLinkError("Unsupported Shadowsocks method")
            length = 16 if method == "2022-blake3-aes-128-gcm" else 32
            keys = user.split(":")
            if method == "2022-blake3-chacha20-poly1305" and len(keys) > 1:
                raise ShareLinkError("Invalid Shadowsocks 2022 keys")
            for key in keys:
                try:
                    raw = base64.b64decode(key + "=" * ((-len(key)) % 4), validate=True)
                except (binascii.Error, ValueError) as exc:
                    raise ShareLinkError("Invalid Shadowsocks 2022 key") from exc
                if len(raw) != length:
                    raise ShareLinkError("Invalid Shadowsocks 2022 key length")
        outbound = {
            "protocol": "shadowsocks",
            "settings": {
                "address": address,
                "port": port,
                "method": method,
                "password": user,
            },
        }
    elif protocol == "hysteria2":
        sni = _text(q, "sni") or _text(q, "peer")
        if not re.match(r"^[A-Za-z0-9._-]*$", sni):
            sni = ""
        tls: Dict[str, Any] = {"serverName": sni, "alpn": ["h3"]}
        pins = []
        for item in (_text(q, "pcs") + "," + _text(q, "pinsha256")).split(","):
            pin = item.replace(":", "").strip()
            if _HEX64_RE.match(pin):
                pins.append(pin)
        if pins:
            tls["pinnedPeerCertSha256"] = ",".join(pins)
        verify_name = _text(q, "vcn")
        if re.match(r"^[A-Za-z0-9._,*-]+$", verify_name):
            tls["verifyPeerCertByName"] = verify_name
        ech = get_link_ech(q, address)
        if ech:
            tls["echConfigList"] = ech
        stream = {
            "network": "hysteria",
            "security": "tls",
            "tlsSettings": tls,
            "hysteriaSettings": {"version": 2, "auth": user},
        }
        obfs = _text(q, "obfs").lower()
        mask: Dict[str, Any] = {}
        if obfs and obfs != "none":
            if obfs not in {"salamander", "gecko"} or not _text(q, "obfs-password"):
                raise ShareLinkError("Unsupported Hysteria2 obfuscation")
            obfs_settings: Dict[str, Any] = {"password": _text(q, "obfs-password")}
            if obfs == "gecko":
                minimum, maximum = 512, 1200
                min_text, max_text = _text(q, "minpacketsize"), _text(q, "maxpacketsize")
                if min_text or max_text:
                    if (
                        not min_text
                        or not max_text
                        or not re.match(r"^\d{1,4}$", min_text)
                        or not re.match(r"^\d{1,4}$", max_text)
                    ):
                        raise ShareLinkError("Invalid Gecko packet range")
                    minimum, maximum = int(min_text), int(max_text)
                    if minimum < 1 or maximum > 2048 or minimum > maximum:
                        raise ShareLinkError("Invalid Gecko packet range")
                # This is the Xray Salamander UDP mask mapping used by the
                # legacy version; it is not a claim of identical Gecko wire
                # interoperability with native Hysteria2 clients.
                obfs_settings["packetSize"] = "%d-%d" % (minimum, maximum)
            mask["udp"] = [{"type": "salamander", "settings": obfs_settings}]
        if mask:
            stream["finalmask"] = mask
        outbound = {
            "protocol": "hysteria",
            "settings": {"version": 2, "address": address, "port": port},
            "streamSettings": stream,
        }
        udp = True
    else:
        raise ShareLinkError("Unsupported share-link protocol")

    security = "none"
    network = "raw"
    sni = ""
    stream = outbound.get("streamSettings")
    if stream:
        security = stream.get("security", "none")
        network = stream.get("network", "raw")
        if stream.get("realitySettings"):
            sni = stream["realitySettings"].get("serverName", "")
        elif stream.get("tlsSettings"):
            sni = stream["tlsSettings"].get("serverName", "")
    network_name = "tcp" if network == "raw" else network
    if protocol == "vless" and security == "reality":
        category = 2
        kind = "reality-" + network_name
        if outbound["settings"].get("flow"):
            category, kind = 1, "reality"
    elif security == "reality":
        category, kind = 2, protocol + "-reality"
    elif protocol == "vless" and security == "none":
        category, kind = 2, "vless-pq"
    elif protocol == "vless":
        category = 4 if network == "raw" else 3
        kind = network_name + "-tls"
    elif protocol == "trojan":
        category = 4 if network == "raw" else 3
        kind = "trojan-" + network_name
    elif protocol == "hysteria2":
        category, kind = 3, "hy2"
        if _text(q, "obfs").lower() == "gecko":
            kind = "hy2-gecko"
        if _text(q, "ech") or _text(q, "echconfiglist"):
            kind += "+ech"
    elif protocol == "vmess":
        category = 6 if security != "tls" else 4
        kind = "vmess-" + network_name
    else:
        category, kind = 5, "ss"
    if security == "tls" and (
        _text(q, "insecure") == "1" or _text(q, "allowinsecure") == "1"
    ):
        category = 6
    show = re.sub(r"^httpupgrade", "upgrade", kind)
    if frag:
        show += "+frag"
    label = "%s %s:%d" % (show, address, port)
    identifier = short_hash(clean) + ("-f" if frag else "")
    can_fragment = bool(
        (security == "reality" or (security == "tls" and protocol != "hysteria2"))
        and not _text(q, "fm")
    )
    return Server(
        id=identifier,
        name=label,
        kind="xray",
        address=address,
        port=port,
        link=clean,
        outbound=outbound,
        can_fragment=can_fragment,
        udp=udp,
        label=label,
    )


def parse_classic(link: str, allow_private: bool = False) -> Server:
    """Parse an HTTP or SOCKS5 URL without invoking a shell."""

    from urllib.parse import urlsplit

    value = (link or "").strip()
    try:
        parsed = urlsplit(value)
        scheme = parsed.scheme.lower()
        if scheme == "socks5h":
            scheme = "socks5"
        if scheme not in {"http", "socks5"} or not parsed.hostname:
            raise ShareLinkError("Expected an HTTP or SOCKS5 proxy URL")
        port = parsed.port if parsed.port is not None else (1080 if scheme == "socks5" else 80)
        if not 1 <= port <= 65535:
            raise ShareLinkError("Invalid proxy port")
        host = parsed.hostname.strip("[]")
        # Classic proxies entered by the user may be on a LAN.  Public list
        # imports use parse_share_link/extract_links and remain subject to the
        # public-host checks for share links.
        if any(ord(ch) < 32 for ch in host):
            raise ShareLinkError("Invalid proxy host")
        if not allow_private and not is_public_host(host):
            raise ShareLinkError("Public proxy lists cannot use a private host")
        identifier = short_hash(value.lower())
        return Server(
            id=identifier,
            name=value,
            kind=scheme,
            address=host,
            port=port,
            link=value,
        )
    except (ValueError, ShareLinkError) as exc:
        if isinstance(exc, ShareLinkError):
            raise
        raise ShareLinkError("Invalid proxy URL") from exc


def extract_links(text: str) -> List[str]:
    """Extract plain share/proxy links, including a base64-encoded list."""

    value = text or ""
    if not re.search(r"(?:vless|vmess|trojan|ss|hysteria2|hy2|http|socks5h?)://", value, re.IGNORECASE):
        try:
            value = decode_b64(value)
        except ShareLinkError:
            return []
    value = value.replace("&amp;", "&").replace("\\u0026", "&")
    found: List[str] = []
    pattern = re.compile(
        r"^(?:vless|vmess|trojan|ss|hysteria2|hy2|http|socks5h?)://\S.*$",
        re.IGNORECASE,
    )
    for line in re.split(r"[\r\n]+", value):
        candidate = line.strip().strip("\"'")
        if pattern.match(candidate):
            found.append(candidate)
    return found
