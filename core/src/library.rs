use std::collections::HashMap;
use std::fs;
use std::path::{Path, PathBuf};
use std::sync::Mutex;

use serde::{Deserialize, Serialize};

use crate::ir::{DocChunk, ParsedDocMeta};
use crate::parser_docx::parse_docx;
use crate::parser_md::parse_md;
use crate::parser_pdf::parse_pdf;
use crate::parser_pptx::parse_pptx;
use crate::parser_txt::parse_txt;
use crate::parser_xlsx::{parse_csv, parse_xlsx};
use crate::util::{file_ext, is_supported_ext, normalize_format, now_ms, sanitize_filename, short_id};

#[derive(Clone, Debug, Serialize, Deserialize)]
pub struct BookEntry {
    pub id: String,
    pub title: String,
    pub filename: String,
    pub path: String,
    pub format: String,
    pub size: u64,
    pub added_at: i64,
    #[serde(default)]
    pub last_read_at: i64,
    #[serde(default)]
    pub progress: f32, // 0.0..1.0
    #[serde(default)]
    pub chunk_index: usize,
    #[serde(default)]
    pub scroll_offset: f32,
    #[serde(default = "default_layout_mode")]
    pub layout_mode: String, // "novel" | "doc" | "original"
    #[serde(default)]
    pub source: String, // "local" | "wifi" | "open_in" | "cloud"
}

fn default_layout_mode() -> String {
    "doc".to_string()
}

fn default_mode_for_format(fmt: &str) -> String {
    match fmt {
        "txt" => "novel".to_string(),
        "pdf" | "xlsx" | "csv" | "pptx" => "original".to_string(),
        _ => "doc".to_string(),
    }
}

#[derive(Clone, Debug, Serialize, Deserialize)]
pub struct Bookmark {
    pub id: String,
    pub book_id: String,
    pub chunk_index: usize,
    pub scroll_offset: f32,
    pub title: String,
    pub snippet: String,
    pub created_at: i64,
}

#[derive(Default, Serialize, Deserialize)]
struct LibraryDb {
    books: Vec<BookEntry>,
    bookmarks: Vec<Bookmark>,
}

pub struct LibraryStore {
    pub data_dir: PathBuf,
    pub books_dir: PathBuf,
    pub cache_dir: PathBuf,
    pub parsed_dir: PathBuf,
    db: Mutex<LibraryDb>,
}

impl LibraryStore {
    pub fn open(data_dir: &Path, cache_dir: &Path) -> Self {
        let books_dir = data_dir.join("Books");
        let parsed_dir = cache_dir.join("parsed");
        let _ = fs::create_dir_all(&books_dir);
        let _ = fs::create_dir_all(&parsed_dir);

        let db_path = data_dir.join("library.json");
        let db: LibraryDb = fs::read_to_string(&db_path)
            .ok()
            .and_then(|s| serde_json::from_str(&s).ok())
            .unwrap_or_default();

        let store = Self {
            data_dir: data_dir.to_path_buf(),
            books_dir,
            cache_dir: cache_dir.to_path_buf(),
            parsed_dir,
            db: Mutex::new(db),
        };
        store.rescan_books_dir();
        store
    }

    fn save_locked(&self, db: &LibraryDb) {
        let path = self.data_dir.join("library.json");
        if let Ok(json) = serde_json::to_string_pretty(db) {
            let _ = fs::write(&path, json);
        }
    }

