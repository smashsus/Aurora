use calamine::{open_workbook_auto, Reader};
use serde::Serialize;
use std::ffi::{CStr, CString};
use std::fs::File;
use std::io::Read;
use std::os::raw::c_char;
use std::path::Path;

const MAX_ROWS: usize = 100;
const MAX_COLS: usize = 32;

#[derive(Debug, Serialize)]
struct Preview {
    title: String,
    rows: Vec<Vec<String>>,
    truncated: bool,
    #[serde(skip_serializing_if = "Option::is_none")]
    error: Option<String>,
}

impl Preview {
    fn new(title: &str) -> Self {
        Self {
            title: title.into(),
            rows: Vec::new(),
            truncated: false,
            error: None,
        }
    }

    fn failure(title: &str, error: impl ToString) -> Self {
        Self {
            error: Some(error.to_string()),
            ..Self::new(title)
        }
    }

    // Return false on the first omitted row. Never stringify omitted cells.
    fn push<T: ToString>(&mut self, cells: impl IntoIterator<Item = T>) -> bool {
        if self.rows.len() == MAX_ROWS {
            self.truncated = true;
            return false;
        }

        let mut cells = cells.into_iter();
        let row = cells
            .by_ref()
            .take(MAX_COLS)
            .map(|v| v.to_string())
            .collect();

        self.truncated |= cells.next().is_some();
        self.rows.push(row);
        true
    }
}

fn csv_preview(input: impl Read, title: &str) -> Preview {
    let mut reader = csv::ReaderBuilder::new()
        .has_headers(false)
        .flexible(true)
        .from_reader(input);

    let mut preview = Preview::new(title);
    for record in reader.records() {
        let record = match record {
            Ok(r) => r,
            Err(e) => return Preview::failure(title, format!("Cannot read CSV: {e}")),
        };

        if !preview.push(record.iter()) {
            break;
        }
    }
    preview
}

fn excel_preview(path: &Path, filename: &str) -> Preview {
    let mut book = match open_workbook_auto(path) {
        Ok(book) => book,
        Err(e) => return Preview::failure(filename, format!("Cannot open workbook: {e}")),
    };

    let sheet = match book.sheet_names().into_iter().next() {
        Some(name) => name,
        None => return Preview::failure(filename, "Workbook has no sheets"),
    };

    let range = match book.worksheet_range(&sheet) {
        Ok(range) => range,
        Err(e) => return Preview::failure(&sheet, format!("Cannot read sheet: {e}")),
    };

    let mut preview = Preview::new(&sheet);
    for row in range.rows() {
        if !preview.push(row.iter()) {
            break;
        }
    }
    preview
}

fn preview_path(path: &Path) -> Preview {
    let title = path.file_name().and_then(|s| s.to_str()).unwrap_or("");
    let ext = path.extension().and_then(|s| s.to_str()).unwrap_or("");

    match ext.to_ascii_lowercase().as_str() {
        "csv" => match File::open(path) {
            Ok(file) => csv_preview(file, title),
            Err(e) => Preview::failure(title, format!("Cannot open CSV: {e}")),
        },
        "xls" | "xlsx" => excel_preview(path, title),
        _ => Preview::failure(title, "Expected a .csv, .xls, or .xlsx file"),
    }
}

const SERIALIZATION_ERROR: &str =
    r#"{"title":"","rows":[],"truncated":false,"error":"Serialization failed"}"#;

fn encode(preview: Preview) -> String {
    serde_json::to_string(&preview).unwrap_or_else(|_| SERIALIZATION_ERROR.to_owned())
}

/// Preview a local filesystem path as JSON, without crossing a C ABI.
/// `None` represents a null path from a foreign caller.
pub fn preview_json(path: Option<&str>) -> String {
    let preview = std::panic::catch_unwind(|| match path {
        None => Preview::failure("", "Null path"),
        Some("") => Preview::failure("", "Empty path"),
        Some(path) => preview_path(Path::new(path)),
    })
    .unwrap_or_else(|_| Preview::failure("", "Internal preview error"));

    encode(preview)
}

