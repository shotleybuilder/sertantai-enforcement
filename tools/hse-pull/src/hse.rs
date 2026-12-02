//! HSE's two register APIs: the endpoints and parameters (the same ones
//! `lib/ehs_enforcement/scraping/hse/api.ex` calls), and the few fields this tool
//! reads from a response: ids, dates and `totalRows`. Everything else is stored as
//! HSE sent it and parsed by the app.

use serde_json::Value;
use time::{Date, macros::format_description};

pub const CASES_API: &str = "https://convictions.hse.gov.uk/api";
pub const NOTICES_API: &str = "https://notices.hse.gov.uk/api";

const CASE_SEARCH_BLANK: &[&str] = &[
    "defendant",
    "caseSummary",
    "caseNumber",
    "location",
    "localAuthority",
    "industry",
    "mainActivity",
    "fatality",
    "region",
];
const NOTICE_SEARCH_BLANK: &[&str] = &[
    "recipient",
    "noticesummary",
    "noticeno",
    "locationname",
    "dateissuedtype",
    "dateissuedfrom",
    "dateissuedto",
    "localauthority",
    "industry",
    "country",
    "mainactivity",
    "multiplesites",
    "fatality",
    "region",
];

/// A search listing. Cases have two: the current register (up to a year) and the
/// history (one to ten years).
#[derive(Clone, Copy, Debug, PartialEq, Eq, Hash)]
pub enum Register {
    CasesCurrent,
    CasesHistory,
    Notices,
}

impl Register {
    pub const ALL: [Register; 3] = [
        Register::CasesCurrent,
        Register::CasesHistory,
        Register::Notices,
    ];

    pub fn name(self) -> &'static str {
        match self {
            Register::CasesCurrent => "cases-current",
            Register::CasesHistory => "cases-history",
            Register::Notices => "notices",
        }
    }

    pub fn record(self) -> Record {
        match self {
            Register::Notices => Record::Notice,
            _ => Record::Case,
        }
    }
}

/// A record type, with its detail calls. The first detail is the main record.
#[derive(Clone, Copy, Debug, PartialEq, Eq, Hash)]
pub enum Record {
    Case,
    Notice,
}

/// One detail call: the index `kind`, the file name, and the API path before the id.
pub struct Detail {
    pub kind: &'static str,
    pub file: &'static str,
    pub path: &'static str,
}

const CASE_DETAILS: &[Detail] = &[
    Detail {
        kind: "case",
        file: "case.json.gz",
        path: "GetCaseById",
    },
    Detail {
        kind: "case_breaches",
        file: "breaches.json.gz",
        path: "GetBreachesByCaseId",
    },
    Detail {
        kind: "case_linked",
        file: "linked.json.gz",
        path: "GetLinkedCasesByCaseId",
    },
];
const NOTICE_DETAILS: &[Detail] = &[
    Detail {
        kind: "notice",
        file: "notice.json.gz",
        path: "GetNoticeById",
    },
    Detail {
        kind: "notice_breaches",
        file: "breaches.json.gz",
        path: "GetBreachesByNoticeNo",
    },
];

impl Record {
    pub fn dir(self) -> &'static str {
        match self {
            Record::Case => "cases",
            Record::Notice => "notices",
        }
    }

    pub fn details(self) -> &'static [Detail] {
        match self {
            Record::Case => CASE_DETAILS,
            Record::Notice => NOTICE_DETAILS,
        }
    }

    pub fn main_kind(self) -> &'static str {
        self.details()[0].kind
    }

    pub fn parse(s: &str) -> Option<Record> {
        match s {
            "case" => Some(Record::Case),
            "notice" => Some(Record::Notice),
            _ => None,
        }
    }
}

/// The API base URLs (real by default; a test server in tests).
#[derive(Clone, Debug)]
pub struct Apis {
    pub cases: String,
    pub notices: String,
}

impl Default for Apis {
    fn default() -> Self {
        Apis {
            cases: CASES_API.into(),
            notices: NOTICES_API.into(),
        }
    }
}

impl Apis {
    fn base(&self, record: Record) -> &str {
        match record {
            Record::Case => &self.cases,
            Record::Notice => &self.notices,
        }
    }

    /// One search page, with the same parameters `api.ex` sends, in the same order.
    pub fn search_url(&self, register: Register, page: u32) -> String {
        let mut params: Vec<(&str, String)> = Vec::new();
        let endpoint = match register {
            Register::CasesCurrent | Register::CasesHistory => {
                let tf = if register == Register::CasesCurrent {
                    "current"
                } else {
                    "history"
                };
                params.push(("timeframe", tf.into()));
                params.extend(CASE_SEARCH_BLANK.iter().map(|k| (*k, String::new())));
                "GetCaseSearchResults"
            }
            Register::Notices => {
                params.push(("noticetype", "all".into()));
                params.extend(NOTICE_SEARCH_BLANK.iter().map(|k| (*k, String::new())));
                "GetNotices"
            }
        };
        params.push(("page", page.to_string()));
        params.push(("includeTotal", "1".into()));
        let query: Vec<String> = params
            .iter()
            .map(|(k, v)| format!("{k}={}", encode(v)))
            .collect();
        format!(
            "{}/{endpoint}?{}",
            self.base(register.record()),
            query.join("&")
        )
    }

    pub fn detail_url(&self, record: Record, detail: &Detail, id: &str) -> String {
        format!("{}/{}/{}", self.base(record), detail.path, encode(id))
    }
}

