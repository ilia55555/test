"""Control the computer with hand gestures (webcam or phone camera).

Gestures (right or any single hand):
  - Index finger up            -> move mouse cursor
  - Pinch thumb + index        -> left click (hold pinch = drag)
  - Pinch thumb + middle       -> right click
  - Index + middle up, move    -> scroll up/down
  - Open palm (5 fingers)      -> pause/resume control (hold ~1s)
  - Fist                       -> nothing (rest)
Run:  python hand_control.py --source 0      (or phone URL)
Press q in the window to quit. Move mouse to a screen corner to abort (pyautogui failsafe).
"""
import argparse
import math
import time

import cv2
import mediapipe as mp
import pyautogui

pyautogui.PAUSE = 0
mp_hands = mp.solutions.hands
mp_draw = mp.solutions.drawing_utils


def fingers_up(lm):
    up = [lm[4].x < lm[3].x if lm[17].x > lm[5].x else lm[4].x > lm[3].x]
    up += [lm[t].y < lm[t - 2].y for t in (8, 12, 16, 20)]
    return up


def dist(a, b):
    return math.hypot(a.x - b.x, a.y - b.y)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--source", default="0")
    ap.add_argument("--smooth", type=float, default=0.25, help="0..1, lower = smoother")
    args = ap.parse_args()
    cap = cv2.VideoCapture(int(args.source) if args.source.isdigit() else args.source)
    sw, sh = pyautogui.size()
    cx, cy = sw / 2, sh / 2
    dragging = False
    last_click = 0
    scroll_ref = None
    active, palm_since = True, None
    margin = 0.15  # use the centre of the frame as the control box

    with mp_hands.Hands(max_num_hands=1, min_detection_confidence=0.7,
                        min_tracking_confidence=0.6) as hands:
        while True:
            ok, frame = cap.read()
            if not ok:
                break
            frame = cv2.flip(frame, 1)
            res = hands.process(cv2.cvtColor(frame, cv2.COLOR_BGR2RGB))
            status = "no hand"
            if res.multi_hand_landmarks:
                hand = res.multi_hand_landmarks[0]
                mp_draw.draw_landmarks(frame, hand, mp_hands.HAND_CONNECTIONS)
                lm = hand.landmark
                up = fingers_up(lm)
                size = dist(lm[0], lm[9])  # hand scale for distance-independent pinch
                pinch_i = dist(lm[4], lm[8]) < 0.35 * size
                pinch_m = dist(lm[4], lm[12]) < 0.35 * size
                now = time.time()

                if all(up):
                    palm_since = palm_since or now
                    if now - palm_since > 1.0:
                        active, palm_since = not active, None
                        time.sleep(0.3)
                else:
                    palm_since = None

                if not active:
                    status = "PAUSED (open palm 1s to resume)"
                elif up[1] and up[2] and not up[3] and not pinch_i:
                    y = lm[8].y
                    if scroll_ref is not None:
                        pyautogui.scroll(int((scroll_ref - y) * 1500))
                    scroll_ref = y
                    status = "scroll"
                else:
                    scroll_ref = None
                    if up[1] or pinch_i:
                        x = min(max((lm[8].x - margin) / (1 - 2 * margin), 0), 1)
                        y = min(max((lm[8].y - margin) / (1 - 2 * margin), 0), 1)
                        cx += (x * sw - cx) * args.smooth
                        cy += (y * sh - cy) * args.smooth
                        pyautogui.moveTo(cx, cy)
                        status = "move"
                    if pinch_i and not dragging:
                        pyautogui.mouseDown()
                        dragging, status = True, "click/drag"
                    elif not pinch_i and dragging:
                        pyautogui.mouseUp()
                        dragging = False
                    if pinch_m and now - last_click > 0.6:
                        pyautogui.rightClick()
                        last_click, status = now, "right click"
            elif dragging:
                pyautogui.mouseUp()
                dragging = False

            cv2.putText(frame, status, (10, 35), cv2.FONT_HERSHEY_SIMPLEX, 1, (0, 255, 255), 2)
            cv2.imshow("Hand Control", frame)
            if cv2.waitKey(1) & 0xFF == ord("q"):
                break
    cap.release()
    cv2.destroyAllWindows()


if __name__ == "__main__":
    main()
