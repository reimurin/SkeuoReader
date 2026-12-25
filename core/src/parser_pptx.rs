use std::collections::HashMap;
use std::fs;
use std::path::Path;

use quick_xml::events::Event;
use quick_xml::Reader;

use crate::ir::{Block, DocChunk, InlineSpan, ParsedDocMeta, SlideData, SlideElement, TableData, TocItem};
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

fn parse_pres_info(xml: &str) -> (f32, f32, Vec<String>) {
    let mut cx = 12192000.0f32; // default 16:9 widescreen EMU
    let mut cy = 6858000.0f32;
    let mut rids = Vec::new();
    let mut reader = Reader::from_str(xml);
    let mut buf = Vec::new();
    loop {
        match reader.read_event_into(&mut buf) {
            Ok(Event::Empty(ref e)) | Ok(Event::Start(ref e)) => match local_name(e.name().as_ref()) {
                b"sldSz" => {
                    if let Some(w) = attr_val(e, b"cx").and_then(|s| s.parse::<f32>().ok()) {
                        if w > 0.0 { cx = w; }
                    }
                    if let Some(h) = attr_val(e, b"cy").and_then(|s| s.parse::<f32>().ok()) {
                        if h > 0.0 { cy = h; }
                    }
                }
                b"sldId" => {
                    if let Some(rid) = attr_val(e, b"id") {
                        rids.push(rid);
                    }
                }
                _ => {}
            },
            Ok(Event::Eof) | Err(_) => break,
            _ => {}
        }
        buf.clear();
    }
    (cx, cy, rids)
}

fn extract_plain_text(xml: &str) -> String {
    let mut reader = Reader::from_str(xml);
    let mut buf = Vec::new();
    let mut in_t = false;
    let mut out = String::new();
    loop {
        match reader.read_event_into(&mut buf) {
            Ok(Event::Start(ref e)) if local_name(e.name().as_ref()) == b"t" => in_t = true,
            Ok(Event::Text(ref t)) if in_t => {
                if let Ok(s) = t.unescape() {
                    out.push_str(&s);
                }
            }
            Ok(Event::End(ref e)) => match local_name(e.name().as_ref()) {
                b"t" => in_t = false,
                b"p" => {
                    if !out.ends_with('\n') && !out.is_empty() {
                        out.push('\n');
                    }
                }
                _ => {}
            },
            Ok(Event::Eof) | Err(_) => break,
            _ => {}
        }
        buf.clear();
    }
    out.trim().to_string()
}

