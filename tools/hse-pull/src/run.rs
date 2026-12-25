//! The two runs.
//!
//! `catch_up`: walk each register's search pages newest first from the saved cursor,
//! storing every page, until a whole page is older than that register's cut-off (or
//! the list ends). The cases' current register holds a year; if it ends before the
//! cut-off, the history register follows. Each finished register is re-read from page
//! 1 until a page holds only known ids, which picks up records HSE added meanwhile.
//! Then every new id gets its detail calls.
//!
//! `update` (nightly): re-read each register's head (at least 2 pages) until a page
//! holds only known ids; then the new ids' details; then a re-fetch of ids first seen
//! in the last 30 days, oldest first; then skipped ids due a retry.
//!
//! The cap's order is that order: search pages, new details, re-fetches.

use std::collections::BTreeMap;

use serde_json::json;
use time::{
    Date, Duration as TimeDuration, OffsetDateTime, format_description::well_known::Rfc3339,
};

use crate::client::{Client, FetchError};
use crate::hse::{self, Apis, Record, Register};
use crate::store::{Change, Meta, Skip, State, Store, now_rfc3339};

/// HSE's rows per search page.
const PAGE_SIZE: u64 = 10;
pub const MAX_FAILURES_IN_A_ROW: u32 = 5;
/// How long after first sight a record's details are re-fetched: HSE corrects
/// cases (#41, 2026-12-25: 3 months), notices less so.
const REFETCH_CASE_DAYS: i64 = 90;
const REFETCH_NOTICE_DAYS: i64 = 30;
const RETRY_SKIPPED_DAYS: i64 = 7;
const MAX_SKIPPED_TRIES: u32 = 3;

#[derive(Debug)]
pub enum Stop {
    Capped,
    Blocked {
        status: u16,
        azure_ref: String,
        url: String,
    },
    Failures(String),
    Shape(String),
    Io(String),
}

impl Stop {
    pub fn exit_code(&self) -> i32 {
        match self {
            Stop::Capped => 0,
            Stop::Blocked { .. } => 2,
            Stop::Failures(_) => 4,
            Stop::Shape(_) | Stop::Io(_) => 1,
        }
    }

    pub fn describe(&self) -> String {
        match self {
            Stop::Capped => "the request cap was reached; the next run carries on".into(),
            Stop::Blocked {
                status,
                azure_ref,
                url,
            } => {
                format!(
                    "BLOCKED by HSE: HTTP {status} (x-azure-ref {azure_ref}) on {url}. Stopped; nothing retried"
                )
            }
            Stop::Failures(r) => format!("{MAX_FAILURES_IN_A_ROW} failures in a row; last: {r}"),
            Stop::Shape(r) => format!("HSE's JSON has changed: {r}"),
            Stop::Io(r) => format!("store error: {r}"),
        }
    }
}

impl From<std::io::Error> for Stop {
    fn from(e: std::io::Error) -> Self {
        Stop::Io(e.to_string())
    }
}

#[derive(Default, Debug)]
pub struct Counts {
    pub new: u32,
    pub changed: u32,
}

pub struct Runner<'a> {
    pub store: &'a Store,
    pub client: &'a mut Client,
    pub apis: Apis,
    pub state: State,
    pub counts: Counts,
    /// False: notice ids are listed and kept pending, but their details aren't fetched.
    pub notice_details: bool,
    failures_in_a_row: u32,
    today: String,
}

