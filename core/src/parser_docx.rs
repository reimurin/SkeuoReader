use std::collections::HashMap;
use std::fs;
use std::path::Path;

use quick_xml::events::Event;
use quick_xml::Reader;

use crate::ir::{Block, DocChunk, InlineSpan, ParsedDocMeta, TableData, TocItem};
use crate::util::resolve_zip_path;
use crate::zip_lite::ZipArchive;

fn local_name(name: &[u8]) -> &[u8] {
    match name.iter().rposition(|&b| b == b':') {
        Some(pos) => &name[pos + 1..],
        None => name,
    }
}

fn attr_val(e: &quick_xml::events::BytesStart<'_>, wanted: &[u8]) -> Option<String> {
    for a in e.attributes().flatten() {
        if local_name(a.key.as_ref()) == wanted {
            return Some(String::from_utf8_lossy(&a.value).into_owned());
        }
    }
    None
}

fn parse_rels(xml: &str) -> HashMap<String, String> {
    let mut map = HashMap::new();
    let mut reader = Reader::from_str(xml);
    let mut buf = Vec::new();
    loop {
        match reader.read_event_into(&mut buf) {
            Ok(Event::Empty(ref e)) | Ok(Event::Start(ref e)) => {
                if local_name(e.name().as_ref()) == b"Relationship" {
                    if let (Some(id), Some(target)) = (attr_val(e, b"Id"), attr_val(e, b"Target")) {
                        map.insert(id, target);
                    }
                }
            }
            Ok(Event::Eof) | Err(_) => break,
            _ => {}
        }
        buf.clear();
    }
    map
}

fn style_to_heading_level(style: &str) -> Option<u8> {
    let s = style.trim().to_ascii_lowercase();
    for lvl in 1..=6u8 {
        if s == format!("heading{}", lvl)
            || s == format!("heading {}", lvl)
            || s == format!("标题{}", lvl)
            || s == format!("h{}", lvl)
            || (s.len() == 1 && s == lvl.to_string())
        {
            return Some(lvl);
        }
    }
    if s == "title" || s == "标题" {
        return Some(1);
    }
    if s == "subtitle" || s == "副标题" {
        return Some(2);
    }
    None
}

