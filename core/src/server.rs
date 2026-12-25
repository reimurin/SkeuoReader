use std::fs;
use std::io::{BufRead, BufReader, Read, Write};
use std::net::{TcpListener, TcpStream};
use std::sync::atomic::{AtomicBool, Ordering};
use std::sync::Arc;
use std::thread;

use qrcode::{Color, QrCode};
use serde_json::{json, Value};

use crate::library::LibraryStore;
use crate::util::{html_escape, parse_query, sanitize_filename};

pub struct AppState {
    pub port: u16,
    pub wifi_port: u16,
    pub library: Arc<LibraryStore>,
    pub wifi_running: AtomicBool,
}

fn send_response(stream: &mut TcpStream, status: &str, content_type: &str, body: &[u8]) {
    let hdr = format!(
        "HTTP/1.1 {}\r\nContent-Type: {}\r\nContent-Length: {}\r\nConnection: close\r\nAccess-Control-Allow-Origin: *\r\n\r\n",
        status,
        content_type,
        body.len()
    );
    let _ = stream.write_all(hdr.as_bytes());
    let _ = stream.write_all(body);
    let _ = stream.flush();
}

fn send_json(stream: &mut TcpStream, ok: bool, payload: Value) {
    let mut obj = match payload {
        Value::Object(m) => m,
        v => {
            let mut m = serde_json::Map::new();
            m.insert("data".to_string(), v);
            m
        }
    };
    obj.insert("ok".to_string(), Value::Bool(ok));
    let body = serde_json::to_vec(&Value::Object(obj)).unwrap_or_else(|_| b"{\"ok\":false}".to_vec());
    let status = if ok { "200 OK" } else { "400 Bad Request" };
    send_response(stream, status, "application/json; charset=utf-8", &body);
}

fn send_err(stream: &mut TcpStream, msg: &str) {
    send_json(stream, false, json!({ "error": msg }));
}

fn mime_for_file(name: &str) -> &'static str {
    let low = name.to_ascii_lowercase();
    if low.ends_with(".png") { "image/png" }
    else if low.ends_with(".jpg") || low.ends_with(".jpeg") { "image/jpeg" }
    else if low.ends_with(".gif") { "image/gif" }
    else if low.ends_with(".webp") { "image/webp" }
    else if low.ends_with(".svg") { "image/svg+xml" }
    else { "application/octet-stream" }
}

fn build_qr_matrix(text: &str) -> Result<Value, String> {
    let code = QrCode::new(text.as_bytes()).map_err(|e| format!("QR error: {}", e))?;
    let w = code.width();
    let mut rows = Vec::with_capacity(w);
    for y in 0..w {
        let mut r = String::with_capacity(w);
        for x in 0..w {
            r.push(if code[(x, y)] == Color::Dark { '1' } else { '0' });
        }
        rows.push(r);
    }
    Ok(json!({ "size": w, "rows": rows }))
}

fn read_http_request(stream: &mut TcpStream, max_body: usize) -> Option<(String, String, Vec<(String, String)>, Vec<u8>)> {
    let mut br = BufReader::new(stream.try_clone().ok()?);
    let mut req_line = String::new();
    if br.read_line(&mut req_line).ok()? == 0 {
        return None;
    }
    let mut parts = req_line.split_whitespace();
    let method = parts.next()?.to_string();
    let target = parts.next()?.to_string();

    let mut headers = Vec::new();
    let mut content_len = 0usize;
    loop {
        let mut line = String::new();
        let n = br.read_line(&mut line).ok()?;
        if n == 0 || line == "\r\n" || line == "\n" {
            break;
        }
        if let Some((k, v)) = line.split_once(':') {
            let kl = k.trim().to_ascii_lowercase();
            let vv = v.trim().to_string();
            if kl == "content-length" {
                content_len = vv.parse::<usize>().unwrap_or(0);
            }
            headers.push((kl, vv));
        }
    }
    if content_len > max_body {
        return None;
    }
    let mut body = vec![0u8; content_len];
    if content_len > 0 {
        br.read_exact(&mut body).ok()?;
    }
    Some((method, target, headers, body))
}

