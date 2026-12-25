use serde::{Deserialize, Serialize};

#[derive(Clone, Debug, Serialize, Deserialize)]
pub struct TocItem {
    pub title: String,
    pub chunk_index: usize,
    pub level: u8,
    #[serde(default)]
    pub block_index: usize,
}

#[derive(Clone, Debug, Serialize, Deserialize)]
pub struct InlineSpan {
    pub text: String,
    #[serde(default, skip_serializing_if = "is_false")]
    pub bold: bool,
    #[serde(default, skip_serializing_if = "is_false")]
    pub italic: bool,
    #[serde(default, skip_serializing_if = "is_false")]
    pub code: bool,
    #[serde(default, skip_serializing_if = "is_false")]
    pub strike: bool,
    #[serde(default, skip_serializing_if = "is_false")]
    pub underline: bool,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub color: Option<String>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub link: Option<String>,
}

fn is_false(b: &bool) -> bool {
    !*b
}

impl InlineSpan {
    pub fn plain(text: impl Into<String>) -> Self {
        Self {
            text: text.into(),
            bold: false,
            italic: false,
            code: false,
            strike: false,
            underline: false,
            color: None,
            link: None,
        }
    }
}

#[derive(Clone, Debug, Serialize, Deserialize)]
pub struct TableData {
    #[serde(default)]
    pub headers: Vec<String>,
    pub rows: Vec<Vec<String>>,
    #[serde(default)]
    pub col_widths: Vec<f32>,
}

#[derive(Clone, Debug, Serialize, Deserialize)]
#[serde(tag = "kind", rename_all = "snake_case")]
pub enum Block {
    Heading {
        level: u8,
        text: String,
        #[serde(default)]
        spans: Vec<InlineSpan>,
    },
    Paragraph {
        text: String,
        #[serde(default)]
        spans: Vec<InlineSpan>,
        #[serde(default)]
        align: Option<String>,
    },
    Quote {
        text: String,
        #[serde(default)]
        spans: Vec<InlineSpan>,
    },
    Code {
        lang: String,
        code: String,
    },
    ListItem {
        ordered: bool,
        depth: u8,
        marker: String,
        text: String,
        #[serde(default)]
        spans: Vec<InlineSpan>,
    },
    Table {
        data: TableData,
    },
    Image {
        /// Filename relative to `/api/media/<book_id>/<file>`
        file: String,
        #[serde(default)]
        alt: String,
        #[serde(default)]
        width: u32,
        #[serde(default)]
        height: u32,
    },
    Rule,
    Preformatted {
        text: String,
    },
}

/// Proportional slide element for PPTX "Original Layout" mode (normalized 0.0..1.0).
#[derive(Clone, Debug, Serialize, Deserialize)]
pub struct SlideElement {
    pub kind: String, // "text" | "image" | "table" | "rect"
    pub x: f32,
    pub y: f32,
    pub w: f32,
    pub h: f32,
    #[serde(default)]
    pub text: String,
    #[serde(default)]
    pub font_size: f32,
    #[serde(default)]
    pub bold: bool,
    #[serde(default)]
    pub color: Option<String>,
    #[serde(default)]
    pub bg_color: Option<String>,
    #[serde(default)]
    pub align: Option<String>,
    #[serde(default)]
    pub image_file: Option<String>,
    #[serde(default)]
    pub table: Option<TableData>,
}

#[derive(Clone, Debug, Serialize, Deserialize)]
pub struct SlideData {
    pub index: usize,
    pub title: String,
    #[serde(default)]
    pub bg_color: Option<String>,
    pub aspect: f32, // width / height, e.g. 16/9 = 1.777
    pub elements: Vec<SlideElement>,
    #[serde(default)]
    pub blocks: Vec<Block>, // structured blocks for Doc / Novel reflow
    #[serde(default)]
    pub notes: String,
}

#[derive(Clone, Debug, Serialize, Deserialize)]
pub struct SheetData {
    pub index: usize,
    pub name: String,
    pub total_rows: usize,
    pub total_cols: usize,
    #[serde(default)]
    pub truncated: bool,
    pub col_widths: Vec<f32>,
    pub rows: Vec<Vec<String>>,
    /// Merged cell ranges as [r1, c1, r2, c2] (0-indexed inclusive)
    #[serde(default)]
    pub merges: Vec<[usize; 4]>,
}

#[derive(Clone, Debug, Serialize, Deserialize)]
pub struct ParsedDocMeta {
    pub book_id: String,
    pub format: String, // txt | md | pdf | docx | xlsx | csv | pptx
    pub title: String,
    pub chunk_count: usize,
    pub chunk_kind: String, // "chapters" | "pages" | "sheets" | "slides"
    #[serde(default)]
    pub scanned_pdf: bool,
    #[serde(default)]
    pub encoding: String,
    #[serde(default)]
    pub total_chars: usize,
    #[serde(default)]
    pub toc: Vec<TocItem>,
    #[serde(default)]
    pub warnings: Vec<String>,
}

#[derive(Clone, Debug, Serialize, Deserialize)]
pub struct DocChunk {
    pub index: usize,
    pub title: String,
    #[serde(default)]
    pub blocks: Vec<Block>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub raw_text: Option<String>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub sheet: Option<SheetData>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub slide: Option<SlideData>,
}
