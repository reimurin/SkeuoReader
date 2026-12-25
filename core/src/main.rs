mod http_client;
mod ir;
mod library;
mod parser_docx;
mod parser_md;
mod parser_pdf;
mod parser_pptx;
mod parser_txt;
mod parser_xlsx;
mod server;
mod util;
mod zip_lite;

use std::fs;
use std::path::PathBuf;
use std::sync::atomic::AtomicBool;
use std::sync::Arc;
use std::thread;
use std::time::Duration;

use library::LibraryStore;
use server::AppState;

fn parse_arg(args: &[String], flag: &str) -> Option<String> {
    args.windows(2).find(|w| w[0] == flag).map(|w| w[1].clone())
}

fn main() {
    let args: Vec<String> = std::env::args().collect();
    let port: u16 = parse_arg(&args, "--port")
        .and_then(|s| s.parse().ok())
        .unwrap_or(19290);
    let wifi_port: u16 = parse_arg(&args, "--wifi-port")
        .and_then(|s| s.parse().ok())
        .unwrap_or(8088);
    let data_dir = PathBuf::from(
        parse_arg(&args, "--data-dir")
            .unwrap_or_else(|| "/var/mobile/Library/Preferences/SkeuoReader".to_string()),
    );
    let cache_dir = PathBuf::from(
        parse_arg(&args, "--cache-dir")
            .unwrap_or_else(|| "/var/mobile/Library/Caches/SkeuoReader".to_string()),
    );
    let watch_parent = args.iter().any(|a| a == "--watch-parent");

    let _ = fs::create_dir_all(&data_dir);
    let _ = fs::create_dir_all(&cache_dir);

    #[cfg(unix)]
    if watch_parent {
        extern "C" {
            fn getppid() -> i32;
        }
        let init_ppid = unsafe { getppid() };
        let _ = thread::Builder::new().stack_size(128 * 1024).spawn(move || loop {
            thread::sleep(Duration::from_secs(2));
            let cur = unsafe { getppid() };
            if cur == 1 || cur != init_ppid {
                std::process::exit(0);
            }
        });
    }

    let library = Arc::new(LibraryStore::open(&data_dir, &cache_dir));
    let state = Arc::new(AppState {
        port,
        wifi_port,
        library,
        wifi_running: AtomicBool::new(false),
    });

    eprintln!("[skeuoreader-core] listening on 127.0.0.1:{}", port);
    if let Err(e) = server::serve(state) {
        eprintln!("[skeuoreader-core] fatal: {}", e);
        std::process::exit(1);
    }
}
