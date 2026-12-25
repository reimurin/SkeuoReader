use std::collections::HashMap;

use quick_xml::events::Event;
use quick_xml::Reader;

use crate::ir::{Block, DocChunk, ParsedDocMeta, SheetData, TableData, TocItem};
use crate::parser_txt::decode_bytes;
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

/// Convert Excel column letters (e.g. "A" -> 0, "AA" -> 26) and row number ("C12" -> (11, 2)).
fn parse_cell_ref(r: &str) -> Option<(usize, usize)> {
    let mut col = 0usize;
    let mut row = 0usize;
    let mut seen_digit = false;
    for b in r.bytes() {
        if b.is_ascii_alphabetic() && !seen_digit {
            let v = (b.to_ascii_uppercase() - b'A') as usize + 1;
            col = col.checked_mul(26)?.checked_add(v)?;
        } else if b.is_ascii_digit() {
            seen_digit = true;
            row = row.checked_mul(10)?.checked_add((b - b'0') as usize)?;
        }
    }
    if col == 0 || row == 0 {
        None
    } else {
        Some((row - 1, col - 1))
    }
}

fn parse_range_ref(r: &str) -> Option<[usize; 4]> {
    let mut it = r.split(':');
    let a = parse_cell_ref(it.next()?)?;
    let b = it.next().and_then(parse_cell_ref).unwrap_or(a);
    Some([a.0, a.1, b.0, b.1])
}

