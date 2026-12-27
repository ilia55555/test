"""AR test app: draws a 3D cube on an ArUco marker.
Camera source:
  python ar_app.py --phone      show a QR; scan it with SecretChat (Android) and
                                the phone camera streams here automatically
  python ar_app.py 0            webcam index
  python ar_app.py http://192.168.1.5:8080/video   phone stream URL (IP Webcam)
Generate a marker:  python ar_app.py --marker
"""
import secrets
import socket
import struct
import sys
import threading
import cv2
import numpy as np

DICT = cv2.aruco.getPredefinedDictionary(cv2.aruco.DICT_4X4_50)
MARKER_LEN = 0.05  # meters


def save_marker():
    img = cv2.aruco.generateImageMarker(DICT, 0, 400)
    img = cv2.copyMakeBorder(img, 50, 50, 50, 50, cv2.BORDER_CONSTANT, value=255)
    cv2.imwrite("marker_0.png", img)
    print("marker_0.png saved - print it or show it on a screen.")


def draw_cube(frame, rvec, tvec, K, dist):
    s = MARKER_LEN / 2
    pts = np.float32([[-s, -s, 0], [s, -s, 0], [s, s, 0], [-s, s, 0],
                      [-s, -s, 2 * s], [s, -s, 2 * s], [s, s, 2 * s], [-s, s, 2 * s]])
    img_pts, _ = cv2.projectPoints(pts, rvec, tvec, K, dist)
    p = np.int32(img_pts).reshape(-1, 2)
    cv2.drawContours(frame, [p[:4]], -1, (0, 255, 0), -1)
    for i, j in zip(range(4), range(4, 8)):
        cv2.line(frame, tuple(p[i]), tuple(p[j]), (255, 0, 0), 3)
    cv2.drawContours(frame, [p[4:]], -1, (0, 0, 255), 3)


def lan_ips():
    """All private IPv4 addresses of this PC (Wi-Fi/Ethernet first, VPN-ish last)."""
    import ipaddress
    found = set()
    try:
        for info in socket.getaddrinfo(socket.gethostname(), None, socket.AF_INET):
            found.add(info[4][0])
    except OSError:
        pass
    s = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
    try:
        s.connect(("10.255.255.255", 1))  # no packet is sent
        found.add(s.getsockname()[0])
    except OSError:
        pass
    finally:
        s.close()
    ips = [ip for ip in found if ipaddress.ip_address(ip).is_private and not ip.startswith("127.")]
    rank = lambda ip: (0 if ip.startswith("192.168.") else 1 if ip.startswith("172.") else 2, ip)
    return sorted(ips, key=rank)[:4]


def adb_reverse(port):
    """USB: let the phone reach this PC at 127.0.0.1:port (needs adb + USB debugging)."""
    import shutil
    import subprocess
    adb = shutil.which("adb") or str(__import__("pathlib").Path(__file__).with_name("platform-tools") / "adb")
    try:
        r = subprocess.run([adb, "reverse", f"tcp:{port}", f"tcp:{port}"], capture_output=True, timeout=10)
        return r.returncode == 0
    except (OSError, subprocess.SubprocessError):
        return False


class PhoneLink:
    """TCP receiver for SecretChat ArLinkActivity: token handshake + JPEG frames."""

    def __init__(self):
        self.token = secrets.token_hex(16)
        self.srv = socket.socket(socket.AF_INET, socket.SOCK_STREAM)
        self.srv.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1)
        self.srv.bind(("0.0.0.0", 0))
        self.srv.listen(1)
        port = self.srv.getsockname()[1]
        self.usb = adb_reverse(port)
        hosts = (["127.0.0.1"] if self.usb else []) + lan_ips()
        self.payload = f"secretchat-ar://{','.join(hosts) or '127.0.0.1'}:{port}/{self.token}"
        print("USB (adb reverse):", "on" if self.usb else "off", "| hosts:", hosts)
        self.frame = None
        self.connected = False
        threading.Thread(target=self._serve, daemon=True).start()

    @staticmethod
    def _recv(conn, n):
        buf = b""
        while len(buf) < n:
            chunk = conn.recv(n - len(buf))
            if not chunk:
                raise ConnectionError
            buf += chunk
        return buf

    def _serve(self):
        while True:
            conn, _ = self.srv.accept()
            try:
                conn.settimeout(5)
                line = b""
                while not line.endswith(b"\n") and len(line) < 100:
                    line += self._recv(conn, 1)
                if not secrets.compare_digest(line.strip(), f"SCAR1 {self.token}".encode()):
                    conn.close()
                    continue
                conn.sendall(b"OK\n")
                conn.settimeout(10)
                self.connected = True
                while True:
                    (size,) = struct.unpack(">i", self._recv(conn, 4))
                    if not 0 < size < 8_000_000:
                        break
                    img = cv2.imdecode(np.frombuffer(self._recv(conn, size), np.uint8), cv2.IMREAD_COLOR)
                    if img is not None:
                        self.frame = img
            except (OSError, ConnectionError, struct.error):
                pass
            finally:
                self.connected = False
                conn.close()

    def qr_image(self):
        qr = cv2.QRCodeEncoder.create().encode(self.payload)
        qr = cv2.resize(qr, (480, 480), interpolation=cv2.INTER_NEAREST)
        img = cv2.copyMakeBorder(qr, 40, 90, 40, 40, cv2.BORDER_CONSTANT, value=255)
        img = cv2.cvtColor(img, cv2.COLOR_GRAY2BGR)
        cv2.putText(img, "Scan with SecretChat", (60, 600), cv2.FONT_HERSHEY_SIMPLEX, 1, (0, 0, 0), 2)
        return img

    def read(self):
        f = self.frame
        return (f is not None), (None if f is None else f.copy())