/// Read a table preview as an owned NUL-terminated JSON string.
///
/// # Safety
/// `path` must be null or point to a readable NUL-terminated string for the call.
#[no_mangle]
pub unsafe extern "C" fn aurora_preview(path: *const c_char) -> *mut c_char {
    let json = if path.is_null() {
        preview_json(None)
    } else {
        match unsafe { CStr::from_ptr(path) }.to_str() {
            Ok(path) => preview_json(Some(path)),
            Err(_) => encode(Preview::failure("", "Path is not UTF-8")),
        }
    };

    // JSON escapes control characters, including embedded NUL cells.
    CString::new(json)
        .unwrap_or_else(|_| CString::new(SERIALIZATION_ERROR).unwrap())
        .into_raw()
}

/// # Safety
/// `value` must be null or an unmodified, not-yet-freed aurora_preview result.
#[no_mangle]
pub unsafe extern "C" fn aurora_free(value: *mut c_char) {
    if !value.is_null() {
        drop(unsafe { CString::from_raw(value) });
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn csv_keeps_header_quotes_and_ragged_rows() {
        let p = csv_preview(&b"a,b\r\n\"x,y\",\"z\nz\"\r\nsolo\r\n"[..], "demo.csv");
        assert_eq!(p.title, "demo.csv");
        assert_eq!(p.rows[0], ["a", "b"]);
        assert_eq!(p.rows[1], ["x,y", "z\nz"]);
        assert_eq!(p.rows[2], ["solo"]);
        assert!(!p.truncated && p.error.is_none());
    }

    #[test]
    fn exact_limits_and_one_over() {
        for (height, width, expected) in [
            (100, 32, false),
            (101, 32, true),
            (100, 33, true),
        ] {
            let line = vec!["x"; width].join(",") + "\n";
            let p = csv_preview(line.repeat(height).as_bytes(), "table");
            assert_eq!(p.rows.len(), MAX_ROWS);
            assert!(p.rows.iter().all(|r| r.len() == MAX_COLS));
            assert_eq!(p.truncated, expected);
        }
    }

    #[test]
    fn excel_cells_preserve_empty_positions() {
        use calamine::Data;

        let mut p = Preview::new("Budget");
        p.push([Data::String("cost".into()), Data::Empty, Data::Int(12)].iter());
        assert_eq!(p.rows[0], ["cost", "", "12"]);
    }

    #[test]
    fn bad_csv_and_unsupported_type_return_errors() {
        let p = csv_preview(&b"ok\n\xff\n"[..], "bad.csv");
        assert!(p.rows.is_empty() && p.error.is_some());
        assert!(preview_path(Path::new("notes.txt")).error.is_some());
    }

    #[test]
    fn shared_preview_returns_error_json_for_invalid_paths() {
        for (path, title, error) in [
            (None, "", "Null path"),
            (Some(""), "", "Empty path"),
            (
                Some("notes.txt"),
                "notes.txt",
                "Expected a .csv, .xls, or .xlsx file",
            ),
        ] {
            let result: serde_json::Value =
                serde_json::from_str(&preview_json(path)).unwrap();

            assert_eq!(
                result,
                serde_json::json!({
                    "title": title,
                    "rows": [],
                    "truncated": false,
                    "error": error
                })
            );
        }
    }

    #[test]
    fn null_path_returns_owned_error_json() {
        unsafe {
            let ptr = aurora_preview(std::ptr::null());
            let json: serde_json::Value =
                serde_json::from_slice(CStr::from_ptr(ptr).to_bytes()).unwrap();

            aurora_free(ptr);
            aurora_free(std::ptr::null_mut());

            assert!(json["error"].is_string());
            assert_eq!(json["rows"], serde_json::json!([]));
            assert_eq!(json["truncated"], false);
        }
    }
}