    pub fn rescan_books_dir(&self) {
        let mut db = self.db.lock().unwrap();
        let mut known_paths: HashMap<String, usize> = db
            .books
            .iter()
            .enumerate()
            .map(|(i, b)| (b.path.clone(), i))
            .collect();
        let mut changed = false;

        if let Ok(rd) = fs::read_dir(&self.books_dir) {
            for ent in rd.flatten() {
                let p = ent.path();
                if !p.is_file() {
                    continue;
                }
                let fname = p
                    .file_name()
                    .map(|n| n.to_string_lossy().into_owned())
                    .unwrap_or_default();
                let ext = file_ext(&fname);
                if !is_supported_ext(&ext) {
                    continue;
                }
                let path_str = p.to_string_lossy().into_owned();
                let size = ent.metadata().map(|m| m.len()).unwrap_or(0);
                if let Some(&idx) = known_paths.get(&path_str) {
                    if db.books[idx].size != size {
                        db.books[idx].size = size;
                        changed = true;
                    }
                    continue;
                }
                let id = short_id(&format!("{}|{}", path_str, fname));
                let title = fname
                    .rsplit_once('.')
                    .map(|(t, _)| t)
                    .unwrap_or(&fname)
                    .to_string();
                let fmt = normalize_format(&ext).to_string();
                let mode = default_mode_for_format(&fmt);
                db.books.push(BookEntry {
                    id,
                    title,
                    filename: fname,
                    path: path_str.clone(),
                    format: fmt,
                    size,
                    added_at: now_ms(),
                    last_read_at: 0,
                    progress: 0.0,
                    chunk_index: 0,
                    scroll_offset: 0.0,
                    layout_mode: mode,
                    source: "local".to_string(),
                });
                known_paths.insert(path_str, db.books.len() - 1);
                changed = true;
            }
        }

        // Prune deleted files from Books/
        let before = db.books.len();
        db.books.retain(|b| Path::new(&b.path).is_file());
        if db.books.len() != before {
            changed = true;
        }
        if changed {
            self.save_locked(&db);
        }
    }

    pub fn list_books(&self) -> Vec<BookEntry> {
        self.rescan_books_dir();
        let db = self.db.lock().unwrap();
        let mut out = db.books.clone();
        out.sort_by(|a, b| {
            b.last_read_at
                .cmp(&a.last_read_at)
                .then_with(|| b.added_at.cmp(&a.added_at))
        });
        out
    }

    pub fn get_book(&self, id: &str) -> Option<BookEntry> {
        let db = self.db.lock().unwrap();
        db.books.iter().find(|b| b.id == id).cloned()
    }

    pub fn import_bytes(&self, filename: &str, data: &[u8], source: &str) -> Result<BookEntry, String> {
        let safe = sanitize_filename(filename);
        let ext = file_ext(&safe);
        if !is_supported_ext(&ext) {
            return Err(format!("不支持的文件格式：.{}（支持 PDF/DOCX/XLSX/PPTX/TXT/MD/CSV）", ext));
        }
        let _ = fs::create_dir_all(&self.books_dir);
        let mut dest = self.books_dir.join(&safe);
        let mut final_name = safe.clone();
        if dest.exists() {
            let existing_len = fs::metadata(&dest).map(|m| m.len()).unwrap_or(0);
            if existing_len != data.len() as u64 {
                let (stem, e) = safe.rsplit_once('.').unwrap_or((&safe, &ext));
                final_name = format!("{}_{}.{}", stem, now_ms() % 100000, e);
                dest = self.books_dir.join(&final_name);
            }
        }
        fs::write(&dest, data).map_err(|e| format!("保存失败: {}", e))?;
        self.register_path(&dest, &final_name, source)
    }

    pub fn register_path(&self, path: &Path, display_name: &str, source: &str) -> Result<BookEntry, String> {
        let path_str = path.to_string_lossy().into_owned();
        let meta = fs::metadata(path).map_err(|e| format!("读取文件失败: {}", e))?;
        let ext = file_ext(display_name);
        if !is_supported_ext(&ext) {
            return Err(format!("不支持的文件格式：.{}", ext));
        }
        let id = short_id(&format!("{}|{}", path_str, display_name));
        let title = display_name
            .rsplit_once('.')
            .map(|(t, _)| t)
            .unwrap_or(display_name)
            .to_string();
        let fmt = normalize_format(&ext).to_string();

        let mut db = self.db.lock().unwrap();
        if let Some(b) = db.books.iter_mut().find(|b| b.id == id || b.path == path_str) {
            b.size = meta.len();
            b.added_at = now_ms();
            let cloned = b.clone();
            self.save_locked(&db);
            let _ = fs::remove_dir_all(self.parsed_dir.join(&cloned.id));
            return Ok(cloned);
        }
        let entry = BookEntry {
            id,
            title,
            filename: display_name.to_string(),
            path: path_str,
            format: fmt.clone(),
            size: meta.len(),
            added_at: now_ms(),
            last_read_at: 0,
            progress: 0.0,
            chunk_index: 0,
            scroll_offset: 0.0,
            layout_mode: default_mode_for_format(&fmt),
            source: source.to_string(),
        };
        db.books.push(entry.clone());
        self.save_locked(&db);
        Ok(entry)
    }