fn parse_shared_strings(xml: &str) -> Vec<String> {
    let mut out = Vec::new();
    let mut reader = Reader::from_str(xml);
    let mut buf = Vec::new();
    let mut in_si = false;
    let mut in_t = false;
    let mut in_rph = false;
    let mut cur = String::new();

    loop {
        match reader.read_event_into(&mut buf) {
            Ok(Event::Start(ref e)) => match local_name(e.name().as_ref()) {
                b"si" => {
                    in_si = true;
                    cur.clear();
                }
                b"rPh" => in_rph = true,
                b"t" if in_si && !in_rph => in_t = true,
                _ => {}
            },
            Ok(Event::Text(ref t)) if in_t => {
                if let Ok(s) = t.unescape() {
                    cur.push_str(&s);
                }
            }
            Ok(Event::End(ref e)) => match local_name(e.name().as_ref()) {
                b"t" => in_t = false,
                b"rPh" => in_rph = false,
                b"si" => {
                    in_si = false;
                    out.push(std::mem::take(&mut cur));
                }
                _ => {}
            },
            Ok(Event::Eof) | Err(_) => break,
            _ => {}
        }
        buf.clear();
    }
    out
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

fn parse_workbook_sheets(xml: &str) -> Vec<(String, String)> {
    let mut sheets = Vec::new();
    let mut reader = Reader::from_str(xml);
    let mut buf = Vec::new();
    loop {
        match reader.read_event_into(&mut buf) {
            Ok(Event::Empty(ref e)) | Ok(Event::Start(ref e)) => {
                if local_name(e.name().as_ref()) == b"sheet" {
                    if let (Some(name), Some(rid)) = (attr_val(e, b"name"), attr_val(e, b"id")) {
                        sheets.push((name, rid));
                    }
                }
            }
            Ok(Event::Eof) | Err(_) => break,
            _ => {}
        }
        buf.clear();
    }
    sheets
}

fn sheet_to_blocks(sheet: &SheetData) -> Vec<Block> {
    let mut blocks = Vec::new();
    blocks.push(Block::Heading {
        level: 2,
        text: format!("{}（{} 行 × {} 列）", sheet.name, sheet.total_rows, sheet.total_cols),
        spans: Vec::new(),
    });
    if sheet.rows.is_empty() {
        blocks.push(Block::Paragraph {
            text: "（此工作表为空）".to_string(),
            spans: Vec::new(),
            align: None,
        });
        return blocks;
    }
    let headers = sheet.rows[0].clone();
    let body_rows = if sheet.rows.len() > 1 {
        sheet.rows[1..].to_vec()
    } else {
        Vec::new()
    };
    blocks.push(Block::Table {
        data: TableData {
            headers,
            rows: body_rows,
            col_widths: sheet.col_widths.clone(),
        },
    });
    if sheet.truncated {
        blocks.push(Block::Quote {
            text: "为保护老设备 512MB 内存，仅预览前 400 行 × 32 列。".to_string(),
            spans: Vec::new(),
        });
    }
    blocks
}

fn clean_number_str(s: &str) -> String {
    if let Ok(v) = s.parse::<f64>() {
        if v.is_finite() {
            if (v - v.round()).abs() < 1e-9 && v.abs() < 1e15 {
                return format!("{}", v.round() as i64);
            }
            let fmt = format!("{:.4}", v);
            return fmt.trim_end_matches('0').trim_end_matches('.').to_string();
        }
    }
    s.to_string()
}

pub fn parse_xlsx(book_id: &str, title: &str, raw: &[u8]) -> Result<(ParsedDocMeta, Vec<DocChunk>), String> {
    let zip = ZipArchive::parse(raw)?;
    let wb_xml = zip.read_entry_str("xl/workbook.xml")?;
    let rels = zip
        .read_entry_str("xl/_rels/workbook.xml.rels")
        .map(|s| parse_rels(&s))
        .unwrap_or_default();
    let shared = zip
        .read_entry_str("xl/sharedStrings.xml")
        .map(|s| parse_shared_strings(&s))
        .unwrap_or_default();
    let sheet_list = parse_workbook_sheets(&wb_xml);

    if sheet_list.is_empty() {
        return Err("XLSX contains no worksheets".to_string());
    }

    const MAX_ROWS: usize = 400;
    const MAX_COLS: usize = 32;

    let mut chunks = Vec::new();
    let mut toc = Vec::new();
    let mut warnings = Vec::new();
    let mut total_chars = 0usize;

    for (idx, (sheet_name, rid)) in sheet_list.iter().enumerate() {
        let Some(target) = rels.get(rid) else {
            continue;
        };
        let path = resolve_zip_path("xl", target);
        let Ok(xml) = zip.read_entry_str(&path) else {
            continue;
        };

        let mut reader = Reader::from_str(&xml);
        let mut buf = Vec::new();

        let mut row_map: HashMap<usize, Vec<(usize, String)>> = HashMap::new();
        let mut max_row = 0usize;
        let mut max_col = 0usize;
        let mut col_widths_map: HashMap<usize, f32> = HashMap::new();
        let mut merges: Vec<[usize; 4]> = Vec::new();
        let mut truncated = false;

        let mut cur_row_idx = 0usize;
        let mut cur_cell_pos: Option<(usize, usize)> = None;
        let mut cur_cell_type = String::new();
        let mut in_v = false;
        let mut in_t = false;
        let mut val_buf = String::new();

        loop {
            match reader.read_event_into(&mut buf) {
                Ok(Event::Empty(ref e)) => match local_name(e.name().as_ref()) {
                    b"col" => {
                        let min_c = attr_val(e, b"min").and_then(|s| s.parse::<usize>().ok()).unwrap_or(1);
                        let max_c = attr_val(e, b"max").and_then(|s| s.parse::<usize>().ok()).unwrap_or(min_c);
                        if let Some(w) = attr_val(e, b"width").and_then(|s| s.parse::<f32>().ok()) {
                            for c in min_c..=max_c.min(MAX_COLS) {
                                col_widths_map.insert(c.saturating_sub(1), w);
                            }
                        }
                    }
                    b"mergeCell" => {
                        if let Some(r) = attr_val(e, b"ref") {
                            if let Some(rng) = parse_range_ref(&r) {
                                if rng[0] < MAX_ROWS && rng[1] < MAX_COLS {
                                    merges.push([
                                        rng[0],
                                        rng[1],
                                        rng[2].min(MAX_ROWS - 1),
                                        rng[3].min(MAX_COLS - 1),
                                    ]);
                                }
                            }
                        }
                    }
                    _ => {}
                },
                Ok(Event::Start(ref e)) => match local_name(e.name().as_ref()) {
                    b"row" => {
                        if let Some(r) = attr_val(e, b"r").and_then(|s| s.parse::<usize>().ok()) {
                            cur_row_idx = r.saturating_sub(1);
                        }
                    }
                    b"c" => {
                        cur_cell_type = attr_val(e, b"t").unwrap_or_default();
                        cur_cell_pos = attr_val(e, b"r").and_then(|s| parse_cell_ref(&s));
                        if cur_cell_pos.is_none() {
                            let c = row_map.get(&cur_row_idx).map(|v| v.len()).unwrap_or(0);
                            cur_cell_pos = Some((cur_row_idx, c));
                        }
                        val_buf.clear();
                    }
                    b"v" => {
                        in_v = true;
                        val_buf.clear();
                    }
                    b"t" if cur_cell_pos.is_some() => {
                        in_t = true;
                    }
                    _ => {}
                },
                Ok(Event::Text(ref t)) if in_v || in_t => {
                    if let Ok(s) = t.unescape() {
                        val_buf.push_str(&s);
                    }
                }
                Ok(Event::End(ref e)) => match local_name(e.name().as_ref()) {
                    b"v" => in_v = false,
                    b"t" => in_t = false,
                    b"c" => {
                        if let Some((r, c)) = cur_cell_pos.take() {
                            let text = match cur_cell_type.as_str() {
                                "s" => val_buf
                                    .trim()
                                    .parse::<usize>()
                                    .ok()
                                    .and_then(|i| shared.get(i))
                                    .cloned()
                                    .unwrap_or_default(),
                                "b" => {
                                    if val_buf.trim() == "1" {
                                        "TRUE".to_string()
                                    } else {
                                        "FALSE".to_string()
                                    }
                                }
                                "str" | "inlineStr" | "e" => val_buf.clone(),
                                _ => clean_number_str(val_buf.trim()),
                            };
                            if !text.is_empty() {
                                max_row = max_row.max(r + 1);
                                max_col = max_col.max(c + 1);
                                if r < MAX_ROWS && c < MAX_COLS {
                                    total_chars += text.chars().count();
                                    row_map.entry(r).or_default().push((c, text));
                                } else {
                                    truncated = true;
                                }
                            }
                        }
                    }
                    b"row" => {
                        cur_row_idx += 1;
                    }
                    _ => {}
                },
                Ok(Event::Eof) => break,
                Err(_) => break,
                _ => {}
            }
            buf.clear();
        }

        let vis_rows = max_row.min(MAX_ROWS);
        let vis_cols = max_col.min(MAX_COLS);
        let mut grid = vec![vec![String::new(); vis_cols]; vis_rows];
        for (r, cols) in row_map {
            if r < vis_rows {
                for (c, val) in cols {
                    if c < vis_cols {
                        grid[r][c] = val;
                    }
                }
            }
        }

        // Compute normalized pixel widths (80..220pt)
        let mut col_widths = Vec::with_capacity(vis_cols);
        for c in 0..vis_cols {
            let w = col_widths_map
                .get(&c)
                .map(|v| (*v * 8.5).clamp(64.0, 220.0))
                .unwrap_or_else(|| {
                    let max_len = grid
                        .iter()
                        .take(30)
                        .map(|row| row.get(c).map(|s| s.chars().count()).unwrap_or(0))
                        .max()
                        .unwrap_or(6);
                    ((max_len as f32) * 11.0 + 20.0).clamp(68.0, 210.0)
                });
            col_widths.push(w);
        }

        if truncated {
            warnings.push(format!("工作表「{}」已截取前 {}×{} 显示", sheet_name, MAX_ROWS, MAX_COLS));
        }

        let sheet_data = SheetData {
            index: idx,
            name: sheet_name.clone(),
            total_rows: max_row,
            total_cols: max_col,
            truncated,
            col_widths,
            rows: grid,
            merges,
        };
        let blocks = sheet_to_blocks(&sheet_data);

        toc.push(TocItem {
            title: sheet_name.clone(),
            chunk_index: idx,
            level: 1,
            block_index: 0,
        });
        chunks.push(DocChunk {
            index: idx,
            title: sheet_name.clone(),
            blocks,
            raw_text: None,
            sheet: Some(sheet_data),
            slide: None,
        });
    }

    let meta = ParsedDocMeta {
        book_id: book_id.to_string(),
        format: "xlsx".to_string(),
        title: title.to_string(),
        chunk_count: chunks.len(),
        chunk_kind: "sheets".to_string(),
        scanned_pdf: false,
        encoding: "OOXML".to_string(),
        total_chars,
        toc,
        warnings,
    };
    Ok((meta, chunks))
}

fn split_csv_line(line: &str, delim: char) -> Vec<String> {
    let mut out = Vec::new();
    let mut cur = String::new();
    let mut in_quotes = false;
    let mut chars = line.chars().peekable();
    while let Some(c) = chars.next() {
        if in_quotes {
            if c == '"' {
                if chars.peek() == Some(&'"') {
                    chars.next();
                    cur.push('"');
                } else {
                    in_quotes = false;
                }
            } else {
                cur.push(c);
            }
        } else if c == '"' {
            in_quotes = true;
        } else if c == delim {
            out.push(std::mem::take(&mut cur));
        } else {
            cur.push(c);
        }
    }
    out.push(cur);
    out
}

pub fn parse_csv(book_id: &str, title: &str, raw: &[u8], is_tsv: bool) -> (ParsedDocMeta, Vec<DocChunk>) {
    let (decoded, enc) = decode_bytes(raw);
    let delim = if is_tsv { '\t' } else { ',' };
    let total_chars = decoded.chars().count();
    const MAX_ROWS: usize = 500;
    const MAX_COLS: usize = 32;

    let mut rows = Vec::new();
    let mut total_rows = 0usize;
    let mut max_cols = 0usize;
    let mut truncated = false;

    for line in decoded.lines() {
        if line.trim().is_empty() {
            continue;
        }
        total_rows += 1;
        let mut cells = split_csv_line(line, delim);
        max_cols = max_cols.max(cells.len());
        if rows.len() < MAX_ROWS {
            if cells.len() > MAX_COLS {
                cells.truncate(MAX_COLS);
                truncated = true;
            }
            rows.push(cells);
        } else {
            truncated = true;
        }
    }

    let vis_cols = max_cols.min(MAX_COLS);
    for r in &mut rows {
        r.resize(vis_cols, String::new());
    }
    let col_widths = (0..vis_cols)
        .map(|c| {
            let max_len = rows
                .iter()
                .take(30)
                .map(|row| row.get(c).map(|s| s.chars().count()).unwrap_or(0))
                .max()
                .unwrap_or(6);
            ((max_len as f32) * 11.0 + 20.0).clamp(68.0, 210.0)
        })
        .collect();

    let sheet_data = SheetData {
        index: 0,
        name: title.to_string(),
        total_rows,
        total_cols: max_cols,
        truncated,
        col_widths,
        rows,
        merges: Vec::new(),
    };
    let blocks = sheet_to_blocks(&sheet_data);
    let chunk = DocChunk {
        index: 0,
        title: title.to_string(),
        blocks,
        raw_text: None,
        sheet: Some(sheet_data),
        slide: None,
    };
    let meta = ParsedDocMeta {
        book_id: book_id.to_string(),
        format: "csv".to_string(),
        title: title.to_string(),
        chunk_count: 1,
        chunk_kind: "sheets".to_string(),
        scanned_pdf: false,
        encoding: enc.to_string(),
        total_chars,
        toc: vec![TocItem {
            title: title.to_string(),
            chunk_index: 0,
            level: 1,
            block_index: 0,
        }],
        warnings: Vec::new(),
    };
    (meta, vec![chunk])
}
