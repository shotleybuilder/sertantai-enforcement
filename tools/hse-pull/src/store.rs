//! The raw store: HSE's response bytes, unchanged and gzipped, one file per call.
//!
//! ```text
//! <root>/cases/<id>/case.json.gz, breaches.json.gz, linked.json.gz
//! <root>/notices/<id>/notice.json.gz, breaches.json.gz
//! <root>/search/<register>/<YYYY-MM-DD>/page-<n>.json.gz
//! <root>/index.jsonl   one line per file written (new or changed): the app's contract
//! <root>/state.json    cursors, first-seen times, skipped ids, the last run
//! <root>/runs/<UTC>.log  every request
//! ```
//!
//! A file is written only when the sha256 of the raw bytes differs from the current
//! one. A changed file keeps its predecessor as `<name>.<its UTC mtime>.json.gz`.

use std::collections::{BTreeMap, BTreeSet};
use std::fs::{self, File, OpenOptions};
use std::io::{self, Read, Write};
use std::path::{Path, PathBuf};
use std::time::SystemTime;

use flate2::{Compression, GzBuilder, read::GzDecoder};
use serde::{Deserialize, Serialize};
use sha2::{Digest, Sha256};
use time::{OffsetDateTime, format_description::well_known::Rfc3339, macros::format_description};

pub const MAX_ID_BYTES: usize = 64;

/// An id as a directory name: every byte outside `[A-Za-z0-9_-]` is percent-encoded,
/// so `.`, `/` and `%` never appear raw and no id can leave the store. Empty or
/// over-long ids are refused.
pub fn encode_id(id: &str) -> Result<String, String> {
    if id.is_empty() {
        return Err("empty id".into());
    }
    if id.len() > MAX_ID_BYTES {
        return Err(format!("id over {MAX_ID_BYTES} bytes"));
    }
    let mut out = String::with_capacity(id.len());
    for b in id.bytes() {
        if b.is_ascii_alphanumeric() || b == b'_' || b == b'-' {
            out.push(b as char);
        } else {
            out.push_str(&format!("%{b:02X}"));
        }
    }
    Ok(out)
}

pub fn sha256_hex(bytes: &[u8]) -> String {
    Sha256::digest(bytes)
        .iter()
        .map(|b| format!("{b:02x}"))
        .collect()
}

/// Gzip with a fixed header (mtime 0, no name), so the same bytes give the same file.
pub fn gzip(bytes: &[u8]) -> io::Result<Vec<u8>> {
    let mut enc = GzBuilder::new()
        .mtime(0)
        .write(Vec::new(), Compression::default());
    enc.write_all(bytes)?;
    enc.finish()
}

pub fn gunzip(bytes: &[u8]) -> io::Result<Vec<u8>> {
    let mut out = Vec::new();
    GzDecoder::new(bytes).read_to_end(&mut out)?;
    Ok(out)
}

pub fn now_rfc3339() -> String {
    OffsetDateTime::now_utc()
        .format(&Rfc3339)
        .unwrap_or_default()
}

fn stamp(t: OffsetDateTime) -> String {
    t.format(format_description!(
        "[year][month][day]T[hour][minute][second]Z"
    ))
    .unwrap_or_default()
}

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum Change {
    New,
    Changed,
    Unchanged,
}

#[derive(Serialize)]
struct IndexLine<'a> {
    ts: String,
    kind: &'a str,
    register: Option<&'a str>,
    id: Option<&'a str>,
    path: &'a str,
    sha256: &'a str,
    bytes: usize,
    change: &'a str,
}

/// What a write is: its index `kind`, and the register or id it belongs to.
pub struct Meta<'a> {
    pub kind: &'a str,
    pub register: Option<&'a str>,
    pub id: Option<&'a str>,
}

#[derive(Serialize, Deserialize, Default, Debug, Clone, PartialEq)]
pub struct Cursor {
    pub page: u32,
    pub done: bool,
    /// The oldest date seen on the last page read (for the move into the history register).
    pub oldest: Option<String>,
}

#[derive(Serialize, Deserialize, Debug, Clone, PartialEq)]
pub struct Skip {
    pub status: String,
    pub at: String,
    pub tries: u32,
}

#[derive(Serialize, Deserialize, Debug, Clone, PartialEq)]
pub struct State {
    pub version: u32,
    #[serde(default)]
    pub catch_up: BTreeMap<String, Cursor>,
    /// `<record>:<id>` waiting for its detail calls.
    #[serde(default)]
    pub pending: BTreeSet<String>,
    /// `<record>:<id>` -> when its main record was first stored.
    #[serde(default)]
    pub first_seen: BTreeMap<String, String>,
    /// `<kind>:<id>` (or `search:<register>:<page>`) -> why it was skipped.
    #[serde(default)]
    pub skipped: BTreeMap<String, Skip>,
    #[serde(default)]
    pub last_run: Option<serde_json::Value>,
}

