use lopdf::Document;

use crate::ir::{Block, DocChunk, ParsedDocMeta, TocItem};

/// Extract text per page + metadata via pure-Rust `lopdf`.
/// Scanned/image-only PDFs are flagged (`scanned_pdf = true`) so the iOS 6 UI
/// automatically falls back to crisp native `CGPDFDocument` vector rendering!
pub fn parse_pdf(book_id: &str, title: &str, raw: &[u8]) -> Result<(ParsedDocMeta, Vec<DocChunk>), String> {
    let doc = Document::load_mem(raw).map_err(|e| format!("PDF parse failed: {}", e))?;
    let pages = doc.get_pages();
    let total_pages = pages.len();
    if total_pages == 0 {
        return Err("PDF has no pages".to_string());
    }

    let mut page_nums: Vec<u32> = pages.keys().copied().collect();
    page_nums.sort();

    let mut chunks = Vec::with_capacity(total_pages);
    let mut toc = Vec::new();
    let mut total_chars = 0usize;
    let mut warnings = Vec::new();

    // Limit deep text extraction on massive 1000+ page PDFs to keep 512MB RAM happy
    let extract_limit = total_pages.min(300);
    if total_pages > extract_limit {
        warnings.push(format!(
            "PDF 共 {} 页：重排模式提取前 {} 页，原排版模式可浏览全部页面",
            total_pages, extract_limit
        ));
    }

    for (idx, pnum) in page_nums.iter().enumerate() {
        let mut blocks = Vec::new();
        let mut page_text = String::new();
        if idx < extract_limit {
            if let Ok(txt) = doc.extract_text(&[*pnum]) {
                page_text = txt.replace("\r\n", "\n").replace('\r', "\n");
            }
        }
        let trimmed_all = page_text.trim();
        if !trimmed_all.is_empty() {
            total_chars += trimmed_all.chars().count();
            for para in trimmed_all.split("\n\n") {
                let cleaned = para
                    .lines()
                    .map(|l| l.trim())
                    .filter(|l| !l.is_empty())
                    .collect::<Vec<_>>()
                    .join(" ");
                if !cleaned.is_empty() {
                    blocks.push(Block::Paragraph {
                        text: cleaned,
                        spans: Vec::new(),
                        align: None,
                    });
                }
            }
        }
        let label = format!("第 {} 页", pnum);
        if idx == 0 || (idx + 1) % 10 == 0 || total_pages <= 50 {
            toc.push(TocItem {
                title: label.clone(),
                chunk_index: idx,
                level: 1,
                block_index: 0,
            });
        }
        chunks.push(DocChunk {
            index: idx,
            title: label,
            blocks,
            raw_text: if trimmed_all.is_empty() { None } else { Some(page_text) },
            sheet: None,
            slide: None,
        });
    }

    let avg_chars = total_chars / total_pages.min(extract_limit).max(1);
    let scanned_pdf = avg_chars < 15;
    if scanned_pdf {
        warnings.push("检测到可能是扫描版/图片型 PDF，已自动推荐「原排版」矢量浏览模式。".to_string());
    }

    let meta = ParsedDocMeta {
        book_id: book_id.to_string(),
        format: "pdf".to_string(),
        title: title.to_string(),
        chunk_count: chunks.len(),
        chunk_kind: "pages".to_string(),
        scanned_pdf,
        encoding: "PDF".to_string(),
        total_chars,
        toc,
        warnings,
    };
    Ok((meta, chunks))
}