fn handle_client(state: Arc<AppState>, mut stream: TcpStream) {
    let Some((method, target, _headers, body)) = read_http_request(&mut stream, 96 * 1024 * 1024) else {
        return;
    };
    let (path, qs) = target.split_once('?').unwrap_or((&target, ""));
    let query = parse_query(qs);

    match (method.as_str(), path) {
        ("GET", "/health") => {
            send_json(
                &mut stream,
                true,
                json!({
                    "service": "skeuoreader-core",
                    "wifi_running": state.wifi_running.load(Ordering::Relaxed),
                    "wifi_port": state.wifi_port,
                }),
            );
        }

        // === Library ===
        ("GET", "/api/books") => {
            let books = state.library.list_books();
            send_json(&mut stream, true, json!({ "books": books }));
        }
        ("POST", "/api/books/import_path") => {
            let Ok(v) = serde_json::from_slice::<Value>(&body) else {
                return send_err(&mut stream, "JSON 无效");
            };
            let Some(p) = v.get("path").and_then(|x| x.as_str()) else {
                return send_err(&mut stream, "缺少 path");
            };
            let name = v
                .get("name")
                .and_then(|x| x.as_str())
                .unwrap_or_else(|| p.rsplit(['/', '\\']).next().unwrap_or("book.txt"));
            let src = v.get("source").and_then(|x| x.as_str()).unwrap_or("open_in");
            match fs::read(p) {
                Ok(bytes) => match state.library.import_bytes(name, &bytes, src) {
                    Ok(book) => send_json(&mut stream, true, json!({ "book": book })),
                    Err(e) => send_err(&mut stream, &e),
                },
                Err(e) => send_err(&mut stream, &format!("读取失败: {}", e)),
            }
        }
        ("POST", "/api/books/delete") => {
            let Ok(v) = serde_json::from_slice::<Value>(&body) else {
                return send_err(&mut stream, "JSON 无效");
            };
            let Some(id) = v.get("id").and_then(|x| x.as_str()) else {
                return send_err(&mut stream, "缺少 id");
            };
            match state.library.delete_book(id) {
                Ok(()) => send_json(&mut stream, true, json!({})),
                Err(e) => send_err(&mut stream, &e),
            }
        }
        ("POST", "/api/books/progress") => {
            let Ok(v) = serde_json::from_slice::<Value>(&body) else {
                return send_err(&mut stream, "JSON 无效");
            };
            let id = v.get("id").and_then(|x| x.as_str()).unwrap_or("");
            let chunk_index = v.get("chunk_index").and_then(|x| x.as_u64()).unwrap_or(0) as usize;
            let scroll_offset = v.get("scroll_offset").and_then(|x| x.as_f64()).unwrap_or(0.0) as f32;
            let progress = v.get("progress").and_then(|x| x.as_f64()).unwrap_or(0.0) as f32;
            let mode = v.get("layout_mode").and_then(|x| x.as_str());
            match state.library.update_progress(id, chunk_index, scroll_offset, progress, mode) {
                Ok(()) => send_json(&mut stream, true, json!({})),
                Err(e) => send_err(&mut stream, &e),
            }
        }

        // === Parsing & Chunks ===
        ("GET", "/api/doc/meta") => {
            let Some(id) = query.get("id") else {
                return send_err(&mut stream, "缺少 id");
            };
            match state.library.ensure_parsed(id) {
                Ok(meta) => send_json(&mut stream, true, json!({ "meta": meta })),
                Err(e) => send_err(&mut stream, &e),
            }
        }
        ("GET", "/api/doc/chunk") => {
            let Some(id) = query.get("id") else {
                return send_err(&mut stream, "缺少 id");
            };
            let idx = query.get("idx").and_then(|s| s.parse::<usize>().ok()).unwrap_or(0);
            match state.library.load_chunk(id, idx) {
                Ok(chunk) => send_json(&mut stream, true, json!({ "chunk": chunk })),
                Err(e) => send_err(&mut stream, &e),
            }
        }
        ("GET", "/api/doc/search") => {
            let Some(id) = query.get("id") else {
                return send_err(&mut stream, "缺少 id");
            };
            let q = query.get("q").map(|s| s.as_str()).unwrap_or("");
            match state.library.search_book(id, q) {
                Ok(hits) => send_json(&mut stream, true, json!({ "hits": hits })),
                Err(e) => send_err(&mut stream, &e),
            }
        }
        ("GET", p) if p.starts_with("/api/media/") => {
            let rest = &p["/api/media/".len()..];
            if let Some((book_id, file)) = rest.split_once('/') {
                if let Some(full) = state.library.media_path(book_id, file) {
                    if let Ok(bytes) = fs::read(&full) {
                        return send_response(&mut stream, "200 OK", mime_for_file(file), &bytes);
                    }
                }
            }
            send_response(&mut stream, "404 Not Found", "text/plain", b"not found");
        }

        // === Bookmarks ===
        ("GET", "/api/bookmarks") => {
            let id = query.get("id").map(|s| s.as_str()).unwrap_or("");
            send_json(&mut stream, true, json!({ "bookmarks": state.library.list_bookmarks(id) }));
        }
        ("POST", "/api/bookmarks/add") => {
            let Ok(v) = serde_json::from_slice::<Value>(&body) else {
                return send_err(&mut stream, "JSON 无效");
            };
            let bm = state.library.add_bookmark(
                v.get("book_id").and_then(|x| x.as_str()).unwrap_or(""),
                v.get("chunk_index").and_then(|x| x.as_u64()).unwrap_or(0) as usize,
                v.get("scroll_offset").and_then(|x| x.as_f64()).unwrap_or(0.0) as f32,
                v.get("title").and_then(|x| x.as_str()).unwrap_or("书签"),
                v.get("snippet").and_then(|x| x.as_str()).unwrap_or(""),
            );
            send_json(&mut stream, true, json!({ "bookmark": bm }));
        }
        ("POST", "/api/bookmarks/delete") => {
            if let Ok(v) = serde_json::from_slice::<Value>(&body) {
                if let Some(id) = v.get("id").and_then(|x| x.as_str()) {
                    state.library.delete_bookmark(id);
                }
            }
            send_json(&mut stream, true, json!({}));
        }

        // === Cache, Memory Trim & QR ===
        ("POST", "/api/cache/clear") => {
            let freed = state.library.clear_cache();
            send_json(&mut stream, true, json!({ "freed_bytes": freed }));
        }
        ("POST", "/api/memory/trim") => {
            // Stop idle Wi-Fi transfer server when app enters background or receives memory warning
            let was_wifi = state.wifi_running.swap(false, Ordering::Relaxed);
            send_json(&mut stream, true, json!({ "wifi_stopped": was_wifi }));
        }
        ("GET", "/api/system_books") => {
            // Scan jailbroken iOS 6 iBooks (/var/mobile/Media/Books) & Newsstand (/var/mobile/Library/Newsstand) if present
            let roots = [
                ("ibooks", "/var/mobile/Media/Books"),
                ("newsstand", "/var/mobile/Library/Newsstand"),
            ];
            let mut found = Vec::new();
            fn scan_dir(src: &str, dir: &std::path::Path, depth: usize, out: &mut Vec<Value>) {
                if depth > 3 || out.len() >= 120 { return; }
                let Ok(rd) = fs::read_dir(dir) else { return };
                for ent in rd.flatten() {
                    let p = ent.path();
                    if p.is_dir() {
                        scan_dir(src, &p, depth + 1, out);
                    } else if p.is_file() {
                        let name = p.file_name().map(|n| n.to_string_lossy().into_owned()).unwrap_or_default();
                        let ext = crate::util::file_ext(&name);
                        if crate::util::is_supported_ext(&ext) {
                            let sz = ent.metadata().map(|m| m.len()).unwrap_or(0);
                            out.push(json!({
                                "source": src,
                                "name": name,
                                "path": p.to_string_lossy(),
                                "format": crate::util::normalize_format(&ext),
                                "size": sz,
                            }));
                        }
                    }
                }
            }
            for (src, root) in roots {
                let rp = std::path::Path::new(root);
                if rp.is_dir() {
                    scan_dir(src, rp, 0, &mut found);
                }
            }
            send_json(&mut stream, true, json!({
                "items": found,
                "ibooks_exists": std::path::Path::new("/var/mobile/Media/Books").is_dir(),
                "newsstand_exists": std::path::Path::new("/var/mobile/Library/Newsstand").is_dir(),
            }));
        }
        ("POST", "/api/system_books/export") => {
            let Ok(v) = serde_json::from_slice::<Value>(&body) else {
                return send_err(&mut stream, "JSON 无效");
            };
            let Some(id) = v.get("id").and_then(|x| x.as_str()) else {
                return send_err(&mut stream, "缺少 id");
            };
            let Some(book) = state.library.get_book(id) else {
                return send_err(&mut stream, "书籍不存在");
            };
            let dest_dir = std::path::Path::new("/var/mobile/Media/Books/SkeuoReader");
            if let Err(e) = fs::create_dir_all(dest_dir) {
                return send_err(&mut stream, &format!("创建目录失败: {}", e));
            }
            let dest = dest_dir.join(&book.filename);
            match fs::read(&book.path).and_then(|bytes| fs::write(&dest, bytes)) {
                Ok(_) => send_json(&mut stream, true, json!({ "path": dest.to_string_lossy() })),
                Err(e) => send_err(&mut stream, &format!("导出失败: {}", e)),
            }
        }
        ("POST", "/api/system_books/delete") => {
            let Ok(v) = serde_json::from_slice::<Value>(&body) else {
                return send_err(&mut stream, "JSON 无效");
            };
            let Some(p) = v.get("path").and_then(|x| x.as_str()) else {
                return send_err(&mut stream, "缺少 path");
            };
            if !p.starts_with("/var/mobile/Media/Books/") && !p.starts_with("/var/mobile/Library/Newsstand/") {
                return send_err(&mut stream, "仅允许操作 iBooks / 报刊杂志目录");
            }
            match fs::remove_file(p) {
                Ok(()) => send_json(&mut stream, true, json!({})),
                Err(e) => send_err(&mut stream, &format!("删除失败: {}", e)),
            }
        }
        ("GET", "/api/qr") => {
            let text = query.get("text").map(|s| s.as_str()).unwrap_or("");
            match build_qr_matrix(text) {
                Ok(qr) => send_json(&mut stream, true, json!({ "qr": qr })),
                Err(e) => send_err(&mut stream, &e),
            }
        }

        // === Wi-Fi Book Transfer ===
        ("POST", "/api/wifi/start") => {
            start_wifi_server(state.clone());
            send_json(
                &mut stream,
                true,
                json!({
                    "running": state.wifi_running.load(Ordering::Relaxed),
                    "port": state.wifi_port,
                }),
            );
        }
        ("POST", "/api/wifi/stop") => {
            state.wifi_running.store(false, Ordering::Relaxed);
            send_json(&mut stream, true, json!({ "running": false }));
        }

        _ => send_response(&mut stream, "404 Not Found", "application/json", b"{\"ok\":false,\"error\":\"not found\"}"),
    }
}