impl Default for State {
    fn default() -> Self {
        State {
            version: 1,
            catch_up: BTreeMap::new(),
            pending: BTreeSet::new(),
            first_seen: BTreeMap::new(),
            skipped: BTreeMap::new(),
            last_run: None,
        }
    }
}

pub struct Store {
    pub root: PathBuf,
}

impl Store {
    /// Opens (creating) the store and removes temp files a killed run left behind.
    pub fn open(root: &Path) -> io::Result<Store> {
        fs::create_dir_all(root.join("runs"))?;
        let store = Store {
            root: root.to_path_buf(),
        };
        store.clean_temps(root)?;
        Ok(store)
    }

    fn clean_temps(&self, dir: &Path) -> io::Result<()> {
        for entry in fs::read_dir(dir)? {
            let entry = entry?;
            let path = entry.path();
            let ft = entry.file_type()?;
            if ft.is_dir() {
                self.clean_temps(&path)?;
            } else if ft.is_file() && is_temp(&path) {
                fs::remove_file(&path)?;
            }
        }
        Ok(())
    }

    pub fn record_rel(dir: &str, id: &str, file: &str) -> Result<String, String> {
        Ok(format!("{dir}/{}/{file}", encode_id(id)?))
    }

    pub fn search_rel(register: &str, date: &str, page: u32) -> String {
        format!("search/{register}/{date}/page-{page}.json.gz")
    }

    pub fn exists(&self, rel: &str) -> bool {
        self.root.join(rel).is_file()
    }

    /// Writes `bytes` at `rel` unless the current file holds the same bytes; appends
    /// an index line for a new or changed file.
    pub fn put(&self, rel: &str, bytes: &[u8], meta: &Meta) -> io::Result<Change> {
        let path = self.root.join(rel);
        let sha = sha256_hex(bytes);
        let change = if path.is_file() {
            let current = gunzip(&fs::read(&path)?)?;
            if sha256_hex(&current) == sha {
                return Ok(Change::Unchanged);
            }
            self.keep_old(&path)?;
            Change::Changed
        } else {
            Change::New
        };
        let dir = path.parent().expect("a store path has a parent");
        fs::create_dir_all(dir)?;
        write_atomic(&path, &gzip(bytes)?)?;
        self.index(rel, &sha, bytes.len(), meta, change)?;
        Ok(change)
    }

    /// Renames the current file to `<stem>.<its mtime>.json.gz` (with `-N` if taken).
    fn keep_old(&self, path: &Path) -> io::Result<()> {
        let mtime: OffsetDateTime = fs::metadata(path)?
            .modified()
            .unwrap_or(SystemTime::now())
            .into();
        let name = path
            .file_name()
            .and_then(|n| n.to_str())
            .unwrap_or("file.json.gz");
        let stem = name.strip_suffix(".json.gz").unwrap_or(name);
        let base = format!("{stem}.{}", stamp(mtime));
        let mut target = path.with_file_name(format!("{base}.json.gz"));
        let mut n = 1;
        while target.exists() {
            target = path.with_file_name(format!("{base}-{n}.json.gz"));
            n += 1;
        }
        fs::rename(path, target)
    }

    fn index(
        &self,
        rel: &str,
        sha: &str,
        bytes: usize,
        meta: &Meta,
        change: Change,
    ) -> io::Result<()> {
        let line = IndexLine {
            ts: now_rfc3339(),
            kind: meta.kind,
            register: meta.register,
            id: meta.id,
            path: rel,
            sha256: sha,
            bytes,
            change: if change == Change::New {
                "new"
            } else {
                "changed"
            },
        };
        let mut f = OpenOptions::new()
            .create(true)
            .append(true)
            .open(self.root.join("index.jsonl"))?;
        let mut s = serde_json::to_string(&line).map_err(io::Error::other)?;
        s.push('\n');
        f.write_all(s.as_bytes())?;
        f.sync_data()
    }

    pub fn load_state(&self) -> io::Result<State> {
        match fs::read(self.root.join("state.json")) {
            Ok(b) => serde_json::from_slice(&b).map_err(io::Error::other),
            Err(e) if e.kind() == io::ErrorKind::NotFound => Ok(State::default()),
            Err(e) => Err(e),
        }
    }

    pub fn save_state(&self, state: &State) -> io::Result<()> {
        let bytes = serde_json::to_vec_pretty(state).map_err(io::Error::other)?;
        write_atomic(&self.root.join("state.json"), &bytes)
    }

    pub fn index_lines(&self) -> io::Result<usize> {
        match fs::read_to_string(self.root.join("index.jsonl")) {
            Ok(s) => Ok(s.lines().count()),
            Err(e) if e.kind() == io::ErrorKind::NotFound => Ok(0),
            Err(e) => Err(e),
        }
    }
}