pub fn parse_docx(
    book_id: &str,
    title: &str,
    raw: &[u8],
    media_dir: &Path,
) -> Result<(ParsedDocMeta, Vec<DocChunk>), String> {
    let zip = ZipArchive::parse(raw)?;
    let doc_xml = zip.read_entry_str("word/document.xml")?;
    let rels = zip
        .read_entry_str("word/_rels/document.xml.rels")
        .map(|s| parse_rels(&s))
        .unwrap_or_default();

    let _ = fs::create_dir_all(media_dir);
    let mut extracted_media: HashMap<String, String> = HashMap::new();

    let mut reader = Reader::from_str(&doc_xml);
    let mut buf = Vec::new();

    let mut blocks: Vec<Block> = Vec::new();
    let mut total_chars = 0usize;

    // Paragraph state
    let mut in_p = false;
    let mut p_style = String::new();
    let mut p_align: Option<String> = None;
    let mut p_is_list = false;
    let mut p_list_level = 0u8;
    let mut p_spans: Vec<InlineSpan> = Vec::new();

    // Run state
    let mut in_r = false;
    let mut r_bold = false;
    let mut r_italic = false;
    let mut r_underline = false;
    let mut r_strike = false;
    let mut r_color: Option<String> = None;
    let mut in_t = false;
    let mut t_buf = String::new();

    // Table state
    let mut in_tbl = false;
    let mut tbl_rows: Vec<Vec<String>> = Vec::new();
    let mut cur_row: Vec<String> = Vec::new();
    let mut in_tc = false;
    let mut cur_cell = String::new();

    // Drawing / image
    let mut pending_images: Vec<String> = Vec::new();

    let mut extract_img = |rid: &str| -> Option<String> {
        if let Some(existing) = extracted_media.get(rid) {
            return Some(existing.clone());
        }
        let target = rels.get(rid)?;
        let path = resolve_zip_path("word", target);
        if let Ok(bytes) = zip.read_entry(&path) {
            let fname = path
                .rsplit('/')
                .next()
                .unwrap_or("img.bin")
                .to_string();
            let safe = format!("docx_{}_{}", extracted_media.len(), fname);
            let out_path = media_dir.join(&safe);
            if fs::write(&out_path, &bytes).is_ok() {
                extracted_media.insert(rid.to_string(), safe.clone());
                return Some(safe);
            }
        }
        None
    };

    loop {
        match reader.read_event_into(&mut buf) {
            Ok(Event::Start(ref e)) => match local_name(e.name().as_ref()) {
                b"tbl" => {
                    in_tbl = true;
                    tbl_rows.clear();
                }
                b"tr" if in_tbl => {
                    cur_row.clear();
                }
                b"tc" if in_tbl => {
                    in_tc = true;
                    cur_cell.clear();
                }
                b"p" => {
                    in_p = true;
                    p_style.clear();
                    p_align = None;
                    p_is_list = false;
                    p_list_level = 0;
                    p_spans.clear();
                    pending_images.clear();
                }
                b"r" if in_p && !in_tbl => {
                    in_r = true;
                    r_bold = false;
                    r_italic = false;
                    r_underline = false;
                    r_strike = false;
                    r_color = None;
                }
                b"t" => {
                    in_t = true;
                    t_buf.clear();
                }
                _ => {}
            },
            Ok(Event::Empty(ref e)) => match local_name(e.name().as_ref()) {
                b"pStyle" if in_p => {
                    if let Some(v) = attr_val(e, b"val") {
                        p_style = v;
                    }
                }
                b"jc" if in_p => {
                    if let Some(v) = attr_val(e, b"val") {
                        p_align = Some(v);
                    }
                }
                b"numId" if in_p => {
                    if let Some(v) = attr_val(e, b"val") {
                        if v != "0" {
                            p_is_list = true;
                        }
                    }
                }
                b"ilvl" if in_p => {
                    if let Some(v) = attr_val(e, b"val") {
                        p_list_level = v.parse::<u8>().unwrap_or(0).min(5);
                    }
                }
                b"b" if in_r => {
                    r_bold = attr_val(e, b"val").map(|v| v != "0" && v != "false").unwrap_or(true);
                }
                b"i" if in_r => {
                    r_italic = attr_val(e, b"val").map(|v| v != "0" && v != "false").unwrap_or(true);
                }
                b"u" if in_r => {
                    r_underline = attr_val(e, b"val").map(|v| v != "none").unwrap_or(true);
                }
                b"strike" if in_r => {
                    r_strike = attr_val(e, b"val").map(|v| v != "0" && v != "false").unwrap_or(true);
                }
                b"color" if in_r => {
                    if let Some(v) = attr_val(e, b"val") {
                        if v != "auto" && v.len() == 6 {
                            r_color = Some(format!("#{}", v));
                        }
                    }
                }
                b"br" | b"cr" => {
                    if in_tc {
                        cur_cell.push(' ');
                    } else if in_r {
                        p_spans.push(InlineSpan::plain("\n"));
                    }
                }
                b"tab" => {
                    if in_tc {
                        cur_cell.push(' ');
                    } else if in_r {
                        p_spans.push(InlineSpan::plain("  "));
                    }
                }
                b"blip" => {
                    if let Some(rid) = attr_val(e, b"embed") {
                        if let Some(file) = extract_img(&rid) {
                            pending_images.push(file);
                        }
                    }
                }
                b"imagedata" => {
                    if let Some(rid) = attr_val(e, b"id") {
                        if let Some(file) = extract_img(&rid) {
                            pending_images.push(file);
                        }
                    }
                }
                _ => {}
            },
            Ok(Event::Text(ref t)) if in_t => {
                if let Ok(s) = t.unescape() {
                    t_buf.push_str(&s);
                }
            }
            Ok(Event::End(ref e)) => match local_name(e.name().as_ref()) {
                b"t" => {
                    in_t = false;
                    if !t_buf.is_empty() {
                        if in_tc {
                            cur_cell.push_str(&t_buf);
                        } else if in_r {
                            total_chars += t_buf.chars().count();
                            p_spans.push(InlineSpan {
                                text: std::mem::take(&mut t_buf),
                                bold: r_bold,
                                italic: r_italic,
                                code: false,
                                strike: r_strike,
                                underline: r_underline,
                                color: r_color.clone(),
                                link: None,
                            });
                        }
                    }
                }
                b"r" => {
                    in_r = false;
                }
                b"p" => {
                    in_p = false;
                    if in_tc {
                        if !cur_cell.ends_with('\n') && !cur_cell.is_empty() {
                            cur_cell.push(' ');
                        }
                    } else {
                        let spans = std::mem::take(&mut p_spans);
                        let text: String = spans.iter().map(|s| s.text.as_str()).collect();
                        let trimmed = text.trim().to_string();
                        if !trimmed.is_empty() {
                            if let Some(lvl) = style_to_heading_level(&p_style) {
                                blocks.push(Block::Heading {
                                    level: lvl,
                                    text: trimmed,
                                    spans,
                                });
                            } else if p_is_list {
                                blocks.push(Block::ListItem {
                                    ordered: false,
                                    depth: p_list_level,
                                    marker: "•".to_string(),
                                    text: trimmed,
                                    spans,
                                });
                            } else {
                                blocks.push(Block::Paragraph {
                                    text: trimmed,
                                    spans,
                                    align: p_align.take(),
                                });
                            }
                        }
                        for img in pending_images.drain(..) {
                            blocks.push(Block::Image {
                                file: img,
                                alt: String::new(),
                                width: 0,
                                height: 0,
                            });
                        }
                    }
                }
                b"tc" if in_tbl => {
                    in_tc = false;
                    cur_row.push(std::mem::take(&mut cur_cell).trim().to_string());
                }
                b"tr" if in_tbl => {
                    if !cur_row.is_empty() {
                        tbl_rows.push(std::mem::take(&mut cur_row));
                    }
                }
                b"tbl" => {
                    in_tbl = false;
                    if !tbl_rows.is_empty() {
                        let mut rows = std::mem::take(&mut tbl_rows);
                        let headers = if rows.len() > 1 { rows.remove(0) } else { Vec::new() };
                        blocks.push(Block::Table {
                            data: TableData {
                                headers,
                                rows,
                                col_widths: Vec::new(),
                            },
                        });
                    }
                }
                _ => {}
            },
            Ok(Event::Eof) => break,
            Err(e) => {
                return Err(format!("DOCX XML parse error: {}", e));
            }
            _ => {}
        }
        buf.clear();
    }

    // Build chunks & TOC
    let mut chunks = Vec::new();
    let mut toc = Vec::new();
    let mut cur_blocks = Vec::new();
    let mut cur_title = title.to_string();
    let should_split = blocks.len() > 260;

    for b in blocks {
        if let Block::Heading { level, ref text, .. } = b {
            if should_split && level == 1 && cur_blocks.len() >= 25 {
                let idx = chunks.len();
                chunks.push(DocChunk {
                    index: idx,
                    title: std::mem::replace(&mut cur_title, text.clone()),
                    blocks: std::mem::take(&mut cur_blocks),
                    raw_text: None,
                    sheet: None,
                    slide: None,
                });
            }
            toc.push(TocItem {
                title: text.clone(),
                chunk_index: chunks.len(),
                level,
                block_index: cur_blocks.len(),
            });
        }
        cur_blocks.push(b);
    }

    let idx = chunks.len();
    chunks.push(DocChunk {
        index: idx,
        title: cur_title,
        blocks: cur_blocks,
        raw_text: None,
        sheet: None,
        slide: None,
    });

    if toc.is_empty() {
        toc.push(TocItem {
            title: title.to_string(),
            chunk_index: 0,
            level: 1,
            block_index: 0,
        });
    }

    let meta = ParsedDocMeta {
        book_id: book_id.to_string(),
        format: "docx".to_string(),
        title: title.to_string(),
        chunk_count: chunks.len(),
        chunk_kind: "chapters".to_string(),
        scanned_pdf: false,
        encoding: "OOXML".to_string(),
        total_chars,
        toc,
        warnings: Vec::new(),
    };
    Ok((meta, chunks))
}
