// AR Studio: desktop shell. Receives the phone camera from FileKit (scan the QR) over
// USB (adb reverse) or the local network, and serves the newest JPEG frame to the UI.
#![cfg_attr(not(debug_assertions), windows_subsystem = "windows")]

use rand::{distributions::Alphanumeric, Rng};
use serde::Serialize;
use std::io::{Read, Write};
use std::net::{IpAddr, Ipv4Addr, TcpListener, TcpStream, UdpSocket};
use std::path::PathBuf;
use std::process::Command;
use std::sync::atomic::{AtomicBool, AtomicU64, Ordering};
use std::sync::{Arc, Mutex};
use std::thread;
use std::time::Duration;

#[cfg(windows)]
use std::os::windows::process::CommandExt;

struct Link {
    token: String,
    port: u16,
    frame: Mutex<Option<Arc<Vec<u8>>>>,
    seq: AtomicU64,
    connected: AtomicBool,
    usb: AtomicBool,
}

#[derive(Serialize)]
struct LinkInfo {
    payload: String,
    hosts: Vec<String>,
    port: u16,
    usb: bool,
    connected: bool,
    seq: u64,
}

fn is_private(ip: &Ipv4Addr) -> bool {
    ip.is_private() || ip.is_link_local()
}

/// Private IPv4 addresses of this PC; Wi-Fi/Ethernet style ranges first, VPN-like last.
fn lan_ips() -> Vec<String> {
    let mut found: Vec<Ipv4Addr> = Vec::new();
    if let Ok(s) = UdpSocket::bind("0.0.0.0:0") {
        for probe in ["10.255.255.255:1", "192.168.255.255:1", "172.31.255.255:1"] {
            if s.connect(probe).is_ok() {
                if let Ok(IpAddr::V4(a)) = s.local_addr().map(|a| a.ip()) {
                    if is_private(&a) && !found.contains(&a) {
                        found.push(a);
                    }
                }
            }
        }
    }
    found.sort_by_key(|a| {
        let o = a.octets();
        if o[0] == 192 && o[1] == 168 { 0 } else if o[0] == 172 { 1 } else { 2 }
    });
    found.into_iter().take(4).map(|a| a.to_string()).collect()
}

fn adb_candidates() -> Vec<PathBuf> {
    let mut v = vec![PathBuf::from("adb")];
    if let Ok(exe) = std::env::current_exe() {
        if let Some(dir) = exe.parent() {
            v.push(dir.join("platform-tools").join("adb.exe"));
        }
    }
    for var in ["ANDROID_HOME", "ANDROID_SDK_ROOT"] {
        if let Ok(p) = std::env::var(var) {
            v.push(PathBuf::from(p).join("platform-tools").join("adb.exe"));
        }
    }
    if let Ok(p) = std::env::var("LOCALAPPDATA") {
        v.push(PathBuf::from(p).join("Android").join("Sdk").join("platform-tools").join("adb.exe"));
    }
    v
}

/// USB: makes the PC reachable from the phone at 127.0.0.1:port (needs adb + USB debugging).
fn adb_reverse(port: u16) -> bool {
    for adb in adb_candidates() {
        let mut cmd = Command::new(&adb);
        cmd.args(["reverse", &format!("tcp:{port}"), &format!("tcp:{port}")]);
        #[cfg(windows)]
        cmd.creation_flags(0x0800_0000); // CREATE_NO_WINDOW
        if let Ok(out) = cmd.output() {
            if out.status.success() {
                return true;
            }
        }
    }
    false
}

fn read_exact_or(conn: &mut TcpStream, n: usize) -> std::io::Result<Vec<u8>> {
    let mut buf = vec![0u8; n];
    conn.read_exact(&mut buf)?;
    Ok(buf)
}

