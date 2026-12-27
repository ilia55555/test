# AR Test App (Python / Windows + phone camera)

```
pip install -r requirements.txt
python ar_app.py --marker          # creates marker_0.png
python ar_app.py                   # shows QR -> scan in SecretChat (Android), phone camera streams automatically
python ar_app.py 0                 # laptop webcam
python ar_app.py http://PHONE_IP:8080/video   # Android "IP Webcam" app
```
Show the marker to the camera: a 3D cube appears on it. Press `q` to quit.

On Windows just double-click `run.bat` (checks/installs Python and packages, then runs).

USB mode: enable *USB debugging* on the phone, connect the cable, then run. `run.bat` downloads adb if needed; the QR then includes 127.0.0.1 (adb reverse) and works even with a VPN on.