/// Percent-encodes everything but RFC 3986's unreserved characters, as `api.ex`'s
/// `URI.encode(id, &URI.char_unreserved?/1)` does.
pub fn encode(s: &str) -> String {
    let mut out = String::with_capacity(s.len());
    for b in s.bytes() {
        if b.is_ascii_alphanumeric() || b"-._~".contains(&b) {
            out.push(b as char);
        } else {
            out.push_str(&format!("%{b:02X}"));
        }
    }
    out
}

/// A search row: its id and date (the issue date for a notice when HSE gives one,
/// else the offence date).
#[derive(Clone, Debug, PartialEq)]
pub struct Row {
    pub id: String,
    pub date: Option<Date>,
}

#[derive(Debug, PartialEq)]
pub struct SearchPage {
    pub total: Option<u64>,
    pub rows: Vec<Row>,
}

/// Reads a search page. Errors if the list key is missing or a row has no id: HSE
/// changed its JSON, and the run stops (the plan's stop rule).
pub fn parse_search(register: Register, body: &[u8]) -> Result<SearchPage, String> {
    let v: Value = serde_json::from_slice(body).map_err(|e| format!("not JSON: {e}"))?;
    let (list_key, id_key) = match register.record() {
        Record::Case => ("caseData", "caseNo"),
        Record::Notice => ("noticeData", "noticeNo"),
    };
    // A page past the end comes back as `"<list>": null`: an empty page.
    let empty = Vec::new();
    let list = match v.get(list_key) {
        Some(Value::Array(a)) => a,
        Some(Value::Null) => &empty,
        _ => return Err(format!("no `{list_key}` list")),
    };
    let mut rows = Vec::with_capacity(list.len());
    for (i, r) in list.iter().enumerate() {
        let id = text(r, id_key).ok_or_else(|| format!("row {i} has no `{id_key}`"))?;
        let date = match register.record() {
            Record::Notice => date(r, "noticeIssuedDate").or_else(|| date(r, "offenceDate")),
            Record::Case => date(r, "offenceDate"),
        };
        rows.push(Row { id, date });
    }
    Ok(SearchPage {
        total: v.get("totalRows").and_then(Value::as_u64),
        rows,
    })
}

/// A field as trimmed text; `""` and `null` are none (as `api.ex`'s `value/2`).
fn text(v: &Value, key: &str) -> Option<String> {
    match v.get(key)? {
        Value::String(s) if !s.trim().is_empty() => Some(s.trim().to_string()),
        Value::Number(n) => Some(n.to_string()),
        _ => None,
    }
}

/// A `dd/mm/yyyy` field.
pub fn date(v: &Value, key: &str) -> Option<Date> {
    parse_date(&text(v, key)?)
}

pub fn parse_date(s: &str) -> Option<Date> {
    Date::parse(s, format_description!("[day]/[month]/[year]")).ok()
}

#[cfg(test)]
mod tests {
    use super::*;
    use time::macros::date;

    fn fixture(name: &str) -> Vec<u8> {
        std::fs::read(format!(
            "{}/tests/fixtures/{name}.json",
            env!("CARGO_MANIFEST_DIR")
        ))
        .unwrap()
    }

    #[test]
    fn reads_the_case_search_fixture() {
        let p = parse_search(Register::CasesCurrent, &fixture("case_search_page")).unwrap();
        assert_eq!(p.total, Some(221));
        assert!(!p.rows.is_empty());
        assert_eq!(p.rows[0].id, "4871708");
        assert_eq!(p.rows[0].date, Some(date!(2025 - 10 - 20)));
    }

    #[test]
    fn reads_the_notice_search_fixture_with_the_offence_date_when_no_issue_date() {
        let p = parse_search(Register::Notices, &fixture("notice_search_page")).unwrap();
        assert_eq!(p.total, Some(30006));
        assert_eq!(p.rows[0].id, "316288634");
        assert_eq!(p.rows[0].date, Some(date!(2026 - 10 - 23)));
    }

    #[test]
    fn a_row_without_an_id_is_an_error() {
        let body = br#"{"totalRows":1,"caseData":[{"caseNo":"","offenceDate":"01/01/2026"}]}"#;
        assert!(parse_search(Register::CasesCurrent, body).is_err());
        assert!(parse_search(Register::Notices, br#"{"totalRows":0}"#).is_err());
    }

    #[test]
    fn a_null_list_past_the_end_is_an_empty_page() {
        let p = parse_search(
            Register::CasesCurrent,
            br#"{"totalRows":220,"caseData":null}"#,
        )
        .unwrap();
        assert_eq!(p.total, Some(220));
        assert!(p.rows.is_empty());
    }

    #[test]
    fn the_detail_fixtures_are_json() {
        for f in [
            "case_detail",
            "case_breaches",
            "case_linked",
            "notice_detail",
            "notice_breaches",
        ] {
            serde_json::from_slice::<Value>(&fixture(f)).unwrap();
        }
    }

    #[test]
    fn urls_match_api_ex() {
        let a = Apis::default();
        assert_eq!(
            a.search_url(Register::CasesCurrent, 1),
            "https://convictions.hse.gov.uk/api/GetCaseSearchResults?timeframe=current&defendant=&caseSummary=&caseNumber=&location=&localAuthority=&industry=&mainActivity=&fatality=&region=&page=1&includeTotal=1"
        );
        assert!(
            a.search_url(Register::Notices, 3).starts_with(
                "https://notices.hse.gov.uk/api/GetNotices?noticetype=all&recipient=&"
            )
        );
        assert!(
            a.search_url(Register::Notices, 3)
                .ends_with("&region=&page=3&includeTotal=1")
        );
        assert_eq!(
            a.detail_url(Record::Case, &Record::Case.details()[1], "4871708"),
            "https://convictions.hse.gov.uk/api/GetBreachesByCaseId/4871708"
        );
        assert_eq!(encode("a/b c"), "a%2Fb%20c");
    }
}