fn is_temp(path: &Path) -> bool {
    path.file_name()
        .and_then(|n| n.to_str())
        .is_some_and(|n| n.starts_with('.') && n.contains(".tmp-"))
}

/// A temp file in the same directory, fsync, then rename over the target.
pub fn write_atomic(path: &Path, bytes: &[u8]) -> io::Result<()> {
    let name = path.file_name().and_then(|n| n.to_str()).unwrap_or("file");
    let tmp = path.with_file_name(format!(".{name}.tmp-{}", std::process::id()));
    {
        let mut f = File::create(&tmp)?;
        f.write_all(bytes)?;
        f.sync_all()?;
    }
    fs::rename(&tmp, path)
}

#[cfg(test)]
mod tests {
    use super::*;

    fn meta() -> Meta<'static> {
        Meta {
            kind: "case",
            register: None,
            id: Some("1"),
        }
    }

    #[test]
    fn ids_are_encoded_so_they_stay_inside_the_store() {
        assert_eq!(encode_id("4871708").unwrap(), "4871708");
        for bad in [".", "..", "a/../b", "%2e", "../../etc", "a b", "é"] {
            let enc = encode_id(bad).unwrap();
            assert!(!enc.contains('/') && !enc.contains('.'), "{bad} -> {enc}");
            assert_ne!(enc, ".");
            assert_ne!(enc, "..");
        }
        assert_eq!(encode_id("..").unwrap(), "%2E%2E");
        assert_eq!(encode_id("%2e").unwrap(), "%252e");
        assert!(encode_id("").is_err());
        assert!(encode_id(&"9".repeat(65)).is_err());
        assert!(encode_id(&"9".repeat(64)).is_ok());
    }

    #[test]
    fn gzip_is_deterministic_and_round_trips() {
        let a = gzip(b"{\"x\":1}").unwrap();
        let b = gzip(b"{\"x\":1}").unwrap();
        assert_eq!(a, b);
        assert_eq!(gunzip(&a).unwrap(), b"{\"x\":1}");
    }

    #[test]
    fn same_bytes_are_not_rewritten_and_get_no_index_line() {
        let dir = tempfile::tempdir().unwrap();
        let s = Store::open(dir.path()).unwrap();
        assert_eq!(
            s.put("cases/1/case.json.gz", b"{}", &meta()).unwrap(),
            Change::New
        );
        assert_eq!(
            s.put("cases/1/case.json.gz", b"{}", &meta()).unwrap(),
            Change::Unchanged
        );
        assert_eq!(s.index_lines().unwrap(), 1);
    }

    #[test]
    fn a_change_keeps_the_old_version_even_twice_in_a_second() {
        let dir = tempfile::tempdir().unwrap();
        let s = Store::open(dir.path()).unwrap();
        s.put("cases/1/case.json.gz", b"{\"v\":1}", &meta())
            .unwrap();
        assert_eq!(
            s.put("cases/1/case.json.gz", b"{\"v\":2}", &meta())
                .unwrap(),
            Change::Changed
        );
        assert_eq!(
            s.put("cases/1/case.json.gz", b"{\"v\":3}", &meta())
                .unwrap(),
            Change::Changed
        );
        let names: Vec<String> = fs::read_dir(dir.path().join("cases/1"))
            .unwrap()
            .map(|e| e.unwrap().file_name().into_string().unwrap())
            .collect();
        assert_eq!(names.len(), 3, "{names:?}");
        let current = gunzip(&fs::read(dir.path().join("cases/1/case.json.gz")).unwrap()).unwrap();
        assert_eq!(current, b"{\"v\":3}");
        assert_eq!(s.index_lines().unwrap(), 3);
    }

    #[test]
    fn a_temp_left_by_a_killed_run_is_removed_and_the_old_file_kept() {
        let dir = tempfile::tempdir().unwrap();
        let s = Store::open(dir.path()).unwrap();
        s.put("cases/1/case.json.gz", b"{\"v\":1}", &meta())
            .unwrap();
        let tmp = dir.path().join("cases/1/.case.json.gz.tmp-999");
        fs::write(&tmp, b"partial").unwrap();
        Store::open(dir.path()).unwrap();
        assert!(!tmp.exists());
        let current = gunzip(&fs::read(dir.path().join("cases/1/case.json.gz")).unwrap()).unwrap();
        assert_eq!(current, b"{\"v\":1}");
    }

    #[test]
    fn state_round_trips_and_defaults_when_missing() {
        let dir = tempfile::tempdir().unwrap();
        let s = Store::open(dir.path()).unwrap();
        let mut st = s.load_state().unwrap();
        assert_eq!(st, State::default());
        st.pending.insert("case:1".into());
        s.save_state(&st).unwrap();
        assert_eq!(s.load_state().unwrap(), st);
    }
}
