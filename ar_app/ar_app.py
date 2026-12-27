"""AR test app: draws a 3D cube on an ArUco marker.
Camera source: webcam index (0) or phone stream URL (IP Webcam / DroidCam),
e.g.  python ar_app.py http://192.168.1.5:8080/video
Generate a marker:  python ar_app.py --marker
"""
import sys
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


def main():
    if "--marker" in sys.argv:
        return save_marker()
    src = sys.argv[1] if len(sys.argv) > 1 else 0
    if isinstance(src, str) and src.isdigit():
        src = int(src)
    cap = cv2.VideoCapture(src)
    if not cap.isOpened():
        sys.exit(f"Cannot open camera: {src}")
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
                    draw_cube(frame, rvec, tvec, K, dist)
        cv2.imshow("AR Test (q = quit)", frame)
        if cv2.waitKey(1) & 0xFF == ord("q"):
            break
    cap.release()
    cv2.destroyAllWindows()


if __name__ == "__main__":
    main()