    pub fn delete_book(&self, id: &str) -> Result<(), String> {
        let mut db = self.db.lock().unwrap();
        let pos = db
            .books
            .iter()
            .position(|b| b.id == id)
            .ok_or_else(|| "书籍不存在".to_string())?;
        let removed = db.books.remove(pos);
        db.bookmarks.retain(|m| m.book_id != id);
        self.save_locked(&db);
        let _ = fs::remove_file(&removed.path);
        let _ = fs::remove_dir_all(self.parsed_dir.join(id));
        Ok(())
    }

    pub fn update_progress(
        &self,
        id: &str,
        chunk_index: usize,
        scroll_offset: f32,
        progress: f32,
        layout_mode: Option<&str>,
    ) -> Result<(), String> {
        let mut db = self.db.lock().unwrap();
        let b = db
            .books
            .iter_mut()
            .find(|b| b.id == id)
            .ok_or_else(|| "书籍不存在".to_string())?;
        b.chunk_index = chunk_index;
        b.scroll_offset = scroll_offset;
        b.progress = progress.clamp(0.0, 1.0);
        b.last_read_at = now_ms();
        if let Some(m) = layout_mode {
            if matches!(m, "novel" | "doc" | "original") {
                b.layout_mode = m.to_string();
            }
        }
        self.save_locked(&db);
        Ok(())
    }

    pub fn list_bookmarks(&self, book_id: &str) -> Vec<Bookmark> {
        let db = self.db.lock().unwrap();
        db.bookmarks
            .iter()
            .filter(|m| m.book_id == book_id)
            .cloned()
            .collect()
    }

    pub fn add_bookmark(
        &self,
        book_id: &str,
        chunk_index: usize,
        scroll_offset: f32,
        title: &str,
        snippet: &str,
    ) -> Bookmark {
        let mut db = self.db.lock().unwrap();
        let bm = Bookmark {
            id: short_id(&format!("{}|{}|{}|{}", book_id, chunk_index, scroll_offset, now_ms())),
            book_id: book_id.to_string(),
            chunk_index,
            scroll_offset,
            title: title.to_string(),
            snippet: snippet.to_string(),
            created_at: now_ms(),
        };
        db.bookmarks.insert(0, bm.clone());
        self.save_locked(&db);
        bm
    }

    pub fn delete_bookmark(&self, bookmark_id: &str) {
        let mut db = self.db.lock().unwrap();
        db.bookmarks.retain(|m| m.id != bookmark_id);
        self.save_locked(&db);
    }

    /// Ensure parsed IR + extracted media exist in cache dir; returns metadata.
    pub fn ensure_parsed(&self, book_id: &str) -> Result<ParsedDocMeta, String> {
        let book_dir = self.parsed_dir.join(book_id);
        let meta_path = book_dir.join("meta.json");
        if let Ok(s) = fs::read_to_string(&meta_path) {
            if let Ok(meta) = serde_json::from_str::<ParsedDocMeta>(&s) {
                return Ok(meta);
            }
        }
        let book = self
            .get_book(book_id)
            .ok_or_else(|| "书籍不存在".to_string())?;
        let raw = fs::read(&book.path).map_err(|e| format!("读取文件失败: {}", e))?;
        let media_dir = book_dir.join("media");
        let _ = fs::create_dir_all(&book_dir);

        let (meta, chunks): (ParsedDocMeta, Vec<DocChunk>) = match book.format.as_str() {
            "txt" => parse_txt(&book.id, &book.title, &raw),
            "md" => parse_md(&book.id, &book.title, &raw),
            "docx" => parse_docx(&book.id, &book.title, &raw, &media_dir)?,
            "xlsx" => parse_xlsx(&book.id, &book.title, &raw)?,
            "csv" => {
                let is_tsv = file_ext(&book.filename) == "tsv";
                parse_csv(&book.id, &book.title, &raw, is_tsv)
            }
            "pptx" => parse_pptx(&book.id, &book.title, &raw, &media_dir)?,
            "pdf" => parse_pdf(&book.id, &book.title, &raw)?,
            other => return Err(format!("暂不支持格式: {}", other)),
        };

        for ch in &chunks {
            let p = book_dir.join(format!("chunk_{}.json", ch.index));
            if let Ok(j) = serde_json::to_string(ch) {
                let _ = fs::write(&p, j);
            }
        }
        let meta_json = serde_json::to_string(&meta).map_err(|e| e.to_string())?;
        fs::write(&meta_path, meta_json).map_err(|e| e.to_string())?;
        Ok(meta)
    }

