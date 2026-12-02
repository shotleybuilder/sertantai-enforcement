//! The push to the VPS: rsync over SSH in two passes. Pass 1 sends the record and
//! search files; pass 2 sends `index.jsonl`, only after pass 1 succeeded, so an index
//! line never points at a file the far side doesn't have. Never `--delete`: the far
//! copy only grows. `state.json`, `runs/`, the lock and temp files stay here.

use std::path::Path;
use std::process::Command;

pub const DEFAULT_TARGET: &str = "hse-push:";
pub const EXIT_PUSH_FAILED: i32 = 5;

const SSH: &str = "ssh -o BatchMode=yes -o ConnectTimeout=20";

/// The two rsync argument lists (without the program name).
pub fn rsync_passes(store: &Path, target: &str) -> [Vec<String>; 2] {
    let src = format!("{}/", store.display());
    let common = |v: &mut Vec<String>| {
        v.push("-e".into());
        v.push(SSH.into());
    };
    let mut files: Vec<String> = vec!["-rt".into(), "--delay-updates".into()];
    common(&mut files);
    for ex in [
        "/index.jsonl",
        "/state.json",
        "/runs/",
        "/.lock",
        ".*.tmp-*",
        ".~tmp~/",
    ] {
        files.push(format!("--exclude={ex}"));
    }
    files.push(src);
    files.push(target.into());

    let mut index: Vec<String> = vec!["-t".into()];
    common(&mut index);
    index.push(store.join("index.jsonl").display().to_string());
    index.push(target.into());
    [files, index]
}

/// Runs both passes; the error names the pass that failed.
pub fn push(store: &Path, target: &str) -> Result<(), String> {
    if !store.join("index.jsonl").is_file() {
        return Err(format!(
            "no index.jsonl in {}: nothing to push",
            store.display()
        ));
    }
    for (name, args) in ["files", "index"].iter().zip(rsync_passes(store, target)) {
        let status = Command::new("rsync")
            .args(&args)
            .status()
            .map_err(|e| format!("push ({name}): rsync didn't start: {e}"))?;
        if !status.success() {
            return Err(format!("push ({name}) to {target} failed: {status}"));
        }
    }
    Ok(())
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn the_index_goes_last_and_nothing_is_deleted() {
        let [files, index] = rsync_passes(Path::new("/s"), "hse-push:");
        for ex in ["/index.jsonl", "/state.json", "/runs/", "/.lock"] {
            assert!(files.contains(&format!("--exclude={ex}")), "{ex}");
        }
        assert_eq!(
            files[files.len() - 2..],
            ["/s/".to_string(), "hse-push:".to_string()]
        );
        assert_eq!(
            index[index.len() - 2..],
            ["/s/index.jsonl".to_string(), "hse-push:".to_string()]
        );
        assert!(files.iter().chain(&index).all(|a| !a.contains("delete")));
        assert!(
            files
                .iter()
                .chain(&index)
                .any(|a| a.contains("BatchMode=yes"))
        );
    }
}