impl<'a> Runner<'a> {
    pub fn new(store: &'a Store, client: &'a mut Client, apis: Apis) -> Result<Runner<'a>, Stop> {
        let state = store.load_state()?;
        let today = OffsetDateTime::now_utc().date().to_string();
        Ok(Runner {
            store,
            client,
            apis,
            state,
            counts: Counts::default(),
            notice_details: true,
            failures_in_a_row: 0,
            today,
        })
    }

    // ── Runs ──────────────────────────────────────────────────────────────

    /// Cases: the whole current register (a year of convictions, newest offence first;
    /// an offence can precede its conviction by years, so no date stops it). Notices:
    /// back to the cut-off.
    pub fn catch_up(&mut self, notices_since: Date) -> Result<(), Stop> {
        self.walk(Register::CasesCurrent, None)?;
        self.walk(Register::Notices, Some(notices_since))?;
        self.details()
    }

    pub fn update(&mut self) -> Result<(), Stop> {
        for register in [Register::CasesCurrent, Register::Notices] {
            self.refresh_head(register, 2)?;
        }
        self.details()?;
        self.refetch_recent()?;
        self.retry_skipped()
    }

    // ── Search pages ──────────────────────────────────────────────────────

    fn cursor(&self, register: Register) -> crate::store::Cursor {
        self.state
            .catch_up
            .get(register.name())
            .cloned()
            .unwrap_or_default()
    }

    /// Walks one register from its cursor to the cut-off, then re-reads its head.
    fn walk(&mut self, register: Register, cutoff: Option<Date>) -> Result<(), Stop> {
        let mut cursor = self.cursor(register);
        while !cursor.done {
            let page = cursor.page + 1;
            let (rows, _, total) = self.search_page(register, page)?;
            cursor.page = page;
            if let Some(oldest) = rows.iter().filter_map(|r| r.date).min() {
                cursor.oldest = Some(oldest.to_string());
            }
            let all_older = !rows.is_empty()
                && cutoff.is_some_and(|c| rows.iter().all(|r| r.date.is_some_and(|d| d < c)));
            let past_total = total.is_some_and(|t| u64::from(page) * PAGE_SIZE >= t);
            if rows.is_empty() || all_older || past_total {
                cursor.done = true;
            }
            self.state
                .catch_up
                .insert(register.name().into(), cursor.clone());
            self.store.save_state(&self.state)?;
        }
        self.refresh_head(register, 1)
    }

    /// Reads from page 1 until a page (at `min_pages` or later) holds only known ids.
    fn refresh_head(&mut self, register: Register, min_pages: u32) -> Result<(), Stop> {
        let mut page = 1;
        loop {
            let (rows, all_known, _) = self.search_page(register, page)?;
            if rows.is_empty() || (all_known && page >= min_pages) {
                return Ok(());
            }
            page += 1;
        }
    }

    /// One search page: stored, and its new ids made pending. Returns its rows, and
    /// whether every id on it was known before it was read.
    fn search_page(
        &mut self,
        register: Register,
        page: u32,
    ) -> Result<(Vec<hse::Row>, bool, Option<u64>), Stop> {
        let url = self.apis.search_url(register, page);
        let Some(body) = self.fetch(&url, &format!("search:{}:{page}", register.name()))? else {
            return Err(Stop::Failures(format!(
                "search page {page} of {} failed",
                register.name()
            )));
        };
        let parsed = hse::parse_search(register, &body).map_err(Stop::Shape)?;
        let rel = Store::search_rel(register.name(), &self.today, page);
        self.put(
            &rel,
            &body,
            Meta {
                kind: "search",
                register: Some(register.name()),
                id: None,
            },
        )?;
        let record = register.record();
        let mut all_known = true;
        for row in &parsed.rows {
            if !self.known(record, &row.id)? {
                all_known = false;
                self.state.pending.insert(key(record, &row.id));
            }
        }
        self.store.save_state(&self.state)?;
        Ok((parsed.rows, all_known, parsed.total))
    }

    fn known(&self, record: Record, id: &str) -> Result<bool, Stop> {
        let main = &record.details()[0];
        let rel = Store::record_rel(record.dir(), id, main.file).map_err(Stop::Shape)?;
        Ok(self.store.exists(&rel) || self.state.pending.contains(&key(record, id)))
    }

    // ── Details ───────────────────────────────────────────────────────────

    /// Every pending id's detail calls; a file already stored is not fetched again.
    fn details(&mut self) -> Result<(), Stop> {
        let pending: Vec<String> = self.state.pending.iter().cloned().collect();
        for k in pending {
            let Some((record, id)) = split_key(&k) else {
                self.state.pending.remove(&k);
                continue;
            };
            if record == Record::Notice && !self.notice_details {
                continue;
            }
            self.fetch_details(record, &id, false)?;
            self.state.pending.remove(&k);
            self.store.save_state(&self.state)?;
        }
        Ok(())
    }

    /// One id's detail calls. `again` re-fetches files already stored.
    fn fetch_details(&mut self, record: Record, id: &str, again: bool) -> Result<(), Stop> {
        for detail in record.details() {
            let rel = Store::record_rel(record.dir(), id, detail.file).map_err(Stop::Shape)?;
            if !again && self.store.exists(&rel) {
                continue;
            }
            let url = self.apis.detail_url(record, detail, id);
            let skip_key = format!("{}:{id}", detail.kind);
            if let Some(body) = self.fetch(&url, &skip_key)? {
                let change = self.put(
                    &rel,
                    &body,
                    Meta {
                        kind: detail.kind,
                        register: None,
                        id: Some(id),
                    },
                )?;
                self.state.skipped.remove(&skip_key);
                if detail.kind == record.main_kind() && change == Change::New {
                    self.state
                        .first_seen
                        .entry(key(record, id))
                        .or_insert_with(now_rfc3339);
                }
            }
        }
        Ok(())
    }

    fn refetch_recent(&mut self) -> Result<(), Stop> {
        let now = OffsetDateTime::now_utc();
        let case_since = now - TimeDuration::days(REFETCH_CASE_DAYS);
        let notice_since = now - TimeDuration::days(REFETCH_NOTICE_DAYS);
        let mut recent: Vec<(String, String)> = self
            .state
            .first_seen
            .iter()
            .filter(|(k, ts)| {
                let since = if k.starts_with("case:") {
                    case_since
                } else {
                    notice_since
                };
                OffsetDateTime::parse(ts, &Rfc3339).is_ok_and(|t| t >= since)
            })
            .map(|(k, ts)| (ts.clone(), k.clone()))
            .collect();
        recent.sort();
        for (_, k) in recent {
            if let Some((record, id)) = split_key(&k) {
                self.fetch_details(record, &id, true)?;
                self.store.save_state(&self.state)?;
            }
        }
        Ok(())
    }

    fn retry_skipped(&mut self) -> Result<(), Stop> {
        let due = OffsetDateTime::now_utc() - TimeDuration::days(RETRY_SKIPPED_DAYS);
        let entries: Vec<(String, Skip)> = self
            .state
            .skipped
            .iter()
            .filter(|(k, s)| {
                !k.starts_with("search:")
                    && s.tries < MAX_SKIPPED_TRIES
                    && OffsetDateTime::parse(&s.at, &Rfc3339).is_ok_and(|t| t <= due)
            })
            .map(|(k, s)| (k.clone(), s.clone()))
            .collect();
        for (k, _) in entries {
            let Some((kind, id)) = k.split_once(':') else {
                continue;
            };
            let record = if kind.starts_with("case") {
                Record::Case
            } else {
                Record::Notice
            };
            let Some(detail) = record.details().iter().find(|d| d.kind == kind) else {
                continue;
            };
            let rel = Store::record_rel(record.dir(), id, detail.file).map_err(Stop::Shape)?;
            let url = self.apis.detail_url(record, detail, id);
            if let Some(body) = self.fetch(&url, &k)? {
                self.put(
                    &rel,
                    &body,
                    Meta {
                        kind,
                        register: None,
                        id: Some(id),
                    },
                )?;
                self.state.skipped.remove(&k);
            }
            self.store.save_state(&self.state)?;
        }
        Ok(())
    }

    // ── Fetch and write ───────────────────────────────────────────────────

    /// The body, or `None` when the call was skipped (recorded under `skip_key`).
    fn fetch(&mut self, url: &str, skip_key: &str) -> Result<Option<Vec<u8>>, Stop> {
        match self.client.get(url) {
            Ok(body) => {
                self.failures_in_a_row = 0;
                Ok(Some(body))
            }
            Err(FetchError::Capped) => Err(Stop::Capped),
            Err(FetchError::Blocked {
                status,
                azure_ref,
                url,
            }) => Err(Stop::Blocked {
                status,
                azure_ref,
                url,
            }),
            Err(FetchError::Skip { status }) => {
                self.skip(skip_key, status.to_string());
                Ok(None)
            }
            Err(FetchError::Failed { reason }) => {
                self.failures_in_a_row += 1;
                self.skip(skip_key, reason.clone());
                if self.failures_in_a_row >= MAX_FAILURES_IN_A_ROW {
                    return Err(Stop::Failures(reason));
                }
                Ok(None)
            }
        }
    }

    fn skip(&mut self, skip_key: &str, status: String) {
        let tries = self.state.skipped.get(skip_key).map_or(0, |s| s.tries) + 1;
        self.state.skipped.insert(
            skip_key.into(),
            Skip {
                status,
                at: now_rfc3339(),
                tries,
            },
        );
    }

    fn put(&mut self, rel: &str, body: &[u8], meta: Meta) -> Result<Change, Stop> {
        let change = self.store.put(rel, body, &meta)?;
        match change {
            Change::New => self.counts.new += 1,
            Change::Changed => self.counts.changed += 1,
            Change::Unchanged => {}
        }
        Ok(change)
    }

    pub fn finish(
        &mut self,
        command: &str,
        started: &str,
        stop: Option<&Stop>,
    ) -> Result<(), Stop> {
        let cursors: BTreeMap<String, serde_json::Value> = self
            .state
            .catch_up
            .iter()
            .map(|(k, c)| {
                (
                    k.clone(),
                    json!({"page": c.page, "done": c.done, "oldest": c.oldest}),
                )
            })
            .collect();
        self.state.last_run = Some(json!({
            "command": command,
            "started": started,
            "finished": now_rfc3339(),
            "requests": self.client.requests,
            "written_new": self.counts.new,
            "written_changed": self.counts.changed,
            "pending": self.state.pending.len(),
            "exit": stop.map_or(0, Stop::exit_code),
            "stopped": stop.map(Stop::describe),
            "cursors": cursors,
        }));
        self.store.save_state(&self.state)?;
        Ok(())
    }
}

fn key(record: Record, id: &str) -> String {
    let r = match record {
        Record::Case => "case",
        Record::Notice => "notice",
    };
    format!("{r}:{id}")
}

fn split_key(k: &str) -> Option<(Record, String)> {
    let (r, id) = k.split_once(':')?;
    Some((Record::parse(r)?, id.to_string()))
}