    pub fn load_chunk(&self, book_id: &str, idx: usize) -> Result<DocChunk, String> {
        let p = self.parsed_dir.join(book_id).join(format!("chunk_{}.json", idx));
        if !p.exists() {
            let _ = self.ensure_parsed(book_id)?;
        }
        let s = fs::read_to_string(&p).map_err(|_| format!("分片 {} 不存在", idx))?;
        serde_json::from_str(&s).map_err(|e| format!("解析缓存异常: {}", e))
    }

    pub fn media_path(&self, book_id: &str, file: &str) -> Option<PathBuf> {
        let safe = file.rsplit(['/', '\\']).next()?;
        let p = self.parsed_dir.join(book_id).join("media").join(safe);
        if p.is_file() { Some(p) } else { None }
    }

    pub fn search_book(&self, book_id: &str, query: &str) -> Result<Vec<serde_json::Value>, String> {
        let q = query.trim().to_ascii_lowercase();
        if q.is_empty() {
            return Ok(Vec::new());
        }
        let meta = self.ensure_parsed(book_id)?;
        let mut hits = Vec::new();
        for idx in 0..meta.chunk_count {
            if hits.len() >= 60 {
                break;
            }
            if let Ok(ch) = self.load_chunk(book_id, idx) {
                for (bi, b) in ch.blocks.iter().enumerate() {
                    let txt = match b {
                        crate::ir::Block::Heading { text, .. }
                        | crate::ir::Block::Paragraph { text, .. }
                        | crate::ir::Block::Quote { text, .. }
                        | crate::ir::Block::ListItem { text, .. }
                        | crate::ir::Block::Preformatted { text } => text.as_str(),
                        crate::ir::Block::Code { code, .. } => code.as_str(),
                        _ => "",
                    };
                    if let Some(pos) = txt.to_ascii_lowercase().find(&q) {
                        let start_byte = txt
                            .char_indices()
                            .map(|(i, _)| i)
                            .take_while(|&i| i <= pos.saturating_sub(24))
                            .last()
                            .unwrap_or(0);
                        let snippet: String = txt[start_byte..].chars().take(72).collect();
                        hits.push(serde_json::json!({
                            "chunk_index": idx,
                            "block_index": bi,
                            "title": ch.title,
                            "snippet": snippet,
                        }));
                        if hits.len() >= 60 {
                            break;
                        }
                    }
                }
            }
        }
        Ok(hits)
    }

    pub fn clear_cache(&self) -> u64 {
        let mut freed = 0u64;
        fn dir_size(p: &Path) -> u64 {
            let mut sum = 0u64;
            if let Ok(rd) = fs::read_dir(p) {
                for ent in rd.flatten() {
                    let ep = ent.path();
                    if ep.is_dir() {
                        sum += dir_size(&ep);
                    } else if let Ok(m) = ent.metadata() {
                        sum += m.len();
                    }
                }
            }
            sum
        }
        freed += dir_size(&self.parsed_dir);
        let _ = fs::remove_dir_all(&self.parsed_dir);
        let _ = fs::create_dir_all(&self.parsed_dir);
        freed
    }
}
