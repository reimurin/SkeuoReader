//! Minimal pure-Rust ZIP reader built directly on `miniz_oxide`.
//! Supports Stored (0) and Deflated (8) entries, central directory parsing,
//! and exact / case-insensitive lookup without pulling extra C/compression deps.

use std::collections::HashMap;

#[derive(Clone, Debug)]
pub struct ZipEntry {
    pub name: String,
    pub method: u16,
    pub compressed_size: u64,
    pub uncompressed_size: u64,
    pub local_header_offset: u64,
}

pub struct ZipArchive<'a> {
    data: &'a [u8],
    entries: HashMap<String, ZipEntry>,
    order: Vec<String>,
}

fn read_u16_le(d: &[u8], off: usize) -> Option<u16> {
    let b = d.get(off..off + 2)?;
    Some(u16::from_le_bytes([b[0], b[1]]))
}

fn read_u32_le(d: &[u8], off: usize) -> Option<u32> {
    let b = d.get(off..off + 4)?;
    Some(u32::from_le_bytes([b[0], b[1], b[2], b[3]]))
}

impl<'a> ZipArchive<'a> {
    pub fn parse(data: &'a [u8]) -> Result<Self, String> {
        if data.len() < 22 {
            return Err("ZIP too small".to_string());
        }
        // Locate End of Central Directory (PK\x05\x06) within last 65KB + 22 bytes
        let max_back = data.len().min(65557);
        let search_start = data.len() - max_back;
        let mut eocd_off = None;
        for i in (search_start..=data.len() - 22).rev() {
            if data[i] == 0x50 && data[i + 1] == 0x4b && data[i + 2] == 0x05 && data[i + 3] == 0x06 {
                eocd_off = Some(i);
                break;
            }
        }
        let eocd = eocd_off.ok_or_else(|| "ZIP EOCD not found".to_string())?;
        let total_entries = read_u16_le(data, eocd + 10).unwrap_or(0) as usize;
        let cd_size = read_u32_le(data, eocd + 12).unwrap_or(0) as usize;
        let cd_off = read_u32_le(data, eocd + 16).unwrap_or(0) as usize;

        if cd_off > data.len() {
            return Err("ZIP central directory out of bounds".to_string());
        }
        let cd_end = cd_off.saturating_add(cd_size).min(data.len());
        let mut pos = cd_off;
        let mut entries = HashMap::with_capacity(total_entries);
        let mut order = Vec::with_capacity(total_entries);

        while pos + 46 <= cd_end {
            if data[pos] != 0x50 || data[pos + 1] != 0x4b || data[pos + 2] != 0x01 || data[pos + 3] != 0x02 {
                break;
            }
            let method = read_u16_le(data, pos + 10).unwrap_or(0);
            let comp_size = read_u32_le(data, pos + 20).unwrap_or(0) as u64;
            let uncomp_size = read_u32_le(data, pos + 24).unwrap_or(0) as u64;
            let name_len = read_u16_le(data, pos + 28).unwrap_or(0) as usize;
            let extra_len = read_u16_le(data, pos + 30).unwrap_or(0) as usize;
            let comment_len = read_u16_le(data, pos + 32).unwrap_or(0) as usize;
            let local_off = read_u32_le(data, pos + 42).unwrap_or(0) as u64;

            let name_start = pos + 46;
            let name_end = name_start + name_len;
            if name_end > data.len() {
                break;
            }
            let name = String::from_utf8_lossy(&data[name_start..name_end])
                .replace('\\', "/");
            let entry = ZipEntry {
                name: name.clone(),
                method,
                compressed_size: comp_size,
                uncompressed_size: uncomp_size,
                local_header_offset: local_off,
            };
            order.push(name.clone());
            entries.insert(name, entry);
            pos = name_end + extra_len + comment_len;
        }

        Ok(ZipArchive { data, entries, order })
    }

    pub fn entry_names(&self) -> &[String] {
        &self.order
    }

    pub fn contains(&self, name: &str) -> bool {
        let norm = name.trim_start_matches('/');
        if self.entries.contains_key(norm) {
            return true;
        }
        let low = norm.to_ascii_lowercase();
        self.entries.keys().any(|k| k.to_ascii_lowercase() == low)
    }

    pub fn read_entry(&self, name: &str) -> Result<Vec<u8>, String> {
        let norm = name.trim_start_matches('/');
        let entry = self.entries.get(norm).or_else(|| {
            let low = norm.to_ascii_lowercase();
            self.entries
                .iter()
                .find(|(k, _)| k.to_ascii_lowercase() == low)
                .map(|(_, v)| v)
        }).ok_or_else(|| format!("ZIP entry missing: {}", norm))?;

        self.extract(entry)
    }

    pub fn read_entry_str(&self, name: &str) -> Result<String, String> {
        let bytes = self.read_entry(name)?;
        Ok(String::from_utf8_lossy(&bytes).into_owned())
    }

    fn extract(&self, entry: &ZipEntry) -> Result<Vec<u8>, String> {
        let off = entry.local_header_offset as usize;
        if off + 30 > self.data.len() {
            return Err(format!("ZIP local header OOB: {}", entry.name));
        }
        if &self.data[off..off + 4] != b"PK\x03\x04" {
            return Err(format!("ZIP bad local signature: {}", entry.name));
        }
        let name_len = read_u16_le(self.data, off + 26).unwrap_or(0) as usize;
        let extra_len = read_u16_le(self.data, off + 28).unwrap_or(0) as usize;
        let data_start = off + 30 + name_len + extra_len;
        let comp_sz = entry.compressed_size as usize;
        let data_end = data_start.saturating_add(comp_sz);
        if data_end > self.data.len() {
            return Err(format!("ZIP entry payload truncated: {}", entry.name));
        }
        // Guard against zip bombs on 512MB RAM devices (cap single entry at 48MB)
        const MAX_ENTRY: usize = 48 * 1024 * 1024;
        if entry.uncompressed_size as usize > MAX_ENTRY {
            return Err(format!("ZIP entry too large: {} ({}B)", entry.name, entry.uncompressed_size));
        }
        let slice = &self.data[data_start..data_end];
        match entry.method {
            0 => Ok(slice.to_vec()),
            8 => miniz_oxide::inflate::decompress_to_vec_with_limit(slice, MAX_ENTRY)
                .map_err(|e| format!("ZIP inflate {} failed: {:?}", entry.name, e)),
            m => Err(format!("ZIP unsupported compression method {} for {}", m, entry.name)),
        }
    }
}