pub fn parse_pptx(
    book_id: &str,
    title: &str,
    raw: &[u8],
    media_dir: &Path,
) -> Result<(ParsedDocMeta, Vec<DocChunk>), String> {
    let zip = ZipArchive::parse(raw)?;
    let pres_xml = zip.read_entry_str("ppt/presentation.xml")?;
    let pres_rels = zip
        .read_entry_str("ppt/_rels/presentation.xml.rels")
        .map(|s| parse_rels(&s))
        .unwrap_or_default();

    let (sld_w, sld_h, sld_rids) = parse_pres_info(&pres_xml);
    let aspect = (sld_w / sld_h).clamp(0.6, 2.6);

    let mut slide_paths: Vec<String> = sld_rids
        .iter()
        .filter_map(|rid| pres_rels.get(rid))
        .map(|t| resolve_zip_path("ppt", t))
        .collect();

    if slide_paths.is_empty() {
        let mut fallback: Vec<String> = zip
            .entry_names()
            .iter()
            .filter(|n| n.starts_with("ppt/slides/slide") && n.ends_with(".xml"))
            .cloned()
            .collect();
        fallback.sort();
        slide_paths = fallback;
    }

    let _ = fs::create_dir_all(media_dir);
    let mut media_cache: HashMap<String, String> = HashMap::new();
    let mut chunks = Vec::new();
    let mut toc = Vec::new();
    let mut total_chars = 0usize;

    for (idx, spath) in slide_paths.iter().enumerate() {
        let Ok(xml) = zip.read_entry_str(spath) else {
            continue;
        };
        let fname = spath.rsplit('/').next().unwrap_or("slide1.xml");
        let base_dir = spath.rsplit_once('/').map(|(d, _)| d).unwrap_or("ppt/slides");
        let rels_path = format!("{}/_rels/{}.rels", base_dir, fname);
        let srels = zip
            .read_entry_str(&rels_path)
            .map(|s| parse_rels(&s))
            .unwrap_or_default();

        // Speaker notes if present
        let mut notes = String::new();
        for target in srels.values() {
            if target.contains("notesSlide") {
                let np = resolve_zip_path(base_dir, target);
                if let Ok(nxml) = zip.read_entry_str(&np) {
                    notes = extract_plain_text(&nxml);
                    break;
                }
            }
        }

        let mut reader = Reader::from_str(&xml);
        let mut buf = Vec::new();
        let mut elements: Vec<SlideElement> = Vec::new();
        let mut blocks: Vec<Block> = Vec::new();
        let mut slide_bg: Option<String> = None;
        let mut slide_title = String::new();

        // Shape parsing state
        let mut in_bg = false;
        let mut in_sp = false;
        let mut in_pic = false;
        let mut in_xfrm = false;
        let mut in_tx = false;
        let mut in_t = false;
        let mut is_title_ph = false;

        let mut cur_x = 0.0f32;
        let mut cur_y = 0.0f32;
        let mut cur_w = 0.0f32;
        let mut cur_h = 0.0f32;
        let mut cur_paras: Vec<String> = Vec::new();
        let mut cur_para = String::new();
        let mut cur_font_sz = 0.0f32;
        let mut cur_bold = false;
        let mut cur_color: Option<String> = None;
        let mut cur_bg: Option<String> = None;
        let mut cur_align: Option<String> = None;
        let mut cur_img: Option<String> = None;

        // Table state inside graphicFrame
        let mut in_tbl = false;
        let mut tbl_rows: Vec<Vec<String>> = Vec::new();
        let mut cur_row: Vec<String> = Vec::new();
        let mut in_tc = false;
        let mut cur_cell = String::new();
        let mut tbl_geom = (0.0f32, 0.0f32, 0.8f32, 0.4f32);

        let mut extract_slide_img = |rid: &str| -> Option<String> {
            let target = srels.get(rid)?;
            let ipath = resolve_zip_path(base_dir, target);
            if let Some(existing) = media_cache.get(&ipath) {
                return Some(existing.clone());
            }
            if let Ok(bytes) = zip.read_entry(&ipath) {
                let iname = ipath.rsplit('/').next().unwrap_or("slide.bin");
                let safe = format!("pptx_{}_{}", media_cache.len(), iname);
                if fs::write(media_dir.join(&safe), &bytes).is_ok() {
                    media_cache.insert(ipath, safe.clone());
                    return Some(safe);
                }
            }
            None
        };

        loop {
            match reader.read_event_into(&mut buf) {
                Ok(Event::Start(ref e)) => match local_name(e.name().as_ref()) {
                    b"bg" => in_bg = true,
                    b"sp" => {
                        in_sp = true;
                        is_title_ph = false;
                        cur_x = 0.0; cur_y = 0.0; cur_w = 0.0; cur_h = 0.0;
                        cur_paras.clear();
                        cur_para.clear();
                        cur_font_sz = 0.0;
                        cur_bold = false;
                        cur_color = None;
                        cur_bg = None;
                        cur_align = None;
                    }
                    b"pic" => {
                        in_pic = true;
                        cur_x = 0.0; cur_y = 0.0; cur_w = 0.0; cur_h = 0.0;
                        cur_img = None;
                    }
                    b"xfrm" => in_xfrm = true,
                    b"txBody" => in_tx = true,
                    b"p" if in_sp || in_tc => {
                        cur_para.clear();
                    }
                    b"pPr" if in_sp => {
                        if let Some(al) = attr_val(e, b"algn") {
                            cur_align = Some(al);
                        }
                    }
                    b"rPr" if in_sp => {
                        if let Some(sz) = attr_val(e, b"sz").and_then(|s| s.parse::<f32>().ok()) {
                            if cur_font_sz == 0.0 {
                                cur_font_sz = sz / 100.0;
                            }
                        }
                        if attr_val(e, b"b").as_deref() == Some("1") {
                            cur_bold = true;
                        }
                    }
                    b"t" if in_sp || in_tc => in_t = true,
                    b"tbl" => {
                        in_tbl = true;
                        tbl_rows.clear();
                        tbl_geom = (cur_x, cur_y, cur_w, cur_h);
                    }
                    b"tr" if in_tbl => cur_row.clear(),
                    b"tc" if in_tbl => {
                        in_tc = true;
                        cur_cell.clear();
                    }
                    _ => {}
                },
                Ok(Event::Empty(ref e)) => match local_name(e.name().as_ref()) {
                    b"ph" if in_sp => {
                        if let Some(t) = attr_val(e, b"type") {
                            if t == "title" || t == "ctrTitle" {
                                is_title_ph = true;
                            }
                        }
                    }
                    b"off" if in_xfrm => {
                        cur_x = attr_val(e, b"x").and_then(|s| s.parse::<f32>().ok()).unwrap_or(0.0) / sld_w;
                        cur_y = attr_val(e, b"y").and_then(|s| s.parse::<f32>().ok()).unwrap_or(0.0) / sld_h;
                    }
                    b"ext" if in_xfrm => {
                        cur_w = attr_val(e, b"cx").and_then(|s| s.parse::<f32>().ok()).unwrap_or(0.0) / sld_w;
                        cur_h = attr_val(e, b"cy").and_then(|s| s.parse::<f32>().ok()).unwrap_or(0.0) / sld_h;
                    }
                    b"srgbClr" => {
                        if let Some(hex) = attr_val(e, b"val") {
                            if hex.len() == 6 {
                                let c = format!("#{}", hex);
                                if in_bg && slide_bg.is_none() {
                                    slide_bg = Some(c);
                                } else if in_sp && !in_tx && cur_bg.is_none() {
                                    cur_bg = Some(c);
                                } else if in_sp && in_tx && cur_color.is_none() {
                                    cur_color = Some(c);
                                }
                            }
                        }
                    }
                    b"pPr" if in_sp => {
                        if let Some(al) = attr_val(e, b"algn") {
                            cur_align = Some(al);
                        }
                    }
                    b"rPr" if in_sp => {
                        if let Some(sz) = attr_val(e, b"sz").and_then(|s| s.parse::<f32>().ok()) {
                            if cur_font_sz == 0.0 {
                                cur_font_sz = sz / 100.0;
                            }
                        }
                        if attr_val(e, b"b").as_deref() == Some("1") {
                            cur_bold = true;
                        }
                    }
                    b"blip" if in_pic => {
                        if let Some(rid) = attr_val(e, b"embed") {
                            cur_img = extract_slide_img(&rid);
                        }
                    }
                    b"br" => {
                        if in_tc { cur_cell.push(' '); }
                        else if in_sp { cur_para.push('\n'); }
                    }
                    _ => {}
                },
                Ok(Event::Text(ref t)) if in_t => {
                    if let Ok(s) = t.unescape() {
                        if in_tc {
                            cur_cell.push_str(&s);
                        } else {
                            cur_para.push_str(&s);
                        }
                    }
                }
                Ok(Event::End(ref e)) => match local_name(e.name().as_ref()) {
                    b"bg" => in_bg = false,
                    b"xfrm" => in_xfrm = false,
                    b"txBody" => in_tx = false,
                    b"t" => in_t = false,
                    b"p" => {
                        if in_tc {
                            if !cur_cell.is_empty() && !cur_cell.ends_with(' ') {
                                cur_cell.push(' ');
                            }
                        } else if in_sp {
                            let p = std::mem::take(&mut cur_para).trim().to_string();
                            if !p.is_empty() {
                                cur_paras.push(p);
                            }
                        }
                    }
                    b"sp" => {
                        in_sp = false;
                        let full = cur_paras.join("\n");
                        if !full.is_empty() {
                            total_chars += full.chars().count();
                            if (is_title_ph || slide_title.is_empty()) && cur_paras.len() >= 1 {
                                let cand = cur_paras[0].trim();
                                if !cand.is_empty() && cand.chars().count() <= 60 {
                                    if is_title_ph || slide_title.is_empty() {
                                        slide_title = cand.to_string();
                                    }
                                }
                            }
                            elements.push(SlideElement {
                                kind: "text".to_string(),
                                x: cur_x.clamp(0.0, 1.0),
                                y: cur_y.clamp(0.0, 1.0),
                                w: cur_w.clamp(0.04, 1.0),
                                h: cur_h.clamp(0.03, 1.0),
                                text: full.clone(),
                                font_size: if cur_font_sz > 0.0 { cur_font_sz } else if is_title_ph { 28.0 } else { 18.0 },
                                bold: cur_bold || is_title_ph,
                                color: cur_color.take(),
                                bg_color: cur_bg.take(),
                                align: cur_align.take(),
                                image_file: None,
                                table: None,
                            });
                            if is_title_ph {
                                blocks.push(Block::Heading {
                                    level: 2,
                                    text: full,
                                    spans: Vec::new(),
                                });
                            } else {
                                let multi = cur_paras.len() > 1;
                                for p in cur_paras.drain(..) {
                                    if multi {
                                        blocks.push(Block::ListItem {
                                            ordered: false,
                                            depth: 0,
                                            marker: "•".to_string(),
                                            text: p,
                                            spans: Vec::new(),
                                        });
                                    } else {
                                        blocks.push(Block::Paragraph {
                                            text: p,
                                            spans: Vec::new(),
                                            align: None,
                                        });
                                    }
                                }
                            }
                        } else if cur_bg.is_some() && cur_w > 0.01 && cur_h > 0.01 {
                            elements.push(SlideElement {
                                kind: "rect".to_string(),
                                x: cur_x.clamp(0.0, 1.0),
                                y: cur_y.clamp(0.0, 1.0),
                                w: cur_w.clamp(0.01, 1.0),
                                h: cur_h.clamp(0.01, 1.0),
                                text: String::new(),
                                font_size: 0.0,
                                bold: false,
                                color: None,
                                bg_color: cur_bg.take(),
                                align: None,
                                image_file: None,
                                table: None,
                            });
                        }
                    }
                    b"pic" => {
                        in_pic = false;
                        if let Some(img) = cur_img.take() {
                            elements.push(SlideElement {
                                kind: "image".to_string(),
                                x: cur_x.clamp(0.0, 1.0),
                                y: cur_y.clamp(0.0, 1.0),
                                w: cur_w.clamp(0.05, 1.0),
                                h: cur_h.clamp(0.05, 1.0),
                                text: String::new(),
                                font_size: 0.0,
                                bold: false,
                                color: None,
                                bg_color: None,
                                align: None,
                                image_file: Some(img.clone()),
                                table: None,
                            });
                            blocks.push(Block::Image {
                                file: img,
                                alt: String::new(),
                                width: 0,
                                height: 0,
                            });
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
                            let td = TableData {
                                headers,
                                rows,
                                col_widths: Vec::new(),
                            };
                            elements.push(SlideElement {
                                kind: "table".to_string(),
                                x: tbl_geom.0.clamp(0.0, 1.0),
                                y: tbl_geom.1.clamp(0.0, 1.0),
                                w: tbl_geom.2.clamp(0.2, 1.0),
                                h: tbl_geom.3.clamp(0.15, 1.0),
                                text: String::new(),
                                font_size: 12.0,
                                bold: false,
                                color: None,
                                bg_color: None,
                                align: None,
                                image_file: None,
                                table: Some(td.clone()),
                            });
                            blocks.push(Block::Table { data: td });
                        }
                    }
                    _ => {}
                },
                Ok(Event::Eof) => break,
                Err(_) => break,
                _ => {}
            }
            buf.clear();
        }

        if !notes.is_empty() {
            blocks.push(Block::Quote {
                text: format!("演讲者备注：{}", notes),
                spans: vec![InlineSpan::plain(format!("演讲者备注：{}", notes))],
            });
        }

        let display_title = if slide_title.is_empty() {
            format!("第 {} 页", idx + 1)
        } else {
            format!("{}. {}", idx + 1, slide_title)
        };

        let slide_data = SlideData {
            index: idx,
            title: display_title.clone(),
            bg_color: slide_bg,
            aspect,
            elements,
            blocks: blocks.clone(),
            notes,
        };

        toc.push(TocItem {
            title: display_title.clone(),
            chunk_index: idx,
            level: 1,
            block_index: 0,
        });
        chunks.push(DocChunk {
            index: idx,
            title: display_title,
            blocks,
            raw_text: None,
            sheet: None,
            slide: Some(slide_data),
        });
    }

    let meta = ParsedDocMeta {
        book_id: book_id.to_string(),
        format: "pptx".to_string(),
        title: title.to_string(),
        chunk_count: chunks.len(),
        chunk_kind: "slides".to_string(),
        scanned_pdf: false,
        encoding: "OOXML".to_string(),
        total_chars,
        toc,
        warnings: Vec::new(),
    };
    Ok((meta, chunks))
}