fn start_wifi_server(state: Arc<AppState>) {
    if state.wifi_running.swap(true, Ordering::SeqCst) {
        return;
    }
    let port = state.wifi_port;
    let _ = thread::Builder::new().stack_size(256 * 1024).spawn(move || {
        let Ok(listener) = TcpListener::bind(("0.0.0.0", port)) else {
            state.wifi_running.store(false, Ordering::Relaxed);
            return;
        };
        let _ = listener.set_nonblocking(true);
        while state.wifi_running.load(Ordering::Relaxed) {
            match listener.accept() {
                Ok((stream, _)) => {
                    let st = state.clone();
                    let _ = thread::Builder::new().stack_size(384 * 1024).spawn(move || {
                        handle_wifi_client(st, stream);
                    });
                }
                Err(ref e) if e.kind() == std::io::ErrorKind::WouldBlock => {
                    thread::sleep(std::time::Duration::from_millis(120));
                }
                Err(_) => break,
            }
        }
        state.wifi_running.store(false, Ordering::Relaxed);
    });
}

fn handle_wifi_client(state: Arc<AppState>, mut stream: TcpStream) {
    let Some((method, target, headers, body)) = read_http_request(&mut stream, 96 * 1024 * 1024) else {
        return;
    };
    let (path, qs) = target.split_once('?').unwrap_or((&target, ""));
    let query = parse_query(qs);

    if method == "GET" && path == "/" {
        let books = state.library.list_books();
        let rows_html: String = books
            .iter()
            .map(|b| {
                format!(
                    "<li><b>[{}]</b> {} <span class=\"sz\">{} KB</span></li>",
                    html_escape(&b.format.to_ascii_uppercase()),
                    html_escape(&b.title),
                    (b.size + 1023) / 1024
                )
            })
            .collect();
        let page = format!(
            r#"<!doctype html><html lang="zh-CN"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">
<title>书韵经典 · Wi-Fi 传书</title>
<style>
body{{font-family:-apple-system,"PingFang SC",sans-serif;background:#103046;color:#f5f0e2;margin:0;padding:24px;}}
.card{{max-width:560px;margin:0 auto;background:#f7f1e1;color:#1b2c3b;border-radius:14px;padding:24px;box-shadow:0 8px 28px rgba(0,0,0,.35);}}
h1{{margin:0 0 6px;font-size:22px;color:#0e2f44;}}
p{{margin:0 0 16px;color:#52616e;font-size:14px;}}
.drop{{border:2px dashed #9d7e3d;border-radius:10px;padding:24px;text-align:center;background:#fffaf0;margin-bottom:14px;}}
button{{background:#0f3a55;color:#fff;border:0;border-radius:8px;padding:10px 20px;font-size:15px;cursor:pointer;}}
ul{{padding-left:18px;font-size:14px;}} li{{margin:6px 0;}} .sz{{color:#888;font-size:12px;}}
#msg{{margin-top:10px;font-weight:bold;color:#8e1e23;}}
</style></head><body><div class="card">
<h1>书韵经典 · Wi-Fi 传书</h1>
<p>支持格式：PDF · DOCX · XLSX · PPTX · TXT · MD · CSV</p>
<div class="drop"><input id="f" type="file" multiple accept=".pdf,.docx,.xlsx,.pptx,.txt,.md,.markdown,.csv,.tsv"><br><br><button onclick="up()">上传到设备书架</button><div id="msg"></div></div>
<h3>当前书架（{} 本）</h3><ul>{}</ul>
<script>
async function up(){{
  const files=document.getElementById('f').files;
  const msg=document.getElementById('msg');
  if(!files.length){{msg.textContent='请先选择文件';return;}}
  for(const f of files){{
    msg.textContent='正在上传 '+f.name+' ...';
    const r=await fetch('/upload?name='+encodeURIComponent(f.name),{{method:'POST',body:f}});
    const j=await r.json();
    if(!j.ok){{msg.textContent='失败：'+j.error;return;}}
  }}
  msg.textContent='全部上传成功！';
  setTimeout(()=>location.reload(),600);
}}
</script></div></body></html>"#,
            books.len(),
            rows_html
        );
        send_response(&mut stream, "200 OK", "text/html; charset=utf-8", page.as_bytes());
        return;
    }

    if method == "POST" && path == "/upload" {
        let _ = headers;
        let name = query.get("name").map(|s| s.as_str()).unwrap_or("upload.txt");
        if body.is_empty() {
            return send_err(&mut stream, "文件内容为空");
        }
        match state.library.import_bytes(name, &body, "wifi") {
            Ok(book) => send_json(&mut stream, true, json!({ "book": book })),
            Err(e) => send_err(&mut stream, &e),
        }
        return;
    }

    send_response(&mut stream, "404 Not Found", "text/plain", b"not found");
}

pub fn serve(state: Arc<AppState>) -> Result<(), String> {
    let listener = TcpListener::bind(("127.0.0.1", state.port))
        .map_err(|e| format!("bind 127.0.0.1:{}: {}", state.port, e))?;
    for incoming in listener.incoming() {
        if let Ok(stream) = incoming {
            let st = state.clone();
            let _ = thread::Builder::new().stack_size(512 * 1024).spawn(move || {
                handle_client(st, stream);
            });
        }
    }
    Ok(())
}