fn handle(link: &Link, mut conn: TcpStream) -> std::io::Result<()> {
    conn.set_read_timeout(Some(Duration::from_secs(5)))?;
    conn.set_nodelay(true)?;
    let mut line = Vec::new();
    while !line.ends_with(b"\n") && line.len() < 100 {
        line.extend(read_exact_or(&mut conn, 1)?);
    }
    let expected = format!("SCAR1 {}", link.token);
    if String::from_utf8_lossy(&line).trim() != expected {
        return Ok(());
    }
    conn.write_all(b"OK\n")?;
    conn.set_read_timeout(Some(Duration::from_secs(10)))?;
    link.connected.store(true, Ordering::SeqCst);
    loop {
        let len = i32::from_be_bytes(read_exact_or(&mut conn, 4)?.try_into().unwrap());
        if !(1..8_000_000).contains(&len) {
            break;
        }
        let jpeg = read_exact_or(&mut conn, len as usize)?;
        *link.frame.lock().unwrap() = Some(Arc::new(jpeg));
        link.seq.fetch_add(1, Ordering::SeqCst);
    }
    Ok(())
}

fn start_link() -> Arc<Link> {
    let listener = TcpListener::bind("0.0.0.0:0").expect("bind");
    let port = listener.local_addr().unwrap().port();
    let token: String = rand::thread_rng().sample_iter(&Alphanumeric).take(32).map(char::from).collect();
    let link = Arc::new(Link {
        token,
        port,
        frame: Mutex::new(None),
        seq: AtomicU64::new(0),
        connected: AtomicBool::new(false),
        usb: AtomicBool::new(false),
    });
    let l = link.clone();
    thread::spawn(move || {
        for conn in listener.incoming().flatten() {
            // one phone at a time; a reconnect replaces the previous stream
            let l2 = l.clone();
            thread::spawn(move || {
                let _ = handle(&l2, conn);
                l2.connected.store(false, Ordering::SeqCst);
            });
        }
    });
    // keep `adb reverse` alive so plugging the cable in later still works
    let l = link.clone();
    thread::spawn(move || loop {
        let ok = adb_reverse(l.port);
        l.usb.store(ok, Ordering::SeqCst);
        thread::sleep(Duration::from_secs(if ok { 10 } else { 4 }));
    });
    link
}

#[tauri::command]
fn link_info(link: tauri::State<Arc<Link>>) -> LinkInfo {
    let mut hosts = vec!["127.0.0.1".to_string()];
    hosts.extend(lan_ips());
    LinkInfo {
        payload: format!("secretchat-ar://{}:{}/{}", hosts.join(","), link.port, link.token),
        hosts,
        port: link.port,
        usb: link.usb.load(Ordering::SeqCst),
        connected: link.connected.load(Ordering::SeqCst),
        seq: link.seq.load(Ordering::SeqCst),
    }
}

fn main() {
    let link = start_link();
    let proto_link = link.clone();
    tauri::Builder::default()
        .manage(link)
        .invoke_handler(tauri::generate_handler![link_info])
        .register_uri_scheme_protocol("arcam", move |_ctx, request| {
            let after: u64 = request
                .uri()
                .query()
                .and_then(|q| q.split('&').find_map(|kv| kv.strip_prefix("after=")))
                .and_then(|v| v.parse().ok())
                .unwrap_or(0);
            let seq = proto_link.seq.load(Ordering::SeqCst);
            let frame = proto_link.frame.lock().unwrap().clone();
            let builder = tauri::http::Response::builder()
                .header("Access-Control-Allow-Origin", "*")
                .header("Access-Control-Expose-Headers", "x-seq")
                .header("Cache-Control", "no-store")
                .header("x-seq", seq.to_string());
            match frame {
                Some(f) if seq > after => builder.header("Content-Type", "image/jpeg").body(f.to_vec()).unwrap(),
                _ => builder.status(204).body(Vec::new()).unwrap(),
            }
        })
        .run(tauri::generate_context!())
        .expect("error while running AR Studio");
}
