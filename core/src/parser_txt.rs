use encoding_rs::{BIG5, GB18030, UTF_16BE, UTF_16LE, UTF_8};

use crate::ir::{Block, DocChunk, ParsedDocMeta, TocItem};

/// Auto-detect Chinese/Unicode text encoding (BOM -> strict UTF-8 -> GB18030/GBK -> Big5).
pub fn decode_bytes(raw: &[u8]) -> (String, &'static str) {
    if raw.starts_with(&[0xEF, 0xBB, 0xBF]) {
        return (String::from_utf8_lossy(&raw[3..]).into_owned(), "UTF-8 BOM");
    }
    if raw.starts_with(&[0xFF, 0xFE]) {
        let (cow, _, _) = UTF_16LE.decode(&raw[2..]);
        return (cow.into_owned(), "UTF-16LE");
    }
    if raw.starts_with(&[0xFE, 0xFF]) {
        let (cow, _, _) = UTF_16BE.decode(&raw[2..]);
        return (cow.into_owned(), "UTF-16BE");
    }
    let (utf8_cow, _, utf8_err) = UTF_8.decode(raw);
    if !utf8_err {
        return (utf8_cow.into_owned(), "UTF-8");
    }
    let (gb_cow, _, gb_err) = GB18030.decode(raw);
    if !gb_err {
        return (gb_cow.into_owned(), "GB18030");
    }
    let (b5_cow, _, b5_err) = BIG5.decode(raw);
    if !b5_err {
        return (b5_cow.into_owned(), "Big5");
    }
    (gb_cow.into_owned(), "GB18030*")
}

fn is_chapter_heading(line: &str) -> bool {
    let t = line.trim();
    if t.is_empty() || t.chars().count() > 48 {
        return false;
    }
    // Chinese chapter pattern: 第[0-9一二三四五六七八九十百千万零〇两]+[章节回卷部集篇]
    if let Some(rest) = t.strip_prefix('第') {
        let mut num_chars = 0usize;
        let mut iter = rest.chars();
        while let Some(c) = iter.next() {
            if c.is_ascii_digit()
                || "一二三四五六七八九十百千万零〇两壹贰叁肆伍陆柒捌玖拾佰仟".contains(c)
            {
                num_chars += 1;
            } else if num_chars > 0 && "章节回卷部集篇幕".contains(c) {
                return true;
            } else {
                break;
            }
        }
    }
    let low = t.to_ascii_lowercase();
    if low.starts_with("chapter ")
        || low.starts_with("part ")
        || low.starts_with("volume ")
        || low.starts_with("prologue")
        || low.starts_with("epilogue")
    {
        return true;
    }
    if matches!(t, "序" | "序言" | "序章" | "前言" | "楔子" | "引子" | "尾声" | "后记" | "番外") {
        return true;
    }
    false
}

fn flush_chapter(
    chunks: &mut Vec<DocChunk>,
    toc: &mut Vec<TocItem>,
    title: String,
    lines: Vec<String>,
) {
    if lines.is_empty() && chunks.is_empty() {
        return;
    }
    let idx = chunks.len();
    let raw_text = lines.join("\n");
    let mut blocks = Vec::new();
    let mut para = String::new();
    for line in &lines {
        let trimmed = line.trim();
        if trimmed.is_empty() {
            if !para.is_empty() {
                blocks.push(Block::Paragraph {
                    text: std::mem::take(&mut para),
                    spans: Vec::new(),
                    align: None,
                });
            }
        } else {
            // Preserve intentional paragraph breaks for Chinese novels where lines are paragraphs
            if !para.is_empty() {
                blocks.push(Block::Paragraph {
                    text: std::mem::take(&mut para),
                    spans: Vec::new(),
                    align: None,
                });
            }
            para.push_str(trimmed);
        }
    }
    if !para.is_empty() {
        blocks.push(Block::Paragraph {
            text: para,
            spans: Vec::new(),
            align: None,
        });
    }
    toc.push(TocItem {
        title: title.clone(),
        chunk_index: idx,
        level: 1,
        block_index: 0,
    });
    chunks.push(DocChunk {
        index: idx,
        title,
        blocks,
        raw_text: Some(raw_text),
        sheet: None,
        slide: None,
    });
}

pub fn parse_txt(book_id: &str, title: &str, raw: &[u8]) -> (ParsedDocMeta, Vec<DocChunk>) {
    let (decoded, enc) = decode_bytes(raw);
    let normalized = decoded.replace("\r\n", "\n").replace('\r', "\n");
    let total_chars = normalized.chars().count();

    let mut chunks = Vec::new();
    let mut toc = Vec::new();
    let mut cur_title = "正文".to_string();
    let mut cur_lines: Vec<String> = Vec::new();
    let mut cur_chars: usize = 0;

    // Split by detected chapter headings, or fall back to ~12,000-char segments for huge flat TXTs
    const MAX_CHUNK_CHARS: usize = 12_000;
    let mut chapter_hits = 0usize;

    for line in normalized.lines() {
        let trimmed = line.trim();
        let line_len = trimmed.chars().count() + 1;
        if is_chapter_heading(trimmed) && (cur_chars > 40 || !chunks.is_empty()) {
            flush_chapter(
                &mut chunks,
                &mut toc,
                std::mem::replace(&mut cur_title, trimmed.to_string()),
                std::mem::take(&mut cur_lines),
            );
            cur_chars = 0;
            chapter_hits += 1;
            continue;
        } else if is_chapter_heading(trimmed) && cur_chars == 0 && chunks.is_empty() {
            cur_title = trimmed.to_string();
            chapter_hits += 1;
            continue;
        }

        cur_lines.push(line.to_string());
        cur_chars += line_len;

        if cur_chars >= MAX_CHUNK_CHARS && trimmed.is_empty() {
            let auto_title = if chapter_hits == 0 {
                format!("第 {} 部分", chunks.len() + 1)
            } else {
                cur_title.clone()
            };
            flush_chapter(&mut chunks, &mut toc, auto_title, std::mem::take(&mut cur_lines));
            if chapter_hits == 0 {
                cur_title = format!("第 {} 部分", chunks.len() + 1);
            } else {
                cur_title = format!("{} (续)", cur_title.trim_end_matches(" (续)"));
            }
            cur_chars = 0;
        }
    }

    if !cur_lines.is_empty() || chunks.is_empty() {
        let final_title = if chunks.is_empty() {
            title.to_string()
        } else {
            cur_title
        };
        flush_chapter(&mut chunks, &mut toc, final_title, cur_lines);
    }

    let meta = ParsedDocMeta {
        book_id: book_id.to_string(),
        format: "txt".to_string(),
        title: title.to_string(),
        chunk_count: chunks.len(),
        chunk_kind: "chapters".to_string(),
        scanned_pdf: false,
        encoding: enc.to_string(),
        total_chars,
        toc,
        warnings: Vec::new(),
    };
    (meta, chunks)
}
