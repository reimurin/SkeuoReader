use pulldown_cmark::{Event, HeadingLevel, Options, Parser, Tag, TagEnd};

use crate::ir::{Block, DocChunk, InlineSpan, ParsedDocMeta, TableData, TocItem};
use crate::parser_txt::decode_bytes;

fn spans_to_plain(spans: &[InlineSpan]) -> String {
    let mut s = String::new();
    for sp in spans {
        s.push_str(&sp.text);
    }
    s
}

pub fn parse_md(book_id: &str, title: &str, raw: &[u8]) -> (ParsedDocMeta, Vec<DocChunk>) {
    let (decoded, enc) = decode_bytes(raw);
    let total_chars = decoded.chars().count();

    let mut opts = Options::empty();
    opts.insert(Options::ENABLE_TABLES);
    opts.insert(Options::ENABLE_STRIKETHROUGH);
    opts.insert(Options::ENABLE_TASKLISTS);

    let parser = Parser::new_ext(&decoded, opts);

    let mut blocks: Vec<Block> = Vec::new();
    let mut bold = false;
    let mut italic = false;
    let mut strike = false;
    let mut link_url: Option<String> = None;

    let mut cur_spans: Vec<InlineSpan> = Vec::new();
    let mut in_heading: Option<u8> = None;
    let mut in_para = false;
    let mut quote_depth = 0usize;
    let mut list_stack: Vec<Option<u64>> = Vec::new();
    let mut in_item = false;
    let mut in_code_block = false;
    let mut code_lang = String::new();
    let mut code_buf = String::new();

    // Table state
    let mut in_table = false;
    let mut in_table_head = false;
    let mut table_headers: Vec<String> = Vec::new();
    let mut table_rows: Vec<Vec<String>> = Vec::new();
    let mut cur_row: Vec<String> = Vec::new();
    let mut cur_cell = String::new();

    let push_span = |spans: &mut Vec<InlineSpan>,
                     txt: &str,
                     b: bool,
                     it: bool,
                     st: bool,
                     cd: bool,
                     lk: &Option<String>| {
        if txt.is_empty() {
            return;
        }
        spans.push(InlineSpan {
            text: txt.to_string(),
            bold: b,
            italic: it,
            code: cd,
            strike: st,
            underline: false,
            color: None,
            link: lk.clone(),
        });
    };

    for event in parser {
        match event {
            Event::Start(tag) => match tag {
                Tag::Heading { level, .. } => {
                    in_heading = Some(match level {
                        HeadingLevel::H1 => 1,
                        HeadingLevel::H2 => 2,
                        HeadingLevel::H3 => 3,
                        HeadingLevel::H4 => 4,
                        HeadingLevel::H5 => 5,
                        HeadingLevel::H6 => 6,
                    });
                    cur_spans.clear();
                }
                Tag::Paragraph => {
                    if !in_item {
                        in_para = true;
                        cur_spans.clear();
                    }
                }
                Tag::BlockQuote(_) => {
                    quote_depth += 1;
                }
                Tag::CodeBlock(kind) => {
                    in_code_block = true;
                    code_buf.clear();
                    code_lang = match kind {
                        pulldown_cmark::CodeBlockKind::Fenced(s) => s.split_whitespace().next().unwrap_or("").to_string(),
                        _ => String::new(),
                    };
                }
                Tag::List(start) => {
                    if in_item && !cur_spans.is_empty() {
                        let depth = list_stack.len().saturating_sub(1) as u8;
                        let ordered = list_stack.last().copied().flatten().is_some();
                        let marker = if let Some(Some(n)) = list_stack.last_mut() {
                            let m = format!("{}.", *n);
                            *n += 1;
                            m
                        } else {
                            "•".to_string()
                        };
                        let spans = std::mem::take(&mut cur_spans);
                        let text = spans_to_plain(&spans);
                        blocks.push(Block::ListItem { ordered, depth, marker, text, spans });
                    }
                    list_stack.push(start);
                }
                Tag::Item => {
                    in_item = true;
                    cur_spans.clear();
                }
                Tag::Strong => bold = true,
                Tag::Emphasis => italic = true,
                Tag::Strikethrough => strike = true,
                Tag::Link { dest_url, .. } => link_url = Some(dest_url.to_string()),
                Tag::Table(_) => {
                    in_table = true;
                    table_headers.clear();
                    table_rows.clear();
                }
                Tag::TableHead => {
                    in_table_head = true;
                    cur_row.clear();
                }
                Tag::TableRow => {
                    cur_row.clear();
                }
                Tag::TableCell => {
                    cur_cell.clear();
                }
                _ => {}
            },
            Event::End(tag_end) => match tag_end {
                TagEnd::Heading(_) => {
                    if let Some(lvl) = in_heading.take() {
                        let spans = std::mem::take(&mut cur_spans);
                        let text = spans_to_plain(&spans).trim().to_string();
                        if !text.is_empty() {
                            blocks.push(Block::Heading { level: lvl, text, spans });
                        }
                    }
                }
                TagEnd::Paragraph => {
                    if !in_item && in_para {
                        in_para = false;
                        let spans = std::mem::take(&mut cur_spans);
                        let text = spans_to_plain(&spans).trim().to_string();
                        if !text.is_empty() {
                            if quote_depth > 0 {
                                blocks.push(Block::Quote { text, spans });
                            } else {
                                blocks.push(Block::Paragraph { text, spans, align: None });
                            }
                        }
                    }
                }
                TagEnd::BlockQuote(_) => {
                    quote_depth = quote_depth.saturating_sub(1);
                }
                TagEnd::CodeBlock => {
                    in_code_block = false;
                    blocks.push(Block::Code {
                        lang: std::mem::take(&mut code_lang),
                        code: std::mem::take(&mut code_buf).trim_end_matches('\n').to_string(),
                    });
                }
                TagEnd::List(_) => {
                    list_stack.pop();
                }
                TagEnd::Item => {
                    if !cur_spans.is_empty() {
                        let depth = list_stack.len().saturating_sub(1) as u8;
                        let ordered = list_stack.last().copied().flatten().is_some();
                        let marker = if let Some(Some(n)) = list_stack.last_mut() {
                            let m = format!("{}.", *n);
                            *n += 1;
                            m
                        } else {
                            "•".to_string()
                        };
                        let spans = std::mem::take(&mut cur_spans);
                        let text = spans_to_plain(&spans).trim().to_string();
                        if !text.is_empty() {
                            blocks.push(Block::ListItem { ordered, depth, marker, text, spans });
                        }
                    }
                    in_item = false;
                }
                TagEnd::Strong => bold = false,
                TagEnd::Emphasis => italic = false,
                TagEnd::Strikethrough => strike = false,
                TagEnd::Link => link_url = None,
                TagEnd::TableCell => {
                    cur_row.push(std::mem::take(&mut cur_cell).trim().to_string());
                }
                TagEnd::TableHead => {
                    in_table_head = false;
                    table_headers = std::mem::take(&mut cur_row);
                }
                TagEnd::TableRow => {
                    if !in_table_head && !cur_row.is_empty() {
                        table_rows.push(std::mem::take(&mut cur_row));
                    }
                }
                TagEnd::Table => {
                    in_table = false;
                    if !table_headers.is_empty() || !table_rows.is_empty() {
                        blocks.push(Block::Table {
                            data: TableData {
                                headers: std::mem::take(&mut table_headers),
                                rows: std::mem::take(&mut table_rows),
                                col_widths: Vec::new(),
                            },
                        });
                    }
                }
                _ => {}
            },
            Event::Text(t) => {
                if in_code_block {
                    code_buf.push_str(&t);
                } else if in_table {
                    cur_cell.push_str(&t);
                } else {
                    push_span(&mut cur_spans, &t, bold, italic, strike, false, &link_url);
                }
            }
            Event::Code(c) => {
                if in_table {
                    cur_cell.push_str(&c);
                } else {
                    push_span(&mut cur_spans, &c, bold, italic, strike, true, &link_url);
                }
            }
            Event::SoftBreak => {
                if in_code_block {
                    code_buf.push('\n');
                } else if in_table {
                    cur_cell.push(' ');
                } else {
                    push_span(&mut cur_spans, "\n", false, false, false, false, &None);
                }
            }
            Event::HardBreak => {
                if in_table {
                    cur_cell.push(' ');
                } else {
                    push_span(&mut cur_spans, "\n", false, false, false, false, &None);
                }
            }
            Event::Rule => blocks.push(Block::Rule),
            Event::TaskListMarker(checked) => {
                let m = if checked { "☑ " } else { "☐ " };
                push_span(&mut cur_spans, m, false, false, false, false, &None);
            }
            _ => {}
        }
    }

    // Split huge markdown docs into chunks at H1/H2 boundaries, keeping small docs as 1 chunk
    let mut chunks = Vec::new();
    let mut toc = Vec::new();
    let mut cur_blocks = Vec::new();
    let mut cur_title = title.to_string();
    let should_split = blocks.len() > 250;

    for b in blocks {
        if let Block::Heading { level, ref text, .. } = b {
            if should_split && level <= 2 && cur_blocks.len() >= 25 {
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
        raw_text: if idx == 0 && decoded.len() < 200_000 { Some(decoded) } else { None },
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
        format: "md".to_string(),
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