def draw_pyramid(frame, rvec, tvec, K, dist):
    s = MARKER_LEN / 2
    pts = np.float32([[-s, -s, 0], [s, -s, 0], [s, s, 0], [-s, s, 0], [0, 0, 3 * s]])
    p = np.int32(cv2.projectPoints(pts, rvec, tvec, K, dist)[0]).reshape(-1, 2)
    cv2.drawContours(frame, [p[:4]], -1, (0, 200, 255), -1)
    for i in range(4):
        cv2.fillConvexPoly(frame, np.array([p[i], p[(i + 1) % 4], p[4]]), (40 + 50 * i, 80, 255 - 40 * i))
        cv2.line(frame, tuple(p[i]), tuple(p[4]), (0, 0, 0), 2)


def draw_axes(frame, rvec, tvec, K, dist):
    cv2.drawFrameAxes(frame, K, dist, rvec, tvec, MARKER_LEN)


def draw_text3d(frame, rvec, tvec, K, dist):
    s = MARKER_LEN / 2
    p = np.int32(cv2.projectPoints(np.float32([[0, 0, 2 * s]]), rvec, tvec, K, dist)[0]).reshape(-1, 2)[0]
    cv2.putText(frame, "Hello AR", (int(p[0]) - 80, int(p[1])), cv2.FONT_HERSHEY_DUPLEX, 1.2, (0, 0, 0), 5)
    cv2.putText(frame, "Hello AR", (int(p[0]) - 80, int(p[1])), cv2.FONT_HERSHEY_DUPLEX, 1.2, (0, 255, 255), 2)


MODELS = {ord("1"): ("Cube", draw_cube), ord("2"): ("Pyramid", draw_pyramid),
          ord("3"): ("Axes", draw_axes), ord("4"): ("Text", draw_text3d)}


def main():
    if "--marker" in sys.argv:
        return save_marker()
    src = sys.argv[1] if len(sys.argv) > 1 else "--phone"
    link = None
    if src == "--phone":
        link = PhoneLink()
        print("Scan this QR with SecretChat:", link.payload)
        qr = link.qr_image()
        while link.frame is None:
            cv2.imshow("AR Test (q = quit)", qr)
            if cv2.waitKey(100) & 0xFF == ord("q"):
                return
        cap = link
    else:
        if src.isdigit():
            src = int(src)
        cap = cv2.VideoCapture(src)
        if not cap.isOpened():
            sys.exit(f"Cannot open camera: {src}")
    active = {ord("1")}
    detector = cv2.aruco.ArucoDetector(DICT, cv2.aruco.DetectorParameters())
    s = MARKER_LEN / 2
    obj = np.float32([[-s, s, 0], [s, s, 0], [s, -s, 0], [-s, -s, 0]])
    while True:
        ok, frame = cap.read()
        if not ok:
            break
        h, w = frame.shape[:2]
        K = np.float32([[w, 0, w / 2], [0, w, h / 2], [0, 0, 1]])  # rough guess
        dist = np.zeros(5)
        corners, ids, _ = detector.detectMarkers(frame)
        if ids is not None:
            cv2.aruco.drawDetectedMarkers(frame, corners, ids)
            for c in corners:
                ok, rvec, tvec = cv2.solvePnP(obj, c[0], K, dist)
                if ok:
                    for name in active:
                        MODELS[name][1](frame, rvec, tvec, K, dist)
        else:
            cv2.putText(frame, "No marker: show marker_0.png to the camera", (15, h - 20),
                        cv2.FONT_HERSHEY_SIMPLEX, 0.8, (0, 0, 255), 2)
        names = " + ".join(MODELS[k][0] for k in active) or "none"
        cv2.putText(frame, f"Objects: {names}  |  1 Cube 2 Pyramid 3 Axes 4 Text (toggle)  q quit",
                    (15, 30), cv2.FONT_HERSHEY_SIMPLEX, 0.6, (0, 255, 0), 2)
        cv2.imshow("AR Test (q = quit)", frame)
        key = cv2.waitKey(1) & 0xFF
        if key == ord("q"):
            break
        if key in MODELS:
            active.symmetric_difference_update({key})
    if link is None:
        cap.release()
    cv2.destroyAllWindows()


if __name__ == "__main__":
    main()
