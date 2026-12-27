"""Full-body motion detection from a phone camera (pose, hands, face) using MediaPipe Holistic.

Phone setup: install "IP Webcam" (Android) or "DroidCam" (Android/iOS), connect phone and PC
to the same Wi-Fi, then run e.g.:
    python motion_detect.py --source http://192.168.1.5:8080/video
Use --source 0 for a local webcam. Press q to quit.
"""
import argparse
import math
import time

import cv2
import mediapipe as mp

mp_holistic = mp.solutions.holistic
mp_draw = mp.solutions.drawing_utils
mp_styles = mp.solutions.drawing_styles
P = mp_holistic.PoseLandmark


def angle(a, b, c):
    """Angle at b (degrees) formed by points a-b-c."""
    ang = math.degrees(math.atan2(c.y - b.y, c.x - b.x) - math.atan2(a.y - b.y, a.x - b.x))
    ang = abs(ang)
    return 360 - ang if ang > 180 else ang


def count_fingers(hand, is_right):
    if hand is None:
        return None
    lm = hand.landmark
    tips, pips = [8, 12, 16, 20], [6, 10, 14, 18]
    n = sum(lm[t].y < lm[p].y for t, p in zip(tips, pips))
    thumb_open = lm[4].x < lm[3].x if is_right else lm[4].x > lm[3].x
    return n + int(thumb_open)


def describe(pose):
    """Turn pose landmarks into human-readable movement labels."""
    if pose is None:
        return ["no body detected"]
    lm = pose.landmark
    out = []
    l_elbow = angle(lm[P.LEFT_SHOULDER], lm[P.LEFT_ELBOW], lm[P.LEFT_WRIST])
    r_elbow = angle(lm[P.RIGHT_SHOULDER], lm[P.RIGHT_ELBOW], lm[P.RIGHT_WRIST])
    l_knee = angle(lm[P.LEFT_HIP], lm[P.LEFT_KNEE], lm[P.LEFT_ANKLE])
    r_knee = angle(lm[P.RIGHT_HIP], lm[P.RIGHT_KNEE], lm[P.RIGHT_ANKLE])
    out.append(f"elbows L{l_elbow:.0f} R{r_elbow:.0f}  knees L{l_knee:.0f} R{r_knee:.0f}")

    if lm[P.LEFT_WRIST].y < lm[P.NOSE].y:
        out.append("left hand raised")
    if lm[P.RIGHT_WRIST].y < lm[P.NOSE].y:
        out.append("right hand raised")
    if l_knee < 120 and r_knee < 120:
        out.append("squatting")
    elif l_knee < 120 or r_knee < 120:
        out.append("leg bent / lifting " + ("left" if l_knee < r_knee else "right"))
    if abs(lm[P.LEFT_ANKLE].y - lm[P.RIGHT_ANKLE].y) > 0.08:
        out.append("one foot raised")
    shoulder_w = abs(lm[P.LEFT_SHOULDER].x - lm[P.RIGHT_SHOULDER].x)
    if abs(lm[P.LEFT_ANKLE].x - lm[P.RIGHT_ANKLE].x) > 2 * shoulder_w:
        out.append("legs spread")
    return out


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--source", default="0", help="camera index or phone stream URL")
    args = ap.parse_args()
    src = int(args.source) if args.source.isdigit() else args.source

    cap = cv2.VideoCapture(src)
    if not cap.isOpened():
        raise SystemExit(f"Cannot open camera source: {args.source}")

    prev_pose, prev_t = None, time.time()
    with mp_holistic.Holistic(model_complexity=1, refine_face_landmarks=True) as holistic:
        while True:
            ok, frame = cap.read()
            if not ok:
                break
            rgb = cv2.cvtColor(frame, cv2.COLOR_BGR2RGB)
            res = holistic.process(rgb)

            mp_draw.draw_landmarks(frame, res.face_landmarks, mp_holistic.FACEMESH_CONTOURS, None,
                                   mp_styles.get_default_face_mesh_contours_style())
            mp_draw.draw_landmarks(frame, res.pose_landmarks, mp_holistic.POSE_CONNECTIONS,
                                   mp_styles.get_default_pose_landmarks_style())
            mp_draw.draw_landmarks(frame, res.left_hand_landmarks, mp_holistic.HAND_CONNECTIONS)
            mp_draw.draw_landmarks(frame, res.right_hand_landmarks, mp_holistic.HAND_CONNECTIONS)

            labels = describe(res.pose_landmarks)
            lf = count_fingers(res.left_hand_landmarks, False)
            rf = count_fingers(res.right_hand_landmarks, True)
            labels.append(f"fingers L:{lf if lf is not None else '-'} R:{rf if rf is not None else '-'}")

            # overall movement speed
            now = time.time()
            if res.pose_landmarks and prev_pose:
                d = sum(math.hypot(a.x - b.x, a.y - b.y)
                        for a, b in zip(res.pose_landmarks.landmark, prev_pose.landmark))
                speed = d / max(now - prev_t, 1e-3)
                labels.append(f"motion: {'moving' if speed > 1.5 else 'still'} ({speed:.1f})")
            prev_pose, prev_t = res.pose_landmarks, now

            for i, t in enumerate(labels):
                cv2.putText(frame, t, (10, 30 + i * 28), cv2.FONT_HERSHEY_SIMPLEX, 0.7, (0, 255, 0), 2)
            cv2.imshow("Motion Detection", frame)
            if cv2.waitKey(1) & 0xFF == ord("q"):
                break

    cap.release()
    cv2.destroyAllWindows()


if __name__ == "__main__":
    main()
